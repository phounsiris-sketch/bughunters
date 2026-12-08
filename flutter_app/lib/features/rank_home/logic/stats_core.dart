/// Port of js/stats-core.js: ONE source for the numbers every page shows about a player. Pure Dart, no Flutter.
/// Checked against fixtures made by the web code itself (test/features/rank_home/stats_core_parity_test.dart).
library;

import '../../../core/core.dart';
import 'stat_match.dart';

/// js STATS_SCOPES: [id, i18n key]
const List<(String, String)> statsScopes = [
  ('all', 'allTime'),
  ('month', 'thisMonth'),
  ('3m', 'period_3m'),
  ('6m', 'period_6m'),
  ('1y', 'period_1y'),
];

/// "5–3"
String fmtWL(int w, int l) => '$w–$l';

/// Whole percent or "–" (js pct)
String pct(int w, int n) => n > 0 ? '${jsRound(w / n * 100).toInt()}%' : '–';

String isoOf(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// js _periodStart(months): first day of a window that ends today (Oct 31 minus 3 months = Aug 1)
String periodStart(String today, int months) {
  final t = DateTime.utc(int.parse(today.substring(0, 4)), int.parse(today.substring(5, 7)), int.parse(today.substring(8, 10)));
  final day = t.day;
  final first = DateTime.utc(t.year, t.month - months, 1);
  final dim = DateTime.utc(first.year, first.month + 1, 0).day;
  final d = DateTime.utc(first.year, first.month, day < dim ? day : dim).add(const Duration(days: 1));
  return isoOf(d);
}

/// js scopeFrom: first ISO date of a scope ("" = from the beginning)
String scopeFrom(String scope, String today) {
  switch (scope) {
    case 'month':
      return '${today.substring(0, 7)}-01';
    case '3m':
      return periodStart(today, 3);
    case '6m':
      return periodStart(today, 6);
    case '1y':
      return periodStart(today, 12);
    default:
      return '';
  }
}

/// One decided game of a player (js _myGames item)
class MyGame {
  const MyGame(this.m, this.won, this.pts, this.mine, this.them);
  final StatMatch m;
  final bool won;

  /// Point difference from my side
  final int pts;
  final List<String> mine;
  final List<String> them;
}

class PlayerFacts {
  const PlayerFacts({
    required this.played,
    required this.decided,
    required this.wins,
    required this.losses,
    required this.winRate,
    required this.streakNow,
    required this.streakBest,
    required this.pts,
    required this.games,
  });
  final int played;
  final int decided;
  final int wins;
  final int losses;
  final int? winRate;
  final int streakNow;
  final int streakBest;
  final int pts;
  final List<MyGame> games;
}

class PartnerRow {
  PartnerRow(this.uid);
  final String uid;
  int n = 0;
  int w = 0;
  int get l => n - w;
  double get rate => w / n;
  int? pairRating;
}

class TopPair {
  const TopPair(this.key, this.rating, this.wins, this.losses, this.other);
  final String key;
  final int rating;
  final int wins;
  final int losses;
  final String other;
}

class RatingTrend {
  const RatingTrend(this.start, this.end, this.delta, this.peak, this.vals);
  final int start;
  final int end;
  final int delta;
  final int peak;

  /// start, then the rating after each game
  final List<double> vals;
}

class Insight {
  const Insight(this.key, {this.n, this.uid, this.pct});
  final String key;
  final int? n;
  final String? uid;
  final String? pct;
}

/// Everything computed from one list of games (oldest first). Build one per data change; it keeps its own memo.
class StatsEngine {
  StatsEngine(Iterable<StatMatch> matches, {required this.today, String Function(String uid)? nameOf})
      : matches = List.unmodifiable(matches),
        nameOf = nameOf ?? ((u) => u) {
    elo = computeStats([for (final m in this.matches) m.toElo()], today: today);
  }

  /// Oldest first
  final List<StatMatch> matches;
  final String today;

  /// js getUserName (used only to break ties in partner sorts)
  final String Function(String uid) nameOf;
  late final EloResult elo;

  final Map<String, PlayerFacts> _memo = {};

  String from(String scope) => scopeFrom(scope, today);

  /// js _myGames: decided games of uid, oldest first
  List<MyGame> myGames(String uid, [String fromIso = '']) {
    final out = <MyGame>[];
    for (final m in matches) {
      if (!m.has(uid)) continue;
      final w = m.winner;
      if (w == null) continue;
      if (fromIso.isNotEmpty && m.date.compareTo(fromIso) < 0) continue;
      final mineA = m.teamA.contains(uid);
      final sc = m.score;
      out.add(MyGame(m, (w == 'A') == mineA, mineA ? sc.pts : -sc.pts, mineA ? m.teamA : m.teamB, mineA ? m.teamB : m.teamA));
    }
    return out;
  }

  /// js statsFor
  PlayerFacts statsFor(String uid, [String scope = 'all']) => _memo.putIfAbsent('$uid|$scope', () => _statsForNow(uid, scope));

  PlayerFacts _statsForNow(String uid, String scope) {
    final f = from(scope);
    final games = myGames(uid, f);
    final played = matches.where((m) => m.has(uid) && (f.isEmpty || m.date.compareTo(f) >= 0)).length;
    final wins = games.where((x) => x.won).length;
    var run = 0, best = 0;
    for (final x in games) {
      run = x.won ? run + 1 : 0;
      if (run > best) best = run;
    }
    var now = 0;
    for (var i = games.length - 1; i >= 0 && games[i].won == games.last.won; i--) {
      now++;
    }
    final pts = games.fold<int>(0, (s, x) => s + x.pts);
    return PlayerFacts(
      played: played,
      decided: games.length,
      wins: wins,
      losses: games.length - wins,
      winRate: games.isNotEmpty ? jsRound(wins / games.length * 100).toInt() : null,
      streakNow: games.isNotEmpty ? (games.last.won ? now : -now) : 0,
      streakBest: best,
      pts: pts,
      games: games,
    );
  }

  /// js partnerList: partners with their record, in first-seen order
  List<PartnerRow> partnerList(String uid, [String scope = 'all']) {
    final map = <String, PartnerRow>{};
    for (final g in myGames(uid, from(scope))) {
      for (final u in g.mine) {
        if (u == uid) continue;
        final x = map.putIfAbsent(u, () => PartnerRow(u));
        x.n++;
        if (g.won) x.w++;
      }
    }
    return map.values.toList();
  }

  int _partnerSort(PartnerRow a, PartnerRow b) {
    final r = signOf(b.rate - a.rate);
    if (r != 0) return r;
    if (b.n != a.n) return b.n - a.n;
    if (b.w != a.w) return b.w - a.w;
    return localeCompare(nameOf(a.uid), nameOf(b.uid));
  }

  /// js bestPartnerOf: highest win rate with 5+ games together and more wins than losses
  PartnerRow? bestPartnerOf(String uid, [String scope = 'all']) {
    final l = stableSorted(partnerList(uid, scope).where((x) => x.n >= minPartnerGames && x.rate > 0.5), _partnerSort);
    return l.isEmpty ? null : l.first;
  }

  /// js worstPartnerOf: only a partner you really lose with
  PartnerRow? worstPartnerOf(String uid, [String scope = 'all']) {
    final l = stableSorted(partnerList(uid, scope).where((x) => x.n >= minPartnerGames), _partnerSort);
    final w = l.length > 1 ? l.last : null;
    return w != null && w.rate < 0.5 && w.rate < l.first.rate ? w : null;
  }

  /// js topPairOf
  TopPair? topPairOf(String uid) {
    PairStats? best;
    for (final p in elo.pairs.values) {
      if (!p.key.split('+').contains(uid) || p.comp < pairMinMatches) continue;
      if (best == null || p.rating > best.rating) best = p;
    }
    if (best == null) return null;
    return TopPair(best.key, jsRound(best.rating).toInt(), best.wins, best.losses, best.key.split('+').firstWhere((u) => u != uid, orElse: () => ''));
  }

  /// js topPairInGroup
  PairStats? topPairInGroup() {
    PairStats? best;
    for (final p in elo.pairs.values) {
      if (p.comp < pairMinMatches) continue;
      if (best == null || p.rating > best.rating || (p.rating == best.rating && p.comp > best.comp)) best = p;
    }
    return best;
  }

  /// js rankedFor
  List<PlayerStats> rankedFor(String scope) {
    final list = elo.ranked;
    if (scope.isEmpty || scope == 'all') return list;
    final f = from(scope);
    return [for (final p in list) if (myGames(p.uid, f).isNotEmpty) p];
  }

  /// js rankOf (0 = not in the list)
  int rankOf(String uid, String scope) {
    final l = rankedFor(scope);
    for (var i = 0; i < l.length; i++) {
      if (l[i].uid == uid) return i + 1;
    }
    return 0;
  }

  /// js formStrip: my last n results, newest first
  List<MyGame> formStrip(String uid, [int n = 5]) => myGames(uid).reversed.take(n).toList();

  /// js pairRecordsFor: {pairKey: (w, l)} from 2 v 2 games with a winner
  Map<String, ({int w, int l})> pairRecordsFor(String scope) {
    final f = from(scope);
    final out = <String, ({int w, int l})>{};
    for (final m in matches) {
      if (!m.valid || m.teamA.length != 2 || m.teamB.length != 2 || (f.isNotEmpty && m.date.compareTo(f) < 0)) continue;
      final w = m.winner;
      if (w == null) continue;
      for (final x in [('A', m.teamA), ('B', m.teamB)]) {
        final k = pairKey(x.$2);
        final r = out[k] ?? (w: 0, l: 0);
        out[k] = w == x.$1 ? (w: r.w + 1, l: r.l) : (w: r.w, l: r.l + 1);
      }
    }
    return out;
  }

  /// js partnersView: partners with their pair rating, most games first
  List<PartnerRow> partnersView(String uid, [String scope = 'all']) {
    final list = partnerList(uid, scope);
    for (final x in list) {
      final pr = elo.pairs[pairKey([uid, x.uid])];
      x.pairRating = pr != null && pr.comp > 0 ? jsRound(pr.rating).toInt() : null;
    }
    return stableSorted(list, (a, b) {
      if (b.n != a.n) return b.n - a.n;
      final r = signOf(b.rate - a.rate);
      return r != 0 ? r : localeCompare(nameOf(a.uid), nameOf(b.uid));
    });
  }

  /// js ratingTrend
  RatingTrend? ratingTrend(String uid, [String scope = 'all']) {
    final p = elo.players[uid];
    final f = from(scope);
    if (p == null || p.history.isEmpty) return null;
    var start = ratingStart;
    for (final h in p.history) {
      if (f.isNotEmpty && h.at.compareTo(f) < 0) start = h.r;
    }
    final inP = [for (final h in p.history) if (f.isEmpty || h.at.compareTo(f) >= 0) h];
    if (inP.isEmpty) return null;
    final vals = <double>[start, ...inP.map((h) => h.r)];
    final end = vals.last;
    var peak = vals.first;
    for (final v in vals) {
      if (v > peak) peak = v;
    }
    return RatingTrend(jsRound(start).toInt(), jsRound(end).toInt(), jsRound(end - start).toInt(), jsRound(peak).toInt(), vals);
  }

  /// js insightFor
  Insight insightFor(String uid, [String scope = 'all']) {
    final sf = statsFor(uid, scope);
    if (sf.decided < 3) return Insight('insLineStart', n: 3 - sf.decided);
    final bp = bestPartnerOf(uid, scope), wp = worstPartnerOf(uid, scope), tr = ratingTrend(uid, scope);
    if (sf.streakNow >= 3) return Insight('insLineStreak', n: sf.streakNow);
    if (wp != null && wp.rate <= 0.4) return Insight('insLineTough', uid: wp.uid, pct: pct(wp.w, wp.n));
    if (bp != null) return Insight('insLineBest', uid: bp.uid, pct: pct(bp.w, bp.n));
    if (tr != null && tr.delta > 0) return Insight('insLineUp', n: tr.delta);
    if (tr != null && tr.delta < 0) return Insight('insLineDown', n: tr.delta.abs());
    return Insight('insLineSteady', pct: pct(sf.wins, sf.decided));
  }
}
