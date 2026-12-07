/// Port of js/stats.js lines 28-205: matchScore, matchWinner, pairKey and computeStats (the Elo ratings).
/// The web file is the source of truth; test/core/elo_parity_test.dart checks this port against fixtures
/// made by the web code itself (tool/make_fixtures.js).
///
/// Input matches must be OLDEST FIRST (the web sorts by date, then createdAt, and merges the games of
/// session tournaments in first: `tourMergeMatches`, ported by P4).
library;

import 'dart:math' as math;

import '../constants.dart' as k;
import '../models/field_utils.dart';
import '../models/play_models.dart';
import 'js_compat.dart';

/// What the Elo code needs of a match
class EloMatch {
  const EloMatch({
    required this.id,
    required this.date,
    required this.teamA,
    required this.teamB,
    required this.games,
    this.minutes = 0,
    this.valid = true,
  });

  /// From the raw map (`{id, date, teamA[], teamB[], games[{a,b}], minutes}`)
  factory EloMatch.fromMap(String id, Map<String, dynamic> m) => EloMatch(
        id: id,
        date: asStr(m['date']),
        teamA: asStrList(m['teamA']),
        teamB: asStrList(m['teamB']),
        games: asMapList(m['games']).map((g) => MatchGame(asIntOrNull(g['a']), asIntOrNull(g['b']))).toList(),
        minutes: asInt(m['minutes']),
        valid: m['teamA'] is List && m['teamB'] is List,
      );

  factory EloMatch.fromDoc(MatchDoc d) =>
      EloMatch(
        id: d.id,
        date: d.date,
        teamA: d.teamA,
        teamB: d.teamB,
        games: d.games,
        minutes: d.minutes,
        valid: d.raw['teamA'] is List && d.raw['teamB'] is List,
      );

  final String id;
  final String date;
  final List<String> teamA;
  final List<String> teamB;
  final List<MatchGame> games;
  final int minutes;

  /// false when the match has no teamA / teamB lists: the web skips such a match (js `!m.teamA || !m.teamB`)
  final bool valid;
}

/// js matchScore: games won by each team (pts = team A points minus team B points)
class MatchScore {
  const MatchScore(this.a, this.b, this.pts, this.games);
  final int a;
  final int b;
  final int pts;
  final int games;
}

MatchScore matchScore(EloMatch m) {
  var a = 0, b = 0, pts = 0, games = 0;
  for (final g in m.games) {
    if (g.a == null && g.b == null) continue;
    games++;
    pts += (g.a ?? 0) - (g.b ?? 0);
    if ((g.a ?? 0) > (g.b ?? 0)) {
      a++;
    } else if ((g.b ?? 0) > (g.a ?? 0)) {
      b++;
    }
  }
  return MatchScore(a, b, pts, games);
}

/// js matchWinner: "A", "B" or null for a draw
String? matchWinner(EloMatch m) {
  final s = matchScore(m);
  return s.a > s.b ? 'A' : (s.b > s.a ? 'B' : null);
}

/// js pairKey: the sorted uids joined by "+"
String pairKey(List<String> team) => (List<String>.of(team)..sort()).join('+');

String _monthKey(String date) => date.length >= 7 ? date.substring(0, 7) : date;

class WinCount {
  int n = 0;
  int w = 0;
}

class MonthStats {
  int played = 0;
  int wins = 0;
  int losses = 0;
  int minutes = 0;
  double? rating;
}

class RatingPoint {
  const RatingPoint(this.at, this.r, this.d, this.matchId);

  /// Match date
  final String at;

  /// Rating after the game
  final double r;

  /// Change of this game
  final double d;
  final String matchId;
}

/// Something that gets a rank: a player or a pair
abstract class _Rated {
  String get rankId;
  double get rating;
  int get comp;
  double? get monthStart;
  int? get compAtStart;
}

class PlayerStats implements _Rated {
  PlayerStats(this.uid);
  final String uid;
  @override
  double rating = k.ratingStart;

  /// Counted (decided) games
  @override
  int comp = 0;
  int played = 0;
  int wins = 0;
  int losses = 0;
  int minutes = 0;
  int ptsDiff = 0;
  int games = 0;
  int streak = 0;
  int maxStreak = 0;
  @override
  double? monthStart;
  @override
  int? compAtStart;
  int monthWins = 0;
  int monthLosses = 0;
  int monthPlayed = 0;
  int monthMinutes = 0;
  final List<RatingPoint> history = [];
  final Map<String, WinCount> partners = {};
  final Map<String, WinCount> opponents = {};
  final Map<String, MonthStats> byMonth = {};

  @override
  String get rankId => uid;
}

class PairStats implements _Rated {
  PairStats(this.key);
  final String key;
  @override
  double rating = k.ratingStart;
  @override
  int comp = 0;
  int wins = 0;
  int losses = 0;
  @override
  double? monthStart;
  @override
  int? compAtStart;
  int monthWins = 0;
  int monthLosses = 0;

  @override
  String get rankId => key;
}

/// One decided match for head to head views
class H2hEntry {
  const H2hEntry(this.matchId, this.winner, this.pts);
  final String matchId;

  /// "A" or "B"
  final String winner;
  final int pts;
}

class EloResult {
  const EloResult({
    required this.players,
    required this.pairs,
    required this.h2h,
    required this.ranked,
    required this.month,
    required this.playerRankChange,
    required this.pairRankChange,
  });

  final Map<String, PlayerStats> players;
  final Map<String, PairStats> pairs;
  final List<H2hEntry> h2h;

  /// Everyone with a counted game, settled players (10+ games) first, then by rating
  final List<PlayerStats> ranked;

  /// "yyyy-mm" the month stats are for
  final String month;

  /// Places gained since the start of the month (null = new this month)
  final Map<String, int?> playerRankChange;
  final Map<String, int?> pairRankChange;

  /// js ratingOf: rounded rating, 1500 for someone with no game
  int ratingOf(String uid) {
    final p = players[uid];
    return p == null ? k.ratingStart.toInt() : jsRound(p.rating).toInt();
  }

  /// js ratingText: a dash until the player has a counted game
  String ratingText(String uid) {
    final p = players[uid];
    return p != null && p.comp > 0 ? jsRound(p.rating).toInt().toString() : '–';
  }
}

/// js computeStats. [today] is the ISO date of "now" (`yyyy-mm-dd`, Bangkok): the web `_todayIso()`.
/// [matches] oldest first.
EloResult computeStats(List<EloMatch> matches, {required String today}) {
  final players = <String, PlayerStats>{};
  final pairs = <String, PairStats>{};
  final h2h = <H2hEntry>[];
  final month = today.length >= 7 ? today.substring(0, 7) : today;
  PlayerStats p0(String u) => players.putIfAbsent(u, () => PlayerStats(u));
  PairStats pr0(String key) => pairs.putIfAbsent(key, () => PairStats(key));

  for (final m in matches) {
    if (!m.valid) continue;
    final all = [...m.teamA, ...m.teamB];
    final mk = _monthKey(m.date);
    final inMonth = mk == month;
    for (final u in all) {
      final p = p0(u);
      p.played++;
      p.minutes += m.minutes;
      final bm = p.byMonth.putIfAbsent(mk, MonthStats.new);
      bm.played++;
      bm.minutes += m.minutes;
      if (inMonth) {
        p.monthPlayed++;
        p.monthMinutes += m.minutes;
      }
    }
    final w = matchWinner(m);
    // Every game with a score changes ratings: mode (fun | exercise | competition) is only a label
    if (w == null) continue;
    final a = m.teamA, b = m.teamB;
    if (a.isEmpty || b.isEmpty) continue; // invalid data: the web would produce NaN ratings
    final sc = matchScore(m);
    double avg(List<String> t) {
      var s = 0.0;
      for (final u in t) {
        s += p0(u).rating;
      }
      return s / t.length;
    }

    final ea = 1 / (1 + math.pow(10, (avg(b) - avg(a)) / 400));
    final sa = w == 'A' ? 1 : 0;
    final margin = 1 + math.min(sc.pts.abs() / math.max(1, sc.games), 15) / 30;
    final delta = k.ratingK * margin * (sa - ea);

    void apply(List<String> team, double d, bool won, int ptsForTeam, List<String> other) {
      for (final u in team) {
        final p = p0(u);
        if (inMonth && p.monthStart == null) {
          p.monthStart = p.rating;
          p.compAtStart = p.comp;
        }
        p.rating += d;
        p.comp++;
        p.games += sc.games;
        p.ptsDiff += ptsForTeam;
        if (won) {
          p.wins++;
          p.streak = p.streak >= 0 ? p.streak + 1 : 1;
        } else {
          p.losses++;
          p.streak = p.streak <= 0 ? p.streak - 1 : -1;
        }
        p.maxStreak = math.max(p.maxStreak, p.streak);
        if (inMonth) {
          if (won) {
            p.monthWins++;
          } else {
            p.monthLosses++;
          }
        }
        final bm = p.byMonth[mk]!;
        if (won) {
          bm.wins++;
        } else {
          bm.losses++;
        }
        bm.rating = p.rating;
        p.history.add(RatingPoint(m.date, p.rating, d, m.id));
        for (final v in team) {
          if (v != u) {
            final x = p.partners.putIfAbsent(v, WinCount.new);
            x.n++;
            if (won) x.w++;
          }
        }
        for (final v in other) {
          final x = p.opponents.putIfAbsent(v, WinCount.new);
          x.n++;
          if (won) x.w++;
        }
      }
    }

    apply(a, delta, sa == 1, sc.pts, b);
    apply(b, -delta, sa == 0, -sc.pts, a);
    if (a.length == 2 && b.length == 2) {
      final pa = pr0(pairKey(a)), pb = pr0(pairKey(b));
      final ep = 1 / (1 + math.pow(10, (pb.rating - pa.rating) / 400));
      final dp = k.ratingK * margin * (sa - ep);
      for (final x in [(pa, dp, sa == 1), (pb, -dp, sa == 0)]) {
        final pr = x.$1;
        if (inMonth && pr.monthStart == null) {
          pr.monthStart = pr.rating;
          pr.compAtStart = pr.comp;
        }
        pr.rating += x.$2;
        pr.comp++;
        if (x.$3) {
          pr.wins++;
        } else {
          pr.losses++;
        }
        if (inMonth) {
          if (x.$3) {
            pr.monthWins++;
          } else {
            pr.monthLosses++;
          }
        }
      }
    }
    h2h.add(H2hEntry(m.id, w, sc.pts));
  }

  // The individual ranking: everyone with a game, settled players first (fewer than rankMinMatches = provisional)
  int settledFlag(PlayerStats p) => p.comp >= k.rankMinMatches ? 1 : 0;
  final ranked = stableSorted<PlayerStats>(players.values.where((p) => p.comp > 0), (a, b) {
    final s = settledFlag(b) - settledFlag(a);
    return s != 0 ? s : signOf(b.rating - a.rating);
  });

  return EloResult(
    players: players,
    pairs: pairs,
    h2h: h2h,
    ranked: ranked,
    month: month,
    playerRankChange: _rankMaps<PlayerStats>(ranked, k.rankMinMatches),
    pairRankChange: _rankMaps<PairStats>(pairs.values.where((x) => x.comp > 0).toList(), 0),
  );
}

/// Rank change since the start of the month: position now vs position then (same ordering rules;
/// players or pairs with no game before this month are new = null). js rankMaps.
Map<String, int?> _rankMaps<T extends _Rated>(List<T> list, int settledMin) {
  final before = list.where((x) => (x.monthStart == null ? x.comp : x.compAtStart!) > 0).toList();
  double r0(T x) => x.monthStart ?? x.rating;
  int c0(T x) => x.monthStart == null ? x.comp : x.compAtStart!;
  int settled(int comp) => comp >= settledMin ? 1 : 0;
  final sortedBefore = stableSorted<T>(before, (a, b) {
    final s = settledMin > 0 ? settled(c0(b)) - settled(c0(a)) : 0;
    return s != 0 ? s : signOf(r0(b) - r0(a));
  });
  final then = <String, int>{};
  for (var i = 0; i < sortedBefore.length; i++) {
    then[sortedBefore[i].rankId] = i + 1;
  }
  final now = stableSorted<T>(list, (a, b) {
    final s = settledMin > 0 ? settled(b.comp) - settled(a.comp) : 0;
    return s != 0 ? s : signOf(b.rating - a.rating);
  });
  final change = <String, int?>{};
  for (var i = 0; i < now.length; i++) {
    final id = now[i].rankId;
    change[id] = then[id] == null ? null : then[id]! - (i + 1);
  }
  return change;
}
