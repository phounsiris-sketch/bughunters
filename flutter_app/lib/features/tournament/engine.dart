/// Tournament engine: a 1:1 port of the plain part of js/tournament.js (v288, lines 1 to 852). No Flutter, no Firebase.
///
/// The state is the same JSON map the web app saves in `sessions/{id}.tourney` (`typedef J`). Keeping a map (and not a
/// class tree) keeps every unknown field and makes each function read like the JS one, so the web tests can be mirrored
/// case by case. Players inside games are POSITIONS into `ids` (nested arrays are illegal in Firestore).
///
/// Random: every function that draws takes an optional [Rnd]. [seeded] is the LCG of the web tests, so the same seed
/// gives the same draw as `tests/tournament*.test.js` (see test/features/tournament/golden_test.dart).
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:godsmash/core/constants.dart' show tourMaxN, tourMaxScore, tourMinN, tourWo;
import 'package:godsmash/core/models/field_utils.dart' show flexMillis;

/// Same values as js/tournament.js: 4 to 20 players, scores 0 to 30, a walkover is written 21-0 and flagged `wo`
export 'package:godsmash/core/constants.dart' show tourMaxN, tourMaxScore, tourMinN, tourWo;

typedef J = Map<String, dynamic>;
typedef Rnd = double Function();
typedef NameOf = String Function(int position);

const Map<int, List<List<List<int>>>> tourBase = {
  6: [
    [[0, 2], [5, 3]], [[1, 4], [3, 2]], [[4, 1], [0, 5]], [[0, 3], [5, 2]], [[1, 2], [4, 5]],
    [[1, 3], [4, 0]], [[0, 1], [2, 4]], [[3, 4], [5, 2]], [[5, 1], [3, 0]]
  ],
  8: [
    [[3, 7], [4, 1]], [[0, 6], [2, 5]], [[6, 3], [4, 5]], [[2, 1], [0, 7]], [[7, 6], [5, 1]], [[0, 2], [4, 3]]
  ],
};

/// Minutes per game in the estimate (the one place to change it)
const int tourMinPerGame = 15;
const int tourRealMin = 3;
const int tourRealMax = 60;
const List<String> tourWhy = ['injury', 'left', 'other'];

final math.Random _sysRandom = math.Random();

/// The seedable generator of the web tests: s = (s * 1664525 + 1013904223) >>> 0; s / 4294967296
Rnd seeded(int seed) {
  var s = seed & 0xFFFFFFFF;
  return () {
    s = (s * 1664525 + 1013904223) & 0xFFFFFFFF;
    return s / 4294967296;
  };
}

// ------------------------------------------------------------------ small helpers

int _n(Object? x) => (x as num).toInt();
List<int> _li(Object? x) => [for (final e in (x as List? ?? const [])) (e as num).toInt()];
Object? _dc(Object? v) {
  if (v is Map) return <String, dynamic>{for (final e in v.entries) e.key.toString(): _dc(e.value)};
  if (v is List) return <dynamic>[for (final e in v) _dc(e)];
  return v;
}

/// Deep copy of a state (JSON.parse(JSON.stringify(x)))
J tourClone(J t) => _dc(t) as J;

/// Stable sort (JS Array.sort is stable, Dart's is not)
void _sort<E>(List<E> l, int Function(E a, E b) cmp) {
  final idx = [for (var i = 0; i < l.length; i++) (i, l[i])];
  idx.sort((x, y) {
    final c = cmp(x.$2, y.$2);
    return c != 0 ? c : x.$1.compareTo(y.$1);
  });
  for (var i = 0; i < l.length; i++) {
    l[i] = idx[i].$2;
  }
}

/// ICU-like compare: case-insensitive first, then raw (close enough to localeCompare for names)
int _localeCompare(String a, String b) {
  final c = a.toLowerCase().compareTo(b.toLowerCase());
  return c != 0 ? c : b.compareTo(a);
}

List<T> tourShuffle<T>(List<T> a, Rnd? rnd) {
  final r = rnd ?? _sysRandom.nextDouble;
  final o = List<T>.of(a);
  for (var i = o.length - 1; i > 0; i--) {
    final j = (r() * (i + 1)).floor();
    final x = o[i];
    o[i] = o[j];
    o[j] = x;
  }
  return o;
}

bool tourDone(J? g) => g != null && g['sa'] != null;
bool _flag(J g, String k) => g[k] == true;

bool tourSizeOk(Object? n) => n is int && n >= tourMinN && n <= tourMaxN;

/// Mix games each player plays: 3 when the group is a multiple of 4, else 4
int tourK(int n) => n % 4 == 0 ? 3 : 4;
int tourMixGames(int n) => n * tourK(n) ~/ 4;

/// Players in the playoff: 4 (n 4-5), 6 (n 6-7), 8 (n 8-20)
int tourPlayoffSize(int n) => n <= 5 ? 4 : (n <= 7 ? 6 : 8);
int tourFmt(J? t) => t != null && t['fmt'] == 2 ? 2 : 1;
int tourQ(J t) => tourFmt(t) == 2 ? (t['q'] != null && _n(t['q']) != 0 ? _n(t['q']) : tourPlayoffSize(_n(t['n']))) : _n(t['n']);

/// "final" (top 4), "rr" (top 6), "bracket" (top 8)
String tourKind(J t) {
  final q = tourQ(t);
  return q == 4 ? 'final' : (q == 6 ? 'rr' : 'bracket');
}

int tourRounds(int n) => tourSizeOk(n) ? tourMixGames(n) : 0;

// ------------------------------------------------------------------ estimate

List<int> _serRange(int f) => f == 1 ? [1, 1] : [2, 3];

/// Pure estimate at [per] minutes a match (0 or null = [tourMinPerGame])
J tourEstimate(int n, [int? per, J? t]) {
  final p = per == null || per == 0 ? tourMinPerGame : per;
  final q = tourPlayoffSize(n);
  final kind = q == 4 ? 'final' : (q == 6 ? 'rr' : 'bracket');
  final mix = tourMixGames(n);
  final fr = _serRange(tourSerFmt(t, 'fin')), tr = _serRange(tourSerFmt(t, 'th'));
  final po = kind == 'final' ? fr : (kind == 'rr' ? [3, 3] : [2 + tr[0] + fr[0], 2 + tr[1] + fr[1]]);
  return {
    'n': n, 'k': tourK(n), 'mix': mix, 'rest': n - 4, 'q': q, 'kind': kind, 'poMin': po[0], 'poMax': po[1],
    'minGames': mix + po[0], 'maxGames': mix + po[1], 'minMin': (mix + po[0]) * p, 'maxMin': (mix + po[1]) * p, 'per': p,
  };
}

/// 135 -> "2h15", 120 -> "2h00" (pad) or "2h" (no pad)
String tourFmtDur(num min, [bool pad = false]) {
  final mm = min.round();
  final h = mm ~/ 60, m = mm % 60;
  return '${h}h${(m != 0 || pad) ? '${m < 10 ? '0' : ''}$m' : ''}';
}

String tourEstimateText(J e) => e['minMin'] == e['maxMin']
    ? tourFmtDur(e['minMin'] as num, true)
    : '${tourFmtDur(e['minMin'] as num, true)}–${tourFmtDur(e['maxMin'] as num, true)}';

/// Games a tournament has in all, for "game k of m" and the progress bar
({int min, int max}) tourTotals(J t) {
  if (tourFmt(t) == 2) {
    final e = tourEstimate(_n(t['n']), 0, t);
    return (min: e['minGames'] as int, max: e['maxGames'] as int);
  }
  return _n(t['n']) == 8 ? (min: 11, max: 12) : (min: 12, max: 12);
}

double _spanMin(Object? t0, Object? t1) {
  if (t0 is! num || t1 is! num || !t0.isFinite || !t1.isFinite) return 0;
  final m = (t1 - t0) / 60000;
  return m >= tourRealMin && m <= tourRealMax ? m : 0;
}

/// Real minutes of every played match of a session tournament, in match order
List<double> tourRealMinutes(J s, [List<J>? real]) {
  final t = tourOf(s);
  final out = <double>[];
  if (t == null) return out;
  final docs = <String, J>{}, recs = <String, J>{};
  for (final m in real ?? const <J>[]) {
    if (m['tid'] == null && m['sessionId'] == s['id'] && m['startAt'] != null && m['endAt'] != null && m['teamA'] != null && m['teamB'] != null && m['games'] is List && (m['games'] as List).isNotEmpty) {
      docs[_mKey(m)] = m;
    }
  }
  for (final m in tourMatches(s)) {
    recs[m['id'] as String] = m;
  }
  final all = tourAll(t);
  for (var i = 0; i < all.length; i++) {
    final g = all[i];
    if (!tourDone(g) || _flag(g, 'wo') || _flag(g, 'v')) continue;
    var m = _spanMin(g['t0'], g['t1']);
    if (m == 0) {
      final r = recs['t:${s['id']}:$i'];
      final d = r == null ? null : docs[_mKey(r)];
      if (d != null) m = _spanMin(d['startAt'], d['endAt']);
    }
    if (m != 0) out.add(m);
  }
  return out;
}

/// minutes per match for the estimate: 15 until one real duration is known, then the average
({int per, bool auto, int n}) tourPerMatch(J s, [List<J>? real]) {
  final m = tourRealMinutes(s, real);
  if (m.isEmpty) return (per: tourMinPerGame, auto: false, n: 0);
  final sum = m.fold<double>(0, (a, b) => a + b);
  return (per: math.max(1, (sum / m.length).round()), auto: true, n: m.length);
}

({int minMin, int maxMin}) tourTimeLeft(J t, int per) {
  final tt = tourTotals(t);
  final played = tourAll(t).where(tourDone).length;
  return (minMin: math.max(0, tt.min - played) * per, maxMin: math.max(0, tt.max - played) * per);
}

int tourBookedMin(J? s) {
  final d = s?['duration'];
  return d is num && d > 0 ? d.multiply60Round() : 0;
}

extension on num {
  int multiply60Round() => (this * 60).round();
}

({int rest, int play}) tourRuns(List<J> games, int n) {
  var mr = 0, mp = 0;
  for (var p = 0; p < n; p++) {
    var r = 0, q = 0;
    for (final g in games) {
      final on = _li(g['a']).contains(p) || _li(g['b']).contains(p);
      if (on) {
        q++;
        r = 0;
        if (q > mp) mp = q;
      } else {
        r++;
        q = 0;
        if (r > mr) mr = r;
      }
    }
  }
  return (rest: mr, play: mp);
}

// ------------------------------------------------------------------ format 1 (6 or 8 players)

List<J> tourPickShape(int n, Rnd? rnd) {
  final base = tourBase[n]!;
  final limR = n == 8 ? 2 : 1, limP = n == 8 ? 2 : 3;
  List<J>? best;
  var bs = 1000000000;
  final ids = [for (var i = 0; i < n; i++) i];
  for (var t = 0; t < 40000; t++) {
    final ord = tourShuffle(base, rnd), pm = tourShuffle(ids, rnd);
    final gs = [
      for (final g in ord)
        <String, dynamic>{'ph': 'rot', 'a': [pm[g[0][0]], pm[g[0][1]]], 'b': [pm[g[1][0]], pm[g[1][1]]], 'sa': null, 'sb': null}
    ];
    final r = tourRuns(gs, n);
    final sc = r.rest * 10 + r.play;
    if (sc < bs) {
      bs = sc;
      best = gs;
    }
    if (r.rest <= limR && r.play <= limP) break;
  }
  return best!;
}

/// A new tournament in the old format 1 (6 or 8 players). The app does not start these; tests and old data use it.
J tourNewV1(List<String> uids, [Rnd? rnd]) {
  final n = uids.length;
  final ids = [for (var i = 0; i < n; i++) i];
  final coin = tourShuffle(ids, rnd);
  final games = tourPickShape(n, rnd);
  return {'v': 1, 'n': n, 'ids': List<String>.of(uids), 'coin': coin, 'games': games, 'po': <J>[], 'drawn': false, 'semi': null, 'out': <J>[]};
}

// ------------------------------------------------------------------ format 2 mix schedule

int tourMixCost(List<J> gs, int n) {
  final g0 = gs.length;
  var cost = 0;
  final pc = List<int>.filled(n * n, 0), oc = List<int>.filled(n * n, 0);
  final play = [for (var p = 0; p < n; p++) List<int>.filled(g0, 0)];
  for (var g = 0; g < g0; g++) {
    final a = gs[g]['a'] as List, b = gs[g]['b'] as List;
    int a0 = _n(a[0]), a1 = _n(a[1]), b0 = _n(b[0]), b1 = _n(b[1]);
    pc[math.min(a0, a1) * n + math.max(a0, a1)]++;
    pc[math.min(b0, b1) * n + math.max(b0, b1)]++;
    for (final x in [a0, a1]) {
      for (final y in [b0, b1]) {
        oc[math.min(x, y) * n + math.max(x, y)]++;
      }
    }
    play[a0][g] = play[a1][g] = play[b0][g] = play[b1][g] = 1;
  }
  for (var i = 0; i < n * n; i++) {
    if (pc[i] > 1) cost += (pc[i] - 1) * 1000;
    if (oc[i] > 1) cost += (oc[i] - 1) * (oc[i] - 1) * 3;
  }
  for (var p = 0; p < n; p++) {
    var run = 0, kind = -1;
    for (var g = 0; g <= g0; g++) {
      final v = g < g0 ? play[p][g] : -2;
      if (v == kind) {
        run++;
        continue;
      }
      if (kind == 0 && run > 1) cost += (run - 1) * (run - 1) * 20;
      if (kind == 1 && run > 1) cost += (run - 1) * (run - 1) * 30;
      kind = v;
      run = 1;
    }
  }
  return cost;
}

List<J> _mixInit(int n, int gCount, int k, Rnd? rnd) {
  final left = List<int>.filled(n, k);
  final last = List<int>.filled(n, -9);
  final gs = <J>[];
  for (var g = 0; g < gCount; g++) {
    final ord = tourShuffle([for (var i = 0; i < n; i++) i], rnd);
    _sort<int>(ord, (x, y) {
      final c = left[y] - left[x];
      return c != 0 ? c : last[x] - last[y];
    });
    final four = tourShuffle(ord.sublist(0, 4), rnd);
    for (final x in four) {
      left[x]--;
      last[x] = g;
    }
    gs.add({'ph': 'rot', 'a': [four[0], four[1]], 'b': [four[2], four[3]], 'sa': null, 'sb': null});
  }
  return gs;
}

List _slot(J g, int s) => (s < 2 ? g['a'] : g['b']) as List;
bool _has(J g, int x) {
  final a = g['a'] as List, b = g['b'] as List;
  return a[0] == x || a[1] == x || b[0] == x || b[1] == x;
}

/// The mix schedule for any n (4-20): n*k/4 games, everybody plays k. Simulated annealing, same moves and same random
/// call order as the web, so a seed gives the same schedule.
List<J> tourMixShape(int n, [Rnd? rnd]) {
  final r = rnd ?? _sysRandom.nextDouble;
  final k = tourK(n), gCount = n * k ~/ 4;
  const iter = 2600;
  List<J>? best;
  num bc = 1e12;
  for (var rs = 0; rs < 3; rs++) {
    final gs = _mixInit(n, gCount, k, r);
    var c = tourMixCost(gs, n);
    var bestHere = jsonEncode(gs);
    var bcHere = c, still = 0;
    for (var it = 0; it < iter && c > 0; it++) {
      final temp = 12 * (1 - it / iter) + 0.3;
      final mv = r();
      final g1 = (r() * gCount).floor(), g2 = (r() * gCount).floor(), s1 = (r() * 4).floor(), s2 = (r() * 4).floor();
      void Function() undo;
      if (mv < 0.55) {
        if (g1 == g2) continue;
        final a = gs[g1], b = gs[g2];
        final x = _slot(a, s1)[s1 % 2] as int, y = _slot(b, s2)[s2 % 2] as int;
        if (x == y || _has(b, x) || _has(a, y)) continue;
        _slot(a, s1)[s1 % 2] = y;
        _slot(b, s2)[s2 % 2] = x;
        undo = () {
          _slot(a, s1)[s1 % 2] = x;
          _slot(b, s2)[s2 % 2] = y;
        };
      } else if (mv < 0.75) {
        if (s1 == s2) continue;
        final cg = gs[g1];
        final x = _slot(cg, s1)[s1 % 2] as int, y = _slot(cg, s2)[s2 % 2] as int;
        if ((s1 < 2) == (s2 < 2)) continue;
        _slot(cg, s1)[s1 % 2] = y;
        _slot(cg, s2)[s2 % 2] = x;
        undo = () {
          _slot(cg, s1)[s1 % 2] = x;
          _slot(cg, s2)[s2 % 2] = y;
        };
      } else if (mv < 0.9) {
        if (g1 == g2) continue;
        final t0 = gs[g1];
        gs[g1] = gs[g2];
        gs[g2] = t0;
        undo = () {
          final t1 = gs[g1];
          gs[g1] = gs[g2];
          gs[g2] = t1;
        };
      } else {
        if (g1 == g2) continue;
        final mg = gs.removeAt(g1);
        gs.insert(g2, mg);
        undo = () {
          final m2 = gs.removeAt(g2);
          gs.insert(g1, m2);
        };
      }
      final nc = tourMixCost(gs, n);
      if (nc <= c || r() < math.exp((c - nc) / temp)) {
        c = nc;
        if (c < bcHere) {
          bcHere = c;
          bestHere = jsonEncode(gs);
          still = 0;
        }
      } else {
        undo();
      }
      if (++still > 1400) break;
    }
    if (bcHere < bc) {
      bc = bcHere;
      best = [for (final g in jsonDecode(bestHere) as List) _dc(g) as J];
    }
    if (bc <= 0) break;
  }
  return best!;
}

/// A new tournament for the players of a session (4-20 user ids), format 2
J tourNew(List<String> uids, [Rnd? rnd]) {
  final n = uids.length;
  final ids = [for (var i = 0; i < n; i++) i];
  final coin = tourShuffle(ids, rnd);
  final games = tourMixShape(n, rnd);
  return {'v': 1, 'fmt': 2, 'n': n, 'q': tourPlayoffSize(n), 'ids': List<String>.of(uids), 'coin': coin, 'games': games, 'po': <J>[], 'drawn': false, 'semi': null, 'out': <J>[]};
}

List<J> tourAll(J t) => [for (final g in t['games'] as List) g as J, for (final g in t['po'] as List) g as J];
List<J> _po(J t) => [for (final g in t['po'] as List) g as J];
List<J> tourGames(J t) => [for (final g in t['games'] as List) g as J];

/// The session's tournament, only if it has the right shape (old or half-saved data counts as none)
J? tourOf(J? s) {
  final t = s == null ? null : s['tourney'];
  if (t is! Map) return null;
  final m = t is Map<String, dynamic> ? t : t.cast<String, dynamic>();
  if (m['v'] == 1 && m['games'] is List && m['po'] is List && m['ids'] is List && m['n'] == (m['ids'] as List).length && (m['fmt'] != 2 || tourSizeOk(m['n']))) return m;
  return null;
}

// ------------------------------------------------------------------ swaps (v242)

int _gi(J t, Object? g) => g is int ? g : tourAll(t).indexWhere((x) => identical(x, g));

/// The user id on position i in game g (a game map or its index); with no game: the CURRENT player of that position
String tourUid(J t, int i, [Object? g]) {
  final sw = (t['swaps'] as List?) ?? const [];
  final none = g == null;
  final gi = none ? -1 : _gi(t, g);
  var u = (t['ids'] as List)[i] as String;
  for (final x in sw) {
    if (_n(x['i']) != i) continue;
    if (none || gi < 0 || (gi >= _n(x['at']) && !_li(x['old']).contains(gi))) u = x['to'] as String;
  }
  return u;
}

int tourPosOf(J t, String u, [Object? g]) {
  for (var i = 0; i < _n(t['n']); i++) {
    if (tourUid(t, i, g) == u) return i;
  }
  return -1;
}

List<String> tourCurIds(J t) => [for (var i = 0; i < _n(t['n']); i++) tourUid(t, i)];

/// One-for-one swap in a session edit. keep = indexes of unplayed games that must stay as they are (a live game).
bool tourSwap(J? t, String? from, String? to, List<int>? keep, [NameOf? nameOf]) {
  if (t == null || from == null || to == null || from.isEmpty || to.isEmpty || from == to || tourComplete(t)) return false;
  final pos = tourPosOf(t, from);
  if (pos < 0 || tourPosOf(t, to) >= 0) return false;
  if (tourHurtOf(t, pos) != null) tourBackIn(t, pos, nameOf);
  final all = tourAll(t);
  var at = all.length;
  final old = <int>[];
  for (var k = 0; k < all.length; k++) {
    if (!tourDone(all[k])) {
      at = k;
      break;
    }
  }
  for (var k = at; k < all.length; k++) {
    if (tourDone(all[k]) || (keep ?? const []).contains(k)) old.add(k);
  }
  final x = <String, dynamic>{'i': pos, 'from': from, 'to': to, 'at': at};
  if (old.isNotEmpty) x['old'] = old;
  t['swaps'] = [...((t['swaps'] as List?) ?? const []), x];
  return true;
}

/// How a session edit changes the players: kind none | swap (from, to) | count (out, inn)
J tourPlayersChange(J? t, List<String>? oldPlayers, List<String>? newPlayers) {
  final np = newPlayers ?? const <String>[];
  final cur = t != null ? tourCurIds(t) : (oldPlayers ?? const <String>[]);
  final out = cur.where((u) => !np.contains(u)).toList(), inn = np.where((u) => !cur.contains(u)).toList();
  if (out.isEmpty && inn.isEmpty) return {'kind': 'none'};
  if (out.length == 1 && inn.length == 1) return {'kind': 'swap', 'from': out[0], 'to': inn[0]};
  return {'kind': 'count', 'out': out, 'inn': inn};
}

J? tourNext(J t) {
  for (final g in tourAll(t)) {
    if (!tourDone(g)) return g;
  }
  return null;
}

/// A best-of-3 series game that may be played in any order against the other series
bool tourAnyOrder(J? t, J? g) {
  if (t == null || g == null || g['ph'] != 'po' || tourDone(g) || _flag(g, 'wo') || _flag(g, 'v')) return false;
  return (_flag(g, 'th') || _flag(g, 'fin') || g['lab'] == 'T') && _po(t).any((x) => identical(x, g));
}

int tourAnyOrderCount(J? t) => t == null ? 0 : _po(t).where((g) => tourAnyOrder(t, g)).length;

/// Index of a game by its label when games moved; a rotation game has no label and keeps its index
int tourResolveGi(J? t, int gi, String? lab) {
  final all = t != null ? tourAll(t) : <J>[];
  if (lab == null || lab.isEmpty || (gi >= 0 && gi < all.length && all[gi]['lab'] == lab)) return gi;
  for (var i = 0; i < all.length; i++) {
    if (all[i]['lab'] == lab) return i;
  }
  return gi;
}

bool tourRotDone(J t) {
  final g = tourGames(t);
  return g.isNotEmpty && g.every(tourDone);
}

// ------------------------------------------------------------------ table and pairs

/// Rotation table rows {id, w, l, pf, pa, p}: wins, point difference, points for, the coin
List<J> tourStats(J t) {
  final n = _n(t['n']);
  final st = <int, J>{for (var i = 0; i < n; i++) i: {'id': i, 'w': 0, 'l': 0, 'pf': 0, 'pa': 0, 'p': 0}};
  for (final g in tourGames(t)) {
    if (!tourDone(g) || _flag(g, 'v')) continue;
    final on = tourOn(g);
    final sa = _n(g['sa']), sb = _n(g['sb']);
    if (_flag(g, 'wo')) {
      final aw = sa > sb;
      for (final x in (aw ? on.a : on.b)) {
        final s = st[x];
        if (s != null) {
          s['p']++;
          s['w']++;
        }
      }
      for (final x in (aw ? on.b : on.a)) {
        final s = st[x];
        if (s != null && x != g['woHurt']) {
          s['p']++;
          s['l']++;
        }
      }
      continue;
    }
    for (final x in on.a) {
      final s = st[x];
      if (s == null) continue;
      s['p']++;
      s['pf'] += sa;
      s['pa'] += sb;
      if (sa > sb) {
        s['w']++;
      } else {
        s['l']++;
      }
    }
    for (final x in on.b) {
      final s = st[x];
      if (s == null) continue;
      s['p']++;
      s['pf'] += sb;
      s['pa'] += sa;
      if (sb > sa) {
        s['w']++;
      } else {
        s['l']++;
      }
    }
  }
  final out = [for (var i = 0; i < n; i++) st[i]!];
  final coin = _li(t['coin']);
  _sort<J>(out, (x, y) {
    var c = (y['w'] as int) - (x['w'] as int);
    if (c != 0) return c;
    c = ((y['pf'] as int) - (y['pa'] as int)) - ((x['pf'] as int) - (x['pa'] as int));
    if (c != 0) return c;
    c = (y['pf'] as int) - (x['pf'] as int);
    if (c != 0) return c;
    c = coin.indexOf(x['id'] as int) - coin.indexOf(y['id'] as int);
    if (c != 0) return c;
    return (x['id'] as int) - (y['id'] as int);
  });
  return out;
}

/// Best with worst: #1+#n, #2+#n-1 ... seeded by the pair's combined point difference. Rows {m, ranks, diff, seed}.
List<J> tourPairs(J t) {
  final r = tourStats(t), n = tourQ(t);
  final out = <J>[];
  for (var k = 0; k < n / 2; k++) {
    final a = r[k], b = r[n - 1 - k];
    out.add({'m': [a['id'], b['id']], 'ranks': [k + 1, n - k], 'diff': ((a['pf'] as int) - (a['pa'] as int)) + ((b['pf'] as int) - (b['pa'] as int))});
  }
  _sort<J>(out, (x, y) {
    final c = (y['diff'] as int) - (x['diff'] as int);
    return c != 0 ? c : ((x['ranks'] as List)[0] as int) - ((y['ranks'] as List)[0] as int);
  });
  for (var i = 0; i < out.length; i++) {
    out[i]['seed'] = i + 1;
  }
  return out;
}

String tourSig(J t) => tourPairs(t).map((p) {
      final m = _li(p['m'])..sort();
      return m.join('-');
    }).join('|');

// ------------------------------------------------------------------ series (final, 3rd place)

List<J> tourFinals(J t) => _po(t).where((g) => _flag(g, 'fin')).toList();
List<J> tourThirds(J t) => _po(t).where((g) => _flag(g, 'th')).toList();
List<J> _ser(J t, String key) => _po(t).where((g) => _flag(g, key)).toList();
({int wa, int wb}) _serWins(J t, String key) {
  var wa = 0, wb = 0;
  for (final g in _ser(t, key)) {
    if (tourDone(g) && !_flag(g, 'v')) {
      if (_n(g['sa']) > _n(g['sb'])) {
        wa++;
      } else {
        wb++;
      }
    }
  }
  return (wa: wa, wb: wb);
}

String _boKey(String key) => key == 'fin' ? 'fi' : key;

/// Format of a series: 1 = one match, 2 = two matches (points decide), 3 = best of 3 (default)
int tourSerFmt(J? t, String key) {
  final b = t != null && t['bo'] is Map ? t['bo'] as Map : null;
  Object? v = b?[_boKey(key)];
  if (v == null && b != null && key == 'fin') v = b['fin'];
  return v == 1 || v == 2 ? v as int : 3;
}

int tourSerNeed(J t, String key) => tourSerFmt(t, key) == 1 ? 1 : 2;

({int pa, int pb}) tourSerPoints(J t, String key) {
  var pa = 0, pb = 0;
  for (final g in _ser(t, key)) {
    if (tourDone(g) && !_flag(g, 'v')) {
      pa += _n(g['sa']);
      pb += _n(g['sb']);
    }
  }
  return (pa: pa, pb: pb);
}

bool _serStop(int fmt, int wa, int wb, int pa, int pb) {
  if (fmt == 1) return wa + wb >= 1;
  if (wa >= 2 || wb >= 2) return true;
  return fmt == 2 && wa + wb >= 2 && pa != pb;
}

bool _serDecided(J t, String key) {
  final f = _ser(t, key);
  if (f.isNotEmpty && _flag(f[0], 'v')) return true;
  final w = _serWins(t, key), p = tourSerPoints(t, key);
  return _serStop(tourSerFmt(t, key), w.wa, w.wb, p.pa, p.pb);
}

/// "a" / "b" = the side that wins the series, "" = not decided (or void)
String tourSerWinner(J t, String key) {
  final f = _ser(t, key);
  if (f.isEmpty || _flag(f[0], 'v') || !_serDecided(t, key)) return '';
  final w = _serWins(t, key);
  if (w.wa != w.wb) return w.wa > w.wb ? 'a' : 'b';
  final p = tourSerPoints(t, key);
  return p.pa > p.pb ? 'a' : 'b';
}

({int wa, int wb}) tourFinalWins(J t) => _serWins(t, 'fin');
bool tourFinalDecided(J t) => _serDecided(t, 'fin');
({int wa, int wb}) tourThirdWins(J t) => _serWins(t, 'th');
bool tourThirdDecided(J t) => _serDecided(t, 'th');

int _w(J g) => _flag(g, 'v') ? -1 : (_n(g['sa']) > _n(g['sb']) ? _n(g['pa']) : _n(g['pb']));
int _l(J g) => _flag(g, 'v') ? -1 : (_n(g['sa']) > _n(g['sb']) ? _n(g['pb']) : _n(g['pa']));
List<int> _side(List<J> p, int x) => x >= 0 && x < p.length ? _li(p[x]['m']) : <int>[];

/// The out mark of a pair (seed - 1), or null
J? tourOutOf(J t, int p) {
  for (final o in (t['out'] as List?) ?? const []) {
    if (_n(o['p']) == p) return o as J;
  }
  return null;
}

int _serKeep(J t, String key) {
  final f = _ser(t, key), fmt = tourSerFmt(t, key);
  var wa = 0, wb = 0, pa = 0, pb = 0, keep = 0;
  for (var i = 0; i < f.length; i++) {
    if (_serStop(fmt, wa, wb, pa, pb)) break;
    keep = i + 1;
    if (!tourDone(f[i])) break;
    if (_flag(f[i], 'v')) break;
    if (_n(f[i]['sa']) > _n(f[i]['sb'])) {
      wa++;
    } else {
      wb++;
    }
    pa += _n(f[i]['sa']);
    pb += _n(f[i]['sb']);
  }
  return keep;
}

int tourFinalKeep(J t) => _serKeep(t, 'fin');

void _remap(J t, List<J> oldAll) {
  final sw = (t['swaps'] as List?) ?? const [];
  if (sw.isEmpty) return;
  final nw = tourAll(t);
  var same = oldAll.length == nw.length;
  if (same) {
    for (var i = 0; i < nw.length; i++) {
      if (!identical(oldAll[i], nw[i])) {
        same = false;
        break;
      }
    }
  }
  if (same) return;
  int ni(int i) => nw.indexWhere((g) => identical(g, oldAll[i]));
  var last = -1;
  for (var i = 0; i < oldAll.length; i++) {
    final x = ni(i);
    if (x > last) last = x;
  }
  for (final w in sw) {
    if (_n(w['at']) >= oldAll.length) {
      w['at'] = last + 1;
    } else {
      final x = ni(_n(w['at']));
      if (x >= 0) w['at'] = x;
    }
    if (w['old'] != null) w['old'] = [for (final i in _li(w['old'])) if (ni(i) >= 0) ni(i)];
  }
}

void _serGrow(J t, String key, String prefix) {
  final f = _ser(t, key), kept = f.sublist(0, math.min(_serKeep(t, key), f.length));
  final rest = _po(t).where((g) => !_flag(g, key)).toList();
  t['po'] = <J>[...rest, ...kept];
  final w = _serWins(t, key), pt = tourSerPoints(t, key);
  if (kept.isNotEmpty && kept.every(tourDone) && !_flag(kept[0], 'v') && !_serStop(tourSerFmt(t, key), w.wa, w.wb, pt.pa, pt.pb) && kept.length < 3) {
    final k = kept[0];
    final ng = <String, dynamic>{'ph': 'po', 'a': k['a'], 'b': k['b'], 'pa': k['pa'], 'pb': k['pb'], 'lab': '$prefix${kept.length + 1}', 'sa': null, 'sb': null};
    ng[key] = true;
    (t['po'] as List).add(ng);
  }
}

/// Trim series games the score no longer needs, add game 2 or 3 when a series asks for it
void tourSync(J t) {
  if (tourFinals(t).isEmpty && tourThirds(t).isEmpty) return;
  final oldAll = tourAll(t);
  _serGrow(t, 'th', 'T');
  _serGrow(t, 'fin', 'F');
  final base = _po(t).where((g) => !_flag(g, 'fin') && !_flag(g, 'th')).toList();
  t['po'] = <J>[...base, ...tourThirds(t), ...tourFinals(t)];
  _remap(t, oldAll);
}

bool tourCanFormat(J? t, String key) {
  if (t == null || tourComplete(t) || !(key == 'fin' || (key == 'th' && tourFmt(t) == 2))) return false;
  final f = _ser(t, key);
  return !(f.isNotEmpty && _flag(f[0], 'v'));
}

int _serPlayed(J t, String key) => _ser(t, key).where((g) => tourDone(g) && !_flag(g, 'wo') && !_flag(g, 'v')).length;

void _putFmt(J t, String key, int fmt) {
  final bo = <String, dynamic>{...((t['bo'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{})};
  if (key == 'fin') bo.remove('fin');
  if (fmt == 3) {
    bo.remove(_boKey(key));
  } else {
    bo[_boKey(key)] = fmt;
  }
  if (bo.isEmpty) {
    t.remove('bo');
  } else {
    t['bo'] = bo;
  }
}

/// The played matches (walkovers and void left out) a change of format would drop, worked out on a copy
int tourFormatLoss(J? t, String key, int fmt) {
  if (t == null) return 0;
  final c = tourClone(t);
  _putFmt(c, key, fmt);
  tourResolve(c);
  return math.max(0, _serPlayed(t, key) - _serPlayed(c, key));
}

bool tourSetFormat(J? t, String key, int fmt) {
  if ((fmt != 1 && fmt != 2 && fmt != 3) || !tourCanFormat(t, key) || tourSerFmt(t, key) == fmt) return false;
  _putFmt(t!, key, fmt);
  tourResolve(t);
  return true;
}

int tourShortenLoss(J? t, String key) => tourFormatLoss(t, key, 1);
bool tourCanShorten(J? t, String key) => t != null && tourCanFormat(t, key) && tourSerFmt(t, key) != 1 && _ser(t, key).isNotEmpty;
bool tourShorten(J? t, String key) => tourCanShorten(t, key) && tourSetFormat(t, key, 1);
bool tourLengthen(J? t, String key) => tourSetFormat(t, key, 3);

/// Remove one played game of a series (game 2 or 3) = decide the series by game 1. Returns {key, lost} or null.
J? tourRemoveGame(J? t, int gi) {
  if (t == null) return null;
  final all = tourAll(t);
  final g = gi >= 0 && gi < all.length ? all[gi] : null;
  final key = g != null && _flag(g, 'th') ? 'th' : (g != null && _flag(g, 'fin') ? 'fin' : '');
  if (g == null || key.isEmpty || !tourDone(g) || _flag(g, 'wo') || _flag(g, 'v') || _ser(t, key).indexWhere((x) => identical(x, g)) < 1) return null;
  final lost = tourShortenLoss(t, key);
  return tourShorten(t, key) ? {'key': key, 'lost': lost} : null;
}

// ------------------------------------------------------------------ playoff

/// Build the playoff games from what is drawn and played so far
void tourBuild(J t) {
  if (!tourRotDone(t) || t['drawn'] != true) {
    t['po'] = <J>[];
    return;
  }
  final p = tourPairs(t), kind = tourKind(t), f2 = tourFmt(t) == 2;
  J mk(List<int> x, String lab) => {'ph': 'po', 'a': _side(p, x[0]), 'b': _side(p, x[1]), 'pa': x[0], 'pb': x[1], 'lab': lab, 'sa': null, 'sb': null};
  if ((t['po'] as List).isEmpty) {
    if (kind == 'rr') {
      t['po'] = <J>[mk([0, 1], 'R1'), mk([0, 2], 'R2'), mk([1, 2], 'R3')];
    } else if (kind == 'final') {
      final f0 = mk([0, 1], 'F1');
      f0['fin'] = true;
      t['po'] = <J>[f0];
    } else {
      final o = t['semi'] != null ? _li(t['semi']) : [0, 1, 2, 3];
      t['po'] = <J>[mk([o[0], o[1]], 'S1'), mk([o[2], o[3]], 'S2')];
    }
  }
  final po = _po(t);
  if (kind == 'bracket' && po.length >= 2 && tourDone(po[0]) && tourDone(po[1])) {
    if (po.length == 2) {
      final g0 = po[0], g1 = po[1];
      final w1 = _w(g0), l1 = _l(g0), w2 = _w(g1), l2 = _l(g1);
      final th = <String, dynamic>{'ph': 'po', 'a': _side(p, l1), 'b': _side(p, l2), 'pa': l1, 'pb': l2, 'lab': f2 ? 'T1' : 'T', 'sa': null, 'sb': null};
      if (f2) th['th'] = true;
      (t['po'] as List).add(th);
      (t['po'] as List).add(<String, dynamic>{'ph': 'po', 'fin': true, 'a': _side(p, w1), 'b': _side(p, w2), 'pa': w1, 'pb': w2, 'lab': 'F1', 'sa': null, 'sb': null});
    }
    tourSync(t);
  } else if (kind == 'final') {
    tourSync(t);
  }
}

/// Draw the playoff once the rotation is played: format 1 draws the semis at random (8 players), format 2 seeds them
bool tourDraw(J t, [Rnd? rnd]) {
  if (!tourRotDone(t)) return false;
  t['drawn'] = true;
  t['semi'] = tourKind(t) == 'bracket' ? (tourFmt(t) == 2 ? [0, 3, 1, 2] : tourShuffle([0, 1, 2, 3], rnd)) : null;
  t['po'] = <J>[];
  t['out'] = <J>[];
  tourResolve(t);
  return true;
}

bool tourComplete(J t) {
  final po = _po(t);
  if (po.isEmpty || !po.every(tourDone)) return false;
  final kind = tourKind(t);
  if (kind == 'rr') return po.length == 3;
  if (kind == 'final') return tourFinalDecided(t);
  return po.length >= 4 && tourFinalDecided(t) && (tourFmt(t) == 1 || tourThirdDecided(t));
}

/// 0 rotation, 1 pairs waiting for the draw, 2 playoff running, 3 done
int tourPhase(J t) {
  if (!tourRotDone(t)) return 0;
  if (tourComplete(t)) return 3;
  return _po(t).any(tourDone) ? 2 : 1;
}

/// Round-robin table of the three pairs (top 6). Rows {i, w, l, d, f}.
List<J> tourPairTable(J t) {
  final p = tourPairs(t), f2 = tourFmt(t) == 2;
  final tab = [for (final x in p) <String, dynamic>{'i': _n(x['seed']) - 1, 'w': 0, 'l': 0, 'd': 0, 'f': 0}];
  final po = _po(t);
  bool isR(J g) => (g['lab'] as String).startsWith('R');
  for (final g in po) {
    if (!tourDone(g) || _flag(g, 'v') || !isR(g)) continue;
    final df = _n(g['sa']) - _n(g['sb']);
    final pa = _n(g['pa']), pb = _n(g['pb']);
    tab[pa]['d'] += df;
    tab[pb]['d'] -= df;
    tab[pa]['f'] += _n(g['sa']);
    tab[pb]['f'] += _n(g['sb']);
    if (df > 0) {
      tab[pa]['w']++;
      tab[pb]['l']++;
    } else {
      tab[pb]['w']++;
      tab[pa]['l']++;
    }
  }
  int h2h(int x, int y) {
    for (final g in po) {
      if (!tourDone(g) || _flag(g, 'v') || !isR(g)) continue;
      final pa = _n(g['pa']), pb = _n(g['pb']);
      if (pa == x && pb == y) return _n(g['sa']) > _n(g['sb']) ? -1 : 1;
      if (pa == y && pb == x) return _n(g['sa']) > _n(g['sb']) ? 1 : -1;
    }
    return 0;
  }

  _sort<J>(tab, (x, y) {
    var c = (y['w'] as int) - (x['w'] as int);
    if (c != 0) return c;
    c = (y['d'] as int) - (x['d'] as int);
    if (c != 0) return c;
    if (f2) {
      c = (y['f'] as int) - (x['f'] as int);
      if (c != 0) return c;
    }
    c = h2h(x['i'] as int, y['i'] as int);
    if (c != 0) return c;
    return (x['i'] as int) - (y['i'] as int);
  });
  return tab;
}

/// [1st, 2nd, 3rd] as pair numbers (seed - 1), once everything is played. Top 4: [1st, 2nd]. Null when not finished.
List<int>? tourOrder(J t) {
  if (!tourComplete(t)) return null;
  final kind = tourKind(t);
  if (kind == 'final') {
    final ff = tourFinals(t);
    final fa = tourSerWinner(t, 'fin') == 'a';
    if (_flag(ff[0], 'v')) return [-1, -1];
    return [fa ? _n(ff[0]['pa']) : _n(ff[0]['pb']), fa ? _n(ff[0]['pb']) : _n(ff[0]['pa'])];
  }
  if (kind == 'bracket') {
    final f0 = tourFinals(t)[0];
    final fa = tourSerWinner(t, 'fin') == 'a';
    int third;
    if (tourFmt(t) == 2) {
      final ts = tourThirds(t);
      third = ts.isEmpty || _flag(ts[0], 'v') ? -1 : (tourSerWinner(t, 'th') == 'a' ? _n(ts[0]['pa']) : _n(ts[0]['pb']));
    } else {
      third = _w(_po(t)[2]);
    }
    if (_flag(f0, 'v')) return [-1, -1, third];
    return [fa ? _n(f0['pa']) : _n(f0['pb']), fa ? _n(f0['pb']) : _n(f0['pa']), third];
  }
  return [for (final x in tourPairTable(t)) x['i'] as int];
}

/// Who partners and who meets whom in the rotation
J tourMeet(J t) {
  final pc = <String, int>{}, oc = <String, int>{};
  String k(int a, int b) => a < b ? '$a-$b' : '$b-$a';
  for (final g in tourGames(t)) {
    for (final tm in [_li(g['a']), _li(g['b'])]) {
      final x = k(tm[0], tm[1]);
      pc[x] = (pc[x] ?? 0) + 1;
    }
    for (final x in _li(g['a'])) {
      for (final y in _li(g['b'])) {
        final q = k(x, y);
        oc[q] = (oc[q] ?? 0) + 1;
      }
    }
  }
  final seen = {...pc.keys, ...oc.keys};
  final n = _n(t['n']);
  return {'pc': pc, 'oc': oc, 'cover': seen.length, 'total': n * (n - 1) ~/ 2, 'partners': pc.length};
}

bool tourScoreOk(Object? sa, Object? sb) {
  bool ok(Object? x) => x is int && x >= 0 && x <= tourMaxScore;
  return ok(sa) && ok(sb) && sa != sb;
}

R _try<R>(J g, int sa, int sb, R Function() fn) {
  final o = [g['sa'], g['sb']];
  g['sa'] = sa;
  g['sb'] = sb;
  final r = fn();
  g['sa'] = o[0];
  g['sb'] = o[1];
  return r;
}

/// What a correction of a played game would throw away: null, or {kind: pairs|semi|final|third, ...}
J? tourImpact(J t, J g, int sa, int sb) {
  if (!tourDone(g)) return null;
  final po = _po(t);
  final played = po.where(tourDone).length;
  if (g['ph'] == 'rot' && tourRotDone(t) && po.isNotEmpty) {
    final before = tourSig(t);
    final after = _try(g, sa, sb, () => (sig: tourSig(t), pairs: [for (final p in tourPairs(t)) _li(p['m'])]));
    final outs = ((t['out'] as List?) ?? const []).length;
    if (before != after.sig && (played > 0 || outs > 0)) return {'kind': 'pairs', 'pairs': after.pairs, 'played': played, 'outs': outs};
  }
  final i = po.indexWhere((x) => identical(x, g));
  if (_flag(g, 'wo') || _flag(g, 'v')) return null;
  if (g['ph'] == 'po' && tourKind(t) == 'bracket' && i >= 0 && i < 2 && po.length > 2) {
    final flip = (_n(g['sa']) > _n(g['sb'])) != (sa > sb);
    if (flip && (tourDone(po[2]) || tourFinals(t).any(tourDone))) return {'kind': 'semi'};
  }
  if (_flag(g, 'fin')) {
    final lost = _try(g, sa, sb, () => tourFinals(t).skip(tourFinalKeep(t)).any(tourDone));
    if (lost) return {'kind': 'final'};
  }
  if (_flag(g, 'th')) {
    final lostT = _try(g, sa, sb, () => tourThirds(t).skip(_serKeep(t, 'th')).any(tourDone));
    if (lostT) return {'kind': 'third'};
  }
  return null;
}

/// Write a score into a game and fix what depends on it. Returns {fixed, pairsChanged, semiReset} or {blocked: true}.
J tourApply(J t, J g, int sa, int sb) {
  if (_flag(g, 'wo') || _flag(g, 'v')) return {'fixed': false, 'pairsChanged': false, 'semiReset': false, 'blocked': true};
  final was = tourDone(g), oldA = was && _n(g['sa']) > _n(g['sb']);
  final res = <String, dynamic>{'fixed': was, 'pairsChanged': false, 'semiReset': false};
  final before = (g['ph'] == 'rot' && tourRotDone(t)) ? tourSig(t) : null;
  g['sa'] = sa;
  g['sb'] = sb;
  final po = _po(t);
  final i = po.indexWhere((x) => identical(x, g));
  if (g['ph'] == 'rot') {
    if (before != null && tourSig(t) != before) {
      t['po'] = <J>[];
      t['drawn'] = false;
      t['semi'] = null;
      t['out'] = <J>[];
      res['pairsChanged'] = true;
    }
    tourBuild(t);
  } else if (tourKind(t) == 'bracket' && i >= 0 && i < 2 && po.length > 2 && was && oldA != (sa > sb)) {
    (t['po'] as List).length = 2;
    res['semiReset'] = true;
    tourBuild(t);
  } else {
    tourBuild(t);
  }
  tourResolve(t);
  return res;
}

// ------------------------------------------------------------------ a pair that cannot continue (v228)

/// Give walkovers (21-0, flagged wo) for every game still to play that has a pair that is out; a game with nobody left is void.
void tourResolve(J t, [NameOf? nameOf]) {
  for (var it = 0; it < 30; it++) {
    tourBuild(t);
    var changed = false;
    for (final g in _po(t)) {
      if (tourDone(g)) continue;
      final na = _n(g['pa']) < 0 || tourOutOf(t, _n(g['pa'])) != null;
      final nb = _n(g['pb']) < 0 || tourOutOf(t, _n(g['pb'])) != null;
      if (na && nb) {
        g['sa'] = 0;
        g['sb'] = 0;
        g['v'] = true;
        changed = true;
      } else if (na) {
        g['sa'] = 0;
        g['sb'] = tourWo;
        g['wo'] = true;
        changed = true;
      } else if (nb) {
        g['sa'] = tourWo;
        g['sb'] = 0;
        g['wo'] = true;
        changed = true;
      }
    }
    if (_hurtFill(t, nameOf)) changed = true;
    if (!changed) break;
  }
}

String _clean(Object? note) {
  final s = (note ?? '').toString().replaceAll(RegExp(r'[\u0000-\u001f<>]'), '').trim();
  return s.length > 60 ? s.substring(0, 60) : s;
}

/// Mark a pair (seed - 1) out. Only once the pairs are drawn.
bool tourMarkOut(J? t, int p, String? why, [String? note]) {
  if (t == null || t['drawn'] != true || tourComplete(t) || p < 0 || p >= tourQ(t) / 2 || tourOutOf(t, p) != null) return false;
  final w = tourWhy.contains(why) ? why! : 'other';
  t['out'] = [...((t['out'] as List?) ?? const []), <String, dynamic>{'p': p, 'why': w, 'note': _clean(note)}];
  tourResolve(t);
  return true;
}

/// How many played games an undo would throw away
int tourUndoImpact(J t, int p) {
  if (tourOutOf(t, p) == null) return 0;
  final po = _po(t);
  if (!po.any((g) => _flag(g, 'wo') || _flag(g, 'v'))) return 0;
  if (tourKind(t) == 'bracket' && po.take(2).any((g) => _flag(g, 'wo') || _flag(g, 'v'))) {
    return po.skip(2).where((g) => tourDone(g) && !_flag(g, 'wo') && !_flag(g, 'v')).length;
  }
  return 0;
}

/// Bring a pair back: walkovers are cleared and given again to whoever is still out
bool tourUndoOut(J t, int p) {
  if (tourOutOf(t, p) == null) return false;
  t['out'] = [for (final o in t['out'] as List) if (_n(o['p']) != p) o];
  final po = _po(t);
  final semiFlag = tourKind(t) == 'bracket' && po.take(2).any((g) => _flag(g, 'wo') || _flag(g, 'v'));
  for (final g in po) {
    if (_flag(g, 'wo') || _flag(g, 'v')) {
      g['sa'] = null;
      g['sb'] = null;
      g.remove('wo');
      g.remove('v');
    }
  }
  if (semiFlag) (t['po'] as List).length = 2;
  tourResolve(t);
  return true;
}

// ------------------------------------------------------------------ stand-ins (v238)

/// Who is on court in a game, with the stand-ins in place
({List<int> a, List<int> b}) tourOn(J? g) {
  final subs = (g?['subs'] as List?) ?? const [];
  int m(int x) {
    for (final s in subs) {
      if (_n(s['from']) == x) return _n(s['to']);
    }
    return x;
  }

  return (a: [for (final x in _li(g?['a'])) m(x)], b: [for (final x in _li(g?['b'])) m(x)]);
}

List<int> _onList(J g) {
  final o = tourOn(g);
  return [...o.a, ...o.b];
}

J? tourHurtOf(J t, int i) {
  for (final h in (t['hurt'] as List?) ?? const []) {
    if (_n(h['i']) == i) return h as J;
  }
  return null;
}

/// The stand-in entry that put player `to` on court in this game, or null
J? tourSubOf(J? g, int to) {
  for (final s in (g?['subs'] as List?) ?? const []) {
    if (_n(s['to']) == to) return s as J;
  }
  return null;
}

bool _gone(J t, int i) {
  if (tourHurtOf(t, i) != null) return true;
  if (t['drawn'] != true || ((t['out'] as List?) ?? const []).isEmpty || !tourRotDone(t)) return false;
  final p = tourPairs(t);
  for (var k = 0; k < p.length; k++) {
    if (_li(p[k]['m']).contains(i)) return tourOutOf(t, k) != null;
  }
  return false;
}

/// Real games a player has played so far (walkovers and void games left out)
int tourPlayed(J t, int i) => tourAll(t).where((g) => tourDone(g) && !_flag(g, 'wo') && !_flag(g, 'v') && _onList(g).contains(i)).length;

int _load(J t, int i, J g) {
  final all = tourAll(t);
  final k = all.indexWhere((x) => identical(x, g));
  return all.take(k < 0 ? all.length : k).where((x) => !_flag(x, 'wo') && !_flag(x, 'v') && _onList(x).contains(i)).length;
}

/// Who may step in for `from` in this game. [on] = who is on court now (the live score may differ from the saved game)
List<int> tourEligible(J t, J g, int from, [List<int>? on]) {
  final o = on ?? _onList(g);
  return [for (var i = 0; i < _n(t['n']); i++) if (i != from && !o.contains(i) && !_gone(t, i)) i];
}

/// Everyone who may step in, best first: fewest games before this one, then name A-Z
List<int> tourRankEligible(J t, J g, int from, [NameOf? nameOf, List<int>? on]) {
  final e = tourEligible(t, g, from, on);
  final nm = nameOf ?? (int i) => '$i';
  _sort<int>(e, (x, y) {
    var c = _load(t, x, g) - _load(t, y, g);
    if (c != 0) return c;
    c = _localeCompare(nm(x), nm(y));
    if (c != 0) return c;
    return x - y;
  });
  return e;
}

/// The stand-in the app picks. -1 when nobody is free.
int tourAutoPick(J t, J g, int from, [NameOf? nameOf, List<int>? on]) {
  final e = tourRankEligible(t, g, from, nameOf, on);
  return e.isEmpty ? -1 : e[0];
}

/// How many games in a row player i is on court, ending with game g
int tourRowRun(J t, J g, int i) {
  final all = tourAll(t);
  var k = all.indexWhere((x) => identical(x, g)), n = 0;
  for (; k >= 0; k--) {
    final x = all[k];
    if (_flag(x, 'v') || (_flag(x, 'wo') && x['subs'] == null)) break;
    if (!_onList(x).contains(i)) break;
    n++;
  }
  return n;
}

void _setSub(J g, int from, int to, String why, String note) {
  final subs = [for (final s in (g['subs'] as List?) ?? const []) s as J];
  J? s;
  var k = 0;
  for (; k < subs.length; k++) {
    if (_n(subs[k]['to']) == from) {
      s = subs[k];
      break;
    }
  }
  if (s != null) {
    if (_n(s['from']) == to) {
      subs.removeAt(k);
    } else {
      s['to'] = to;
      s['why'] = why;
      s['note'] = note;
    }
  } else {
    subs.add({'from': from, 'to': to, 'why': why, 'note': note});
  }
  if (subs.isNotEmpty) {
    g['subs'] = subs;
  } else {
    g.remove('subs');
  }
}

void _hurtWO(J g, int i) {
  final on = tourOn(g), inA = on.a.contains(i);
  g['sa'] = inA ? 0 : tourWo;
  g['sb'] = inA ? tourWo : 0;
  g['wo'] = true;
  g['woHurt'] = i;
}

/// Every game still to play with a hurt player on court gets a stand-in, or a walkover when nobody is free.
bool _hurtFill(J t, NameOf? nameOf) {
  if (((t['hurt'] as List?) ?? const []).isEmpty) return false;
  var wo = false;
  for (final g in tourAll(t)) {
    for (var it = 0; it < 4; it++) {
      if (tourDone(g) || _flag(g, 'wo') || _flag(g, 'v')) break;
      final on = _onList(g);
      var p = -1;
      for (final x in on) {
        if (tourHurtOf(t, x) != null) {
          p = x;
          break;
        }
      }
      if (p < 0) break;
      final h = tourHurtOf(t, p)!, pick = tourAutoPick(t, g, p, nameOf);
      if (pick >= 0) {
        _setSub(g, p, pick, h['why'] as String, h['note'] as String);
      } else {
        _hurtWO(g, p);
        wo = true;
        break;
      }
    }
  }
  return wo;
}

/// Replace player `from` in game gi by `to` (-1 = nobody: walkover). [all] = `from` is out for every game left.
bool tourSub(J? t, int gi, int from, int to, String? why, String? note, bool all, [NameOf? nameOf]) {
  if (t == null) return false;
  final games = tourAll(t);
  final g = gi >= 0 && gi < games.length ? games[gi] : null;
  if (g == null || tourDone(g) || _flag(g, 'wo') || _flag(g, 'v') || tourComplete(t)) return false;
  if (!_onList(g).contains(from)) return false;
  if (to != -1 && !tourEligible(t, g, from).contains(to)) return false;
  if (to == -1 && tourEligible(t, g, from).isNotEmpty) return false;
  final w = tourWhy.contains(why) ? why! : 'other';
  final nt = _clean(note);
  if (all) {
    t['hurt'] = [
      for (final h in (t['hurt'] as List?) ?? const []) if (_n(h['i']) != from) h,
      <String, dynamic>{'i': from, 'why': w, 'note': nt}
    ];
  }
  if (to >= 0) {
    _setSub(g, from, to, w, nt);
  } else {
    _hurtWO(g, from);
  }
  tourResolve(t, nameOf);
  return true;
}

/// A hurt player can play again: the stand-ins and walkovers of the games not played yet are cleared
bool tourBackIn(J? t, int i, [NameOf? nameOf]) {
  if (t == null || tourHurtOf(t, i) == null || tourComplete(t)) return false;
  t['hurt'] = [for (final h in t['hurt'] as List) if (_n(h['i']) != i) h];
  final rotLocked = tourRotDone(t) && t['drawn'] == true;
  var semiFlag = false;
  for (final g in tourAll(t)) {
    if (_flag(g, 'wo') && g['woHurt'] == i && !(g['ph'] == 'rot' && rotLocked)) {
      final pi = _po(t).indexWhere((x) => identical(x, g));
      if (tourKind(t) == 'bracket' && pi >= 0 && pi < 2) semiFlag = true;
      g['sa'] = null;
      g['sb'] = null;
      g.remove('wo');
      g.remove('woHurt');
    }
    if (tourDone(g) || g['subs'] == null) continue;
    final subs = [for (final s in g['subs'] as List) if (_n(s['from']) != i) s];
    if (subs.isEmpty) {
      g.remove('subs');
    } else {
      g['subs'] = subs;
    }
  }
  if (semiFlag && _po(t).length > 2) (t['po'] as List).length = 2;
  tourResolve(t, nameOf);
  return true;
}

bool _sameSet(List<String> x, List<String> y) => x.length == y.length && x.every(y.contains);

/// A live score game came back. tour = {gi, lab, a, b (uids), subs: [{from, to, why, note, all}] (uids)}.
/// Returns false (and changes nothing) when the teams do not match or a stand-in is not allowed any more.
/// [win] = {startAt, endAt} in ms (v270: real duration for the estimate).
bool tourLiveApply(J? t, J? tour, int sa, int sb, List<String>? la, List<String>? lb, [NameOf? nameOf, J? win]) {
  if (t == null || tour == null) return false;
  final gi = tourResolveGi(t, _n(tour['gi']), tour['lab'] as String?);
  final all0 = tourAll(t);
  final g = gi >= 0 && gi < all0.length ? all0[gi] : null;
  if (g == null || tourDone(g) || _flag(g, 'wo') || _flag(g, 'v')) return false;
  final on = tourOn(g);
  final ea = [for (final p in on.a) tourUid(t, p, gi)], eb = [for (final p in on.b) tourUid(t, p, gi)];
  final subs = [for (final x in (tour['subs'] as List?) ?? const []) x as J];
  for (final x in subs) {
    for (final arr in [ea, eb]) {
      final k = arr.indexOf(x['from'] as String);
      if (k >= 0) arr[k] = x['to'] as String;
    }
  }
  final a = la ?? [for (final e in (tour['a'] as List? ?? const [])) e as String];
  final b = lb ?? [for (final e in (tour['b'] as List? ?? const [])) e as String];
  bool flip;
  if (_sameSet(ea, a) && _sameSet(eb, b)) {
    flip = false;
  } else if (_sameSet(ea, b) && _sameSet(eb, a)) {
    flip = true;
  } else {
    return false;
  }
  bool put(J x) {
    for (final s in subs) {
      final f = tourPosOf(x, s['from'] as String, gi), to = tourPosOf(x, s['to'] as String, gi);
      if (f < 0 || to < 0 || !tourSub(x, gi, f, to, s['why'] as String?, s['note'] as String?, s['all'] == true, nameOf)) return false;
    }
    return true;
  }

  if (subs.isNotEmpty && !put(tourClone(t))) return false;
  put(t);
  final gg = tourAll(t)[gi];
  tourApply(t, gg, flip ? sb : sa, flip ? sa : sb);
  final s0 = win?['startAt'], s1 = win?['endAt'];
  if (s0 is num && s1 is num && s1 > s0) {
    gg['t0'] = s0;
    gg['t1'] = s1;
  }
  return true;
}

// ------------------------------------------------------------------ the games as stats records

/// Match-like records for the real games of a session tournament (walkovers and void games are left out).
/// id `t:SID:N`, tid = session id. [s] is the session map (id, date, groupId, createdAt, courtName, tourney).
List<J> tourMatches(J s, [String? gid]) {
  final t = tourOf(s);
  final out = <J>[];
  if (t == null) return out;
  final base = flexMillis(s['createdAt']) ?? 0;
  void add(J g, int idx, String stage) {
    String uid(int i) => tourUid(t, i, idx);
    if (!tourDone(g) || _flag(g, 'wo') || _flag(g, 'v') || g['a'] is! List || g['b'] is! List || (g['a'] as List).length != 2 || (g['b'] as List).length != 2) return;
    final on = tourOn(g);
    final a = on.a.map(uid).toList(), b = on.b.map(uid).toList();
    if ([...a, ...b].any((u) => u.isEmpty)) return;
    out.add({
      'id': 't:${s['id']}:$idx', 'groupId': gid ?? ((s['groupId'] as String?) ?? ''), 'sessionId': s['id'], 'date': (s['date'] as String?) ?? '', 'type': 'md',
      'teamA': a, 'teamB': b, 'games': [{'a': g['sa'], 'b': g['sb']}], 'minutes': 0, 'court': (s['courtName'] as String?) ?? '', 'shuttles': 0,
      'mode': 'competition', 'createdBy': '', 'createdAt': base + idx, 'confirmed': true, 'tid': s['id'], 'tstage': stage,
    });
  }

  final games = tourGames(t), po = _po(t);
  for (var i = 0; i < games.length; i++) {
    add(games[i], i, 'rot');
  }
  for (var i = 0; i < po.length; i++) {
    add(po[i], games.length + i, po[i]['lab'] as String);
  }
  return out;
}

String _mKey(J m) {
  final g = (m['games'] is List && (m['games'] as List).isNotEmpty ? (m['games'] as List)[0] : const <String, dynamic>{}) as Map;
  final ka = ([for (final u in (m['teamA'] as List?) ?? const []) '$u']..sort()).join('+');
  final kb = ([for (final u in (m['teamB'] as List?) ?? const []) '$u']..sort()).join('+');
  final x = ['$ka=${_js(g['a'])}', '$kb=${_js(g['b'])}']..sort();
  return '${m['sessionId']}|${x.join('~')}';
}

String _js(Object? v) => v == null ? 'undefined' : '$v';

/// Saved matches plus the tournament games, oldest first. A tournament game also typed in as a normal match counts once.
List<J> tourMergeMatches(List<J>? real, List<J>? sessions, [String? gid]) {
  final res = [for (final m in real ?? const <J>[]) if (m['tid'] == null || m['tid'] == '') m];
  final seen = <String>{};
  for (final m in res) {
    final gs = m['games'];
    if (m['sessionId'] != null && m['sessionId'] != '' && m['teamA'] != null && m['teamB'] != null && gs is List && gs.isNotEmpty) seen.add(_mKey(m));
  }
  for (final s in sessions ?? const <J>[]) {
    for (final m in tourMatches(s, gid)) {
      if (!seen.contains(_mKey(m))) res.add(m);
    }
  }
  _sort<J>(res, (a, b) {
    final c = ((a['date'] as String?) ?? '').compareTo((b['date'] as String?) ?? '');
    return c != 0 ? c : ((a['createdAt'] as num?) ?? 0).compareTo((b['createdAt'] as num?) ?? 0).toInt();
  });
  return res;
}
