/// Pure live score rules, ported 1:1 from js/livescore.js and js/stats.js (scoreProblem).
/// Tested against golden answers of the real JS (test/features/live/fixtures/live_golden.json).
library;

import 'dart:math';

import '../../../core/logic/js_compat.dart';
import 'live_game.dart';

const int lsStartPoints = 21;

/// Group cap: 30 only when the group says 30, else 31 (web maxPoints). `raw` = group.maxPoints as stored.
int capFromGroup(Object? raw) => raw is num && raw.toInt() == 30 ? 30 : 31;

class OverResult {
  const OverResult(this.done, this.winner);
  final bool done;
  final String? winner;
}

/// Is the game over? 21 with a 2 point lead, or the cap.
OverResult lsOver(int a, int b, int cap) {
  final hi = max(a, b), lo = min(a, b);
  final done = (hi >= lsStartPoints && hi - lo >= 2) || hi >= cap;
  return OverResult(done, done ? (a > b ? 'A' : 'B') : null);
}

/// Which team is one point from winning ("A", "B" or null). The web label is "GAME POINT".
String? lsGamePoint(int a, int b, int cap) {
  if (lsOver(a, b, cap).done) return null;
  if (lsOver(a + 1, b, cap).done && a >= b) return 'A';
  if (lsOver(a, b + 1, cap).done && b >= a) return 'B';
  return null;
}

/// Add (+1) or take away (-1) a point. Returns a new state; a finished game does not change.
LiveGame lsApply(LiveGame st, String side, int delta, int cap) {
  final n = st.copy();
  if (n.over != null) return n;
  if (delta > 0) {
    n.hist.add(HistPoint(side, n.serve));
    if (side == 'A') {
      n.sa += 1;
    } else {
      n.sb += 1;
    }
    n.serve = side;
    final r = lsOver(n.sa, n.sb, cap);
    if (r.done) n.over = r.winner;
  } else if ((side == 'A' ? n.sa : n.sb) > 0) {
    // take this side's latest point out of the history too, so Undo can never push a score below 0
    for (var i = n.hist.length - 1; i >= 0; i--) {
      if (n.hist[i].s != side) continue;
      if (i == n.hist.length - 1) n.serve = n.hist[i].serve;
      n.hist.removeAt(i);
      break;
    }
    if (side == 'A') {
      n.sa -= 1;
    } else {
      n.sb -= 1;
    }
  }
  return n;
}

/// Undo the last point of either team
LiveGame lsUndoLast(LiveGame st) {
  final n = st.copy();
  if (n.hist.isEmpty) return n;
  final last = n.hist.removeLast();
  if (last.s == 'A') {
    n.sa -= 1;
  } else {
    n.sb -= 1;
  }
  n.serve = last.serve;
  n.over = null;
  return n;
}

// ------------------------------------------------------------------------------------------ score problem

/// Why a typed score is not valid: an i18n key plus its `{placeholders}`
class ScoreProblem {
  const ScoreProblem(this.key, [this.args = const {}]);
  final String key;
  final Map<String, Object?> args;
  @override
  String toString() => 'ScoreProblem($key $args)';
}

/// js scoreProblem(a, b); null = valid
ScoreProblem? scoreProblem(int a, int b, int cap) {
  final hi = max(a, b), lo = min(a, b);
  if (hi < 21) return const ScoreProblem('scoreNeeds21');
  if (hi > cap) return ScoreProblem('scoreMaxCap', {'cap': cap});
  if (hi == 21 && lo <= 19) return null;
  if (hi == cap && lo == cap - 1) return null;
  if (lo >= 20 && hi - lo == 2) return null;
  if (lo < 20) return ScoreProblem('scoreOver21', {'lo': lo});
  return ScoreProblem('scoreLead2', {'w': min(lo + 2, cap), 'l': lo});
}

bool validGame(int a, int b, int cap) => scoreProblem(a, b, cap) == null;

// ------------------------------------------------------------------------------------------ series (best of)

/// Games needed to win the match: 2 for a rematch (win both), else ceil(bo / 2)
int lsNeed(LiveGame st) {
  final bo = st.bo;
  return bo == 2 ? 2 : (bo / 2).ceil();
}

/// Games won so far, counting the game that just finished
({int A, int B}) lsSeriesAfter(LiveGame st, String winner) {
  var a = st.swA, b = st.swB;
  if (winner == 'A') {
    a += 1;
  } else {
    b += 1;
  }
  return (A: a, B: b);
}

bool lsMatchDecided(LiveGame st, String winner) {
  final n = lsSeriesAfter(st, winner);
  final w = winner == 'A' ? n.A : n.B;
  return st.bo > 1 && (w >= lsNeed(st) || n.A + n.B >= st.bo);
}

/// What just ended: "game" (the match goes on), "match" (single game or the deciding game), "draw" (rematch 1-1).
String? lsEnd(LiveGame st) {
  final o = st.over;
  if (o == null) return null;
  if (st.bo == 1) return 'match';
  if (!lsMatchDecided(st, o)) return 'game';
  final n = lsSeriesAfter(st, o);
  return n.A == n.B ? 'draw' : 'match';
}

/// Games won and finished games to show: once a game is over it already counts (before it is saved)
({int A, int B, List<GameScore> gl}) lsShown(LiveGame st) {
  if (st.over == null) return (A: st.swA, B: st.swB, gl: st.gl);
  final n = lsSeriesAfter(st, st.over!);
  return (A: n.A, B: n.B, gl: [...st.gl, GameScore(st.sa, st.sb)]);
}

/// Badminton: players change ends after each game and at 11 in the deciding game.
/// "start-N" = a new game of a match begins, "mid" = 11 in the deciding game, "" = no question.
String lsEndsCode(LiveGame st) {
  if (st.over != null || st.bo < 2) return '';
  final idx = st.swA + st.swB;
  if (idx >= 1 && st.sa + st.sb == 0) return 'start-$idx';
  if (st.bo >= 3 && idx == 2 && max(st.sa, st.sb) >= 11) return 'mid';
  return '';
}

/// From the first point to the save, in whole minutes (1 to 180). Waiting before the first point is not counted.
({int startAt, int endAt, int minutes}) lsGameWindow({int? startedAt, int? firstAt, required int now}) {
  final start = (firstAt != null && firstAt != 0)
      ? firstAt
      : (startedAt != null && startedAt != 0)
          ? startedAt
          : now;
  final minutes = max(1, min(180, jsRound((now - start) / 60000).toInt()));
  return (startAt: start, endAt: now, minutes: minutes);
}

// ------------------------------------------------------------------------------------------ pairs

bool teamEq(List<String> x, List<String> y) {
  if (x.length != y.length) return false;
  final a = [...x]..sort(), b = [...y]..sort();
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Players of a team ordered by display name A to Z (web byNameAZ)
List<String> byNameAZ(Iterable<String> team, String Function(String uid) nameOf) {
  final l = [...team];
  return stableSorted<String>(l, (x, y) {
    final c = localeCompare(nameOf(x).toLowerCase(), nameOf(y).toLowerCase());
    return c != 0 ? c : (x.compareTo(y) < 0 ? -1 : 1);
  });
}

class PlayedGame {
  const PlayedGame(this.a, this.b);
  final List<String> a;
  final List<String> b;
}

class PairSuggestion {
  const PairSuggestion(this.a, this.b);
  final List<String> a;
  final List<String> b;
  @override
  String toString() => 'PairSuggestion($a vs $b)';
}

int _cmpList(List<Object> x, List<Object> y) {
  for (var i = 0; i < x.length; i++) {
    if (x[i] != y[i]) {
      final a = x[i], b = y[i];
      if (a is num && b is num) return a < b ? -1 : 1;
      return (a as String).compareTo(b as String) < 0 ? -1 : 1;
    }
  }
  return 0;
}

/// Who plays next: the fair rule of v285 (fewest games, rested longest, name A-Z; a fresh partnership when one
/// exists; singles prefer a new opponent). Null when there are too few players. Deterministic.
PairSuggestion? lsSuggestPair(List<String> players, List<PlayedGame> games, String type, String Function(String uid) nameOf) {
  final size = type == 'singles' ? 1 : 2, need = size * 2;
  final list = <String>[];
  final seen = <String>{};
  for (final u in players) {
    if (seen.add(u)) list.add(u);
  }
  if (list.length < need) return null;
  final cnt = <String, int>{}, last = <String, int>{}, tog = <String, int>{}, vs = <String, int>{}, whole = <String, int>{};
  String key(String x, String y) => x.compareTo(y) < 0 ? '$x|$y' : '$y|$x';
  String teamKey(List<String> arr) => ([...arr]..sort()).join('+');
  for (var i = 0; i < games.length; i++) {
    final A = games[i].a, B = games[i].b;
    for (final u in [...A, ...B]) {
      cnt[u] = (cnt[u] ?? 0) + 1;
      last[u] = i;
    }
    for (final T in [A, B]) {
      for (var x = 0; x < T.length; x++) {
        for (var y = x + 1; y < T.length; y++) {
          final k = key(T[x], T[y]);
          tog[k] = (tog[k] ?? 0) + 1;
        }
      }
    }
    for (final u in A) {
      for (final v in B) {
        final k = key(u, v);
        vs[k] = (vs[k] ?? 0) + 1;
      }
    }
    final wk = key(teamKey(A), teamKey(B));
    whole[wk] = (whole[wk] ?? 0) + 1;
  }
  final rank = [
    for (final u in list) (u: u, c: cnt[u] ?? 0, l: last[u] ?? -1, n: nameOf(u).toLowerCase()),
  ];
  final sorted = stableSorted<({String u, int c, int l, String n})>(
      rank, (p, q) => _cmpList([p.c, p.l, p.n, p.u], [q.c, q.l, q.n, q.u]));
  final cut = sorted[need - 1];
  final sure = <String>[], tie = <String>[];
  for (final o in sorted) {
    if (o.c < cut.c || (o.c == cut.c && o.l < cut.l)) {
      sure.add(o.u);
    } else if (o.c == cut.c && o.l == cut.l) {
      tie.add(o.u);
    }
  }
  final room = need - sure.length;
  final cands = <List<String>>[];
  void comb(int from, List<String> acc) {
    if (acc.length == room) {
      cands.add([...sure, ...acc]);
      return;
    }
    for (var i = from; i < tie.length; i++) {
      comb(i + 1, [...acc, tie[i]]);
    }
  }

  comb(0, []);
  if (size == 1) {
    ({List<String> q, int sc})? bp;
    for (final q in cands) {
      final sc = vs[key(q[0], q[1])] ?? 0;
      if (bp == null || sc < bp.sc) bp = (q: q, sc: sc);
    }
    return PairSuggestion([bp!.q[0]], [bp.q[1]]);
  }
  int past(List<String> T) => tog[key(T[0], T[1])] ?? 0;
  // the best of the 3 splits of 4 players: [has a repeated partner (0/1), past partnerships, same matchup count, index]
  ({List<List<String>> sp, List<int> sc}) bestSplit(List<String> q) {
    ({List<List<String>> sp, List<int> sc})? best;
    final splits = [
      [[q[0], q[1]], [q[2], q[3]]],
      [[q[0], q[2]], [q[1], q[3]]],
      [[q[0], q[3]], [q[1], q[2]]],
    ];
    for (var i = 0; i < splits.length; i++) {
      final sp = splits[i];
      final pp = past(sp[0]) + past(sp[1]);
      final sc = [pp == 0 ? 0 : 1, pp, whole[key(teamKey(sp[0]), teamKey(sp[1]))] ?? 0, i];
      if (best == null || _cmpList(sc, best.sc) < 0) best = (sp: sp, sc: sc);
    }
    return best!;
  }

  ({List<String> q, ({List<List<String>> sp, List<int> sc}) b})? pick;
  for (final q in cands) {
    final b = bestSplit(q);
    if (pick == null || _cmpList(b.sc.sublist(0, 3), pick.b.sc.sublist(0, 3)) < 0) pick = (q: q, b: b);
  }
  var chosen = pick!.b;
  if (chosen.sc[0] != 0) {
    // no fresh partnership: let the next least-played player in (at most 1 game above the chosen max)
    final maxC = pick.q.map((u) => cnt[u] ?? 0).reduce(max);
    ({({List<List<String>> sp, List<int> sc}) b, List<int> sc})? alt;
    for (var ri = 0; ri < sorted.length; ri++) {
      final o = sorted[ri];
      if (pick.q.contains(o.u) || o.c > maxC + 1) continue;
      for (final out in pick.q) {
        final q = [for (final u in pick.q) u == out ? o.u : u];
        final b = bestSplit(q);
        if (b.sc[0] != 0) continue;
        final sc = [ri, -(cnt[out] ?? 0), -(last[out] ?? -1)];
        if (alt == null || _cmpList(sc, alt.sc) < 0) alt = (b: b, sc: sc);
      }
    }
    if (alt != null) chosen = alt.b;
  }
  return PairSuggestion(chosen.sp[0], chosen.sp[1]);
}

/// Change player (tournament): who may come in, fewest matches this session first, then A-Z
List<String> lsChangeRank(List<String> pool, List<String> taken, Map<String, int> counts, String Function(String) nameOf) {
  final l = [for (final u in pool) if (!taken.contains(u)) u];
  return stableSorted<String>(l, (x, y) {
    final d = (counts[x] ?? 0) - (counts[y] ?? 0);
    if (d != 0) return d;
    final c = localeCompare(nameOf(x), nameOf(y));
    if (c != 0) return c;
    return x.compareTo(y) < 0 ? -1 : 1;
  });
}

/// Add-player sheet lists: session players not on court, and group members not in the session. `q` = search text.
({List<String> inSession, List<String> group}) lsAddLists(
    List<String> sessionPlayers, List<String> taken, List<String> roster, String q, String Function(String) nameOf) {
  final query = q.trim().toLowerCase();
  bool ok(String u) => query.isEmpty || nameOf(u).toLowerCase().contains(query);
  final a = [for (final u in sessionPlayers) if (!taken.contains(u) && ok(u)) u];
  final g = [for (final u in roster) if (!sessionPlayers.contains(u) && !taken.contains(u) && ok(u)) u];
  return (inSession: byNameAZ(a, nameOf), group: byNameAZ(g, nameOf));
}

// ------------------------------------------------------------------------------------------ boards

/// A board nobody touched for this long is ignored by readers
const int liveActiveMs = 90000;

/// A heartbeat older than this = the scorer is gone: another phone takes over without the question
const int liveBoardMs = 60000;

/// The one test for "this board is a game being played now" (web liveBoardActive)
bool liveBoardActive(Map<String, dynamic>? g, int now) {
  if (g == null) return false;
  final a = g['a'], b = g['b'];
  if (a is! List || b is! List || a.isEmpty || b.isEmpty) return false;
  if (g['phase'] == 'setup') return false;
  final hb = boardHeartbeatMs(g);
  return hb > 0 && now - hb < liveActiveMs;
}

/// Heartbeat of a board in ms: hbMs (cleaned), else hbAt (server time or number), else hb, else updatedAt
int boardHeartbeatMs(Map<String, dynamic> g) {
  final c = g['hbMs'];
  if (c is num) return c.toInt();
  final h = g['hbAt'];
  if (h is DateTime) return h.millisecondsSinceEpoch;
  if (h is num && h != 0) return h.toInt();
  final hb = g['hb'];
  if (hb is num && hb != 0) return hb.toInt();
  final u = g['updatedAt'];
  return u is num ? u.toInt() : 0;
}

/// What a new board state means for the screen that shows `prev`: "next" = a new game of the same session,
/// "other" = another session, "update" = the same game moved on, "keep" = nothing to compare
String lsFollowKind(Map<String, dynamic>? prev, Map<String, dynamic>? next) {
  if (prev == null || next == null) return 'keep';
  if (prev['sid'] != next['sid']) return 'other';
  if (prev['over'] != null && next['over'] == null) return 'next';
  return 'update';
}

/// What the watching screen shows: scorer swap XOR local mirror
bool lsViewSwapped(bool remote, bool mirror) => remote != mirror;

int _n(Object? v, [int hi = 99]) {
  final x = v is num ? v : (v is String ? num.tryParse(v) : null);
  if (x == null || !x.isFinite) return 0;
  final f = x.floor();
  return f > 0 ? min(f, hi) : 0;
}

String _jsq(Object? v) => (v == null ? '' : v.toString()).replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '');

final RegExp _hex6 = RegExp(r'^#[0-9a-fA-F]{6}$');

/// A board written by another phone is data from the network: only plain numbers, ids and known words get
/// through (web _lsClean). Returns a new map and adds `hbMs`.
Map<String, dynamic> cleanBoard(Map<String, dynamic> x0) {
  final x = <String, dynamic>{...x0};
  final sw = x['sw'] is Map ? x['sw'] as Map : const {};
  x['sa'] = _n(x['sa']);
  x['sb'] = _n(x['sb']);
  x['bo'] = max(1, min(5, _n(x['bo'], 5) == 0 ? 1 : _n(x['bo'], 5)));
  List<String> ids(Object? l) => [
        for (final u in (l is List ? l : const []).take(4))
          if (_jsq(u).isNotEmpty) _jsq(u)
      ];
  x['a'] = ids(x['a']);
  x['b'] = ids(x['b']);
  x['sw'] = {'A': _n(sw['A'], 5), 'B': _n(sw['B'], 5)};
  x['gl'] = [
    for (final g in (x['gl'] is List ? x['gl'] as List : const []).take(9))
      {'a': _n(g is Map ? g['a'] : null), 'b': _n(g is Map ? g['b'] : null)}
  ];
  x['serve'] = x['serve'] == 'B' ? 'B' : 'A';
  x['over'] = x['over'] == 'A' || x['over'] == 'B' ? x['over'] : null;
  x['theme'] = _n(x['theme']);
  final tcs = x['tc'] is List ? [for (final c in (x['tc'] as List).take(4)) c.toString()] : <String>[];
  x['tc'] = tcs.length == 4 && tcs.every(_hex6.hasMatch) ? tcs : null;
  x['test'] = x['test'] == true || (x['test'] is num && x['test'] != 0) || (x['test'] is String && (x['test'] as String).isNotEmpty);
  x['swap'] = x['swap'] == true;
  final sc = x['scorer'] is Map ? x['scorer'] as Map : null;
  String cut(Object? v, int n) {
    final s = (v ?? '').toString();
    return s.length > n ? s.substring(0, n) : s;
  }

  x['scorer'] = sc == null ? null : {'uid': _jsq(cut(sc['uid'], 1000)), 'dev': cut(sc['dev'], 20), 'name': cut(sc['name'], 60)};
  x['hbMs'] = boardHeartbeatMs(x);
  final ph = x['phase'];
  x['phase'] = ph == 'setup' || ph == 'count' || ph == 'over' ? ph : '';
  return x;
}
