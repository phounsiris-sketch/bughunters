/// Hall of Fame logic: 1:1 port of the plain part of js/hallfame.js (v288). Records live in
/// groups/{gid}/hallOfFame/{sid}; the rules (`hofOk`) accept exactly these keys:
/// v, sid, gid, date, n, champion, runnerUp, third, finalScore, finalGames, outs, createdBy, createdAt.
library;

import 'dart:convert';

import 'package:godsmash/core/models/field_utils.dart' show flexMillis;
import 'package:shared_preferences/shared_preferences.dart';

import 'engine.dart';

const int hofLocalMax = 50;

J? _team(J t, List<J> pairs, int m, String Function(String uid) nameOf) {
  if (m < 0 || m >= pairs.length) return null;
  final pr = (pairs[m]['m'] as List).cast<int>();
  final uids = [tourUid(t, pr[0]), tourUid(t, pr[1])];
  return {
    'uids': uids,
    'names': [for (final u in uids) _cut(nameOf(u), 60)]
  };
}

String _cut(Object? x, int n) {
  final s = x == null ? '' : x.toString();
  return s.length > n ? s.substring(0, n) : s;
}

/// The record of a finished tournament, or null (not finished, or nobody left to be champion)
J? hofRecord(J session, String? gid, String Function(String uid) nameOf, String? me) {
  final t = tourOf(session);
  if (t == null || !tourComplete(t)) return null;
  final order = tourOrder(t);
  if (order == null || order[0] < 0) return null;
  final p = tourPairs(t);
  final rec = <String, dynamic>{
    'v': 1,
    'sid': '${session['id']}',
    'gid': gid ?? '${session['groupId'] ?? ''}',
    'date': '${session['date'] ?? ''}',
    'n': t['n'],
    'champion': _team(t, p, order[0], nameOf),
    'runnerUp': _team(t, p, order[1], nameOf),
    'third': order.length > 2 ? _team(t, p, order[2], nameOf) : null,
    'finalScore': '',
    'finalGames': <String>[],
    'outs': <J>[],
    'createdBy': me ?? '',
    'createdAt': flexMillis(session['createdAt']) ?? 0,
  };
  if (tourKind(t) != 'rr') {
    final fs = tourFinals(t), w = tourFinalWins(t);
    final champIsA = fs.isNotEmpty && order[0] == fs[0]['pa'];
    rec['finalScore'] = '${champIsA ? w.wa : w.wb}–${champIsA ? w.wb : w.wa}';
    if (w.wa == w.wb) {
      final pt = tourSerPoints(t, 'fin');
      rec['finalScore'] = '${champIsA ? pt.pa : pt.pb}–${champIsA ? pt.pb : pt.pa}';
    }
    rec['finalGames'] = [
      for (final g in fs.take(3))
        g['v'] == true ? '-' : (g['wo'] == true ? 'W/O' : (champIsA ? '${g['sa']}–${g['sb']}' : '${g['sb']}–${g['sa']}'))
    ];
  } else {
    final row = tourPairTable(t).where((x) => x['i'] == order[0]).toList();
    rec['finalScore'] = row.isEmpty ? '' : '${row[0]['w']}–${row[0]['l']}';
  }
  rec['outs'] = [
    for (final o in ((t['out'] as List?) ?? const []).take(4))
      () {
        final tm = _team(t, p, (o['p'] as num).toInt(), nameOf);
        return <String, dynamic>{'uids': tm == null ? <String>[] : tm['uids'], 'why': '${o['why'] ?? 'other'}'};
      }()
  ];
  return rec;
}

/// Tournaments of 4-20 players; an odd value falls back to 8 as before
int hofSizeOf(Object? n) => n is num && n == n.floor() && n >= 4 && n <= 20 ? n.toInt() : 8;

/// A record has a final unless the playoff was the round robin (n 6 or 7)
bool hofHasFinal(int n) => n != 6 && n != 7;

/// A record read from the database, made safe: strings cut, lists capped, shape fixed. Null when it has no champion.
J? hofClean(Object? r) {
  if (r is! Map) return null;
  J? team(Object? x) {
    if (x is! Map) return null;
    final u = x['uids'] is List ? [for (final v in (x['uids'] as List).take(2)) _cut(v, 80)] : <String>[];
    final nm = x['names'] is List ? [for (final v in (x['names'] as List).take(2)) _cut(v, 60)] : <String>[];
    return u.isNotEmpty ? {'uids': u, 'names': nm} : null;
  }

  final champ = team(r['champion']);
  if (champ == null) return null;
  return {
    'v': 1,
    'sid': _cut(r['sid'], 80),
    'gid': _cut(r['gid'], 80),
    'date': _cut(r['date'], 10),
    'n': hofSizeOf(r['n']),
    'champion': champ,
    'runnerUp': team(r['runnerUp']),
    'third': team(r['third']),
    'finalScore': _cut(r['finalScore'], 8),
    'finalGames': [for (final v in ((r['finalGames'] is List ? r['finalGames'] as List : const []).take(3))) _cut(v, 8)],
    'outs': [
      for (final o in ((r['outs'] is List ? r['outs'] as List : const []).take(4)))
        {
          'uids': o is Map && o['uids'] is List ? [for (final v in (o['uids'] as List).take(2)) _cut(v, 80)] : <String>[],
          'why': _cut(o is Map ? o['why'] : null, 10)
        }
    ],
    'createdBy': _cut(r['createdBy'], 80),
    'createdAt': r['createdAt'] is num ? r['createdAt'] : 0,
  };
}

/// Saved records first, then records kept on this phone, then finished tournaments still in the sessions. One per session.
({List<J> list, int unsaved}) hofMerge(List<Object?>? stored, List<Object?>? local, List<Object?>? derived) {
  final map = <String, J>{}, order = <String>[];
  var onlyDerived = 0;
  void add(List<Object?>? list, String tag) {
    for (final r in list ?? const <Object?>[]) {
      final c = hofClean(r);
      if (c == null || (c['sid'] as String).isEmpty || map.containsKey(c['sid'])) continue;
      c['src'] = tag;
      map[c['sid'] as String] = c;
      order.add(c['sid'] as String);
      if (tag == 'derived') onlyDerived++;
    }
  }

  add(stored, 'stored');
  add(local, 'local');
  add(derived, 'derived');
  final list = [for (final k in order) map[k]!];
  final idx = [for (var i = 0; i < list.length; i++) (i, list[i])]..sort((x, y) {
      final c = (y.$2['date'] as String).compareTo(x.$2['date'] as String);
      if (c != 0) return c;
      final s = (x.$2['sid'] as String).compareTo(y.$2['sid'] as String);
      return s != 0 ? s : x.$1.compareTo(y.$1);
    });
  final sorted = [for (final e in idx) e.$2];
  return (list: sorted, unsaved: onlyDerived + sorted.where((r) => r['src'] == 'local').length);
}

String _key(List uids) => ([for (final u in uids) '$u']..sort()).join('+');

/// Champion teams and players, most titles first. A tournament counts once.
({List<J> teams, List<J> players, int count}) hofAggregate(List<J>? list) {
  final teams = <String, J>{}, players = <String, J>{};
  J pl(String u, String? nm) => players.putIfAbsent(u, () => {'uid': u, 'name': (nm == null || nm.isEmpty) ? u : nm, 'titles': 0, 'runnerUps': 0, 'thirds': 0, 'last': ''});
  for (final r in list ?? const <J>[]) {
    final c = r['champion'] as Map?;
    if (c == null) continue;
    final cu = (c['uids'] as List).cast<String>(), cn = (c['names'] as List).cast<String>();
    final k = _key(cu);
    final tm = teams.putIfAbsent(k, () => {'key': k, 'uids': List<String>.of(cu), 'names': List<String>.of(cn), 'titles': 0, 'runnerUps': 0, 'last': ''});
    tm['titles']++;
    final date = r['date'] as String;
    if (date.compareTo(tm['last'] as String) > 0) tm['last'] = date;
    for (var i = 0; i < cu.length; i++) {
      final p = pl(cu[i], i < cn.length ? cn[i] : null);
      p['titles']++;
      if (date.compareTo(p['last'] as String) > 0) p['last'] = date;
    }
    final ru = r['runnerUp'] as Map?;
    if (ru != null) {
      final uu = (ru['uids'] as List).cast<String>(), un = (ru['names'] as List).cast<String>();
      final rk = _key(uu);
      if (teams.containsKey(rk)) {
        teams[rk]!['runnerUps']++;
      } else {
        teams[rk] = {'key': rk, 'uids': List<String>.of(uu), 'names': List<String>.of(un), 'titles': 0, 'runnerUps': 1, 'last': ''};
      }
      for (var i = 0; i < uu.length; i++) {
        pl(uu[i], i < un.length ? un[i] : null)['runnerUps']++;
      }
    }
    final th = r['third'] as Map?;
    if (th != null) {
      final tu = (th['uids'] as List).cast<String>(), tn = (th['names'] as List).cast<String>();
      for (var i = 0; i < tu.length; i++) {
        pl(tu[i], i < tn.length ? tn[i] : null)['thirds']++;
      }
    }
  }
  int by(J a, J b) {
    var c = (b['titles'] as int) - (a['titles'] as int);
    if (c != 0) return c;
    c = (b['runnerUps'] as int) - (a['runnerUps'] as int);
    if (c != 0) return c;
    c = (b['last'] as String).compareTo(a['last'] as String);
    if (c != 0) return c;
    return ((a['name'] ?? a['key']) as String).toLowerCase().compareTo(((b['name'] ?? b['key']) as String).toLowerCase());
  }

  final t = teams.values.where((x) => (x['titles'] as int) > 0).toList()..sort(by);
  final p = players.values.where((x) => (x['titles'] as int) > 0 || (x['runnerUps'] as int) > 0).toList()..sort(by);
  return (teams: t, players: p, count: list?.length ?? 0);
}

/// Records kept on this phone while the database refused them (js localStorage `hof:GID`)
class HofLocal {
  HofLocal(this.prefs);
  final SharedPreferences prefs;

  String _k(String gid) => 'hof:$gid';

  List<J> get(String gid) {
    try {
      final v = jsonDecode(prefs.getString(_k(gid)) ?? '[]');
      return v is List ? [for (final e in v) if (e is Map) e.cast<String, dynamic>()] : <J>[];
    } catch (_) {
      return <J>[];
    }
  }

  Future<void> _set(String gid, List<J> list) =>
      prefs.setString(_k(gid), jsonEncode(list.length > hofLocalMax ? list.sublist(list.length - hofLocalMax) : list));

  Future<void> put(String gid, J rec) async {
    final l = get(gid).where((r) => r['sid'] != rec['sid']).toList()..add(rec);
    await _set(gid, l);
  }

  Future<void> drop(String gid, String sid) async => _set(gid, get(gid).where((r) => r['sid'] != sid).toList());
}

/// The "why" of an out pair as the i18n key of its text
String hofOutWhyKey(String? w) => w == 'injury' || w == 'left' ? 'tourWhy_$w' : 'tourWhy_other';
