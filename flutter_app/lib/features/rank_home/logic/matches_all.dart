/// Port of the pure helpers of js/matches-all.js (maPeriodFrom, maGames, maFilter, maSummary, maGroup, maTimeRange, maSets).
library;

import '../../../core/core.dart';
import 'stat_match.dart';
import 'stats_core.dart';

/// Days drawn first on All matches; "Show older" adds this many. (The web used 30 days; the plan wants 20 at a time.)
const int maPageSize = 20;

/// js maPeriodFrom: month | 30d | 1y | all
String maPeriodFrom(String period, String today) {
  if (period == 'month') return '${today.substring(0, 7)}-01';
  if (period == '30d') {
    final d = DateTime.utc(int.parse(today.substring(0, 4)), int.parse(today.substring(5, 7)), int.parse(today.substring(8, 10)))
        .subtract(const Duration(days: 29));
    return isoOf(d);
  }
  if (period == '1y') return scopeFrom('1y', today);
  return '';
}

/// One decided game with its rating change (js maGames item)
class MaGame {
  const MaGame({required this.m, required this.won, required this.pts, required this.mine, required this.them, required this.d, required this.sid, required this.tid});
  final StatMatch m;
  final bool won;
  final int pts;
  final List<String> mine;
  final List<String> them;

  /// Rating change of this game for the player (null when unknown)
  final double? d;
  final String sid;
  final String tid;
}

/// js maGames: every decided game of uid, oldest first, with the rating change
List<MaGame> maGames(StatsEngine e, String uid) {
  final games = e.myGames(uid);
  final hist = e.elo.players[uid]?.history ?? const <RatingPoint>[];
  return [
    for (var i = 0; i < games.length; i++)
      MaGame(
        m: games[i].m,
        won: games[i].won,
        pts: games[i].pts,
        mine: games[i].mine,
        them: games[i].them,
        d: i < hist.length && hist[i].matchId == games[i].m.id ? hist[i].d : null,
        sid: games[i].m.sessionId,
        tid: games[i].m.tid,
      ),
  ];
}

class MaFilter {
  const MaFilter({this.from = '', this.result = 'all', this.type = 'all', this.partner = '', this.opp = '', this.oppPair = ''});

  /// First ISO date, '' = all
  final String from;

  /// all | won | lost
  final String result;

  /// all | doubles | singles | tournament
  final String type;
  final String partner;
  final String opp;

  /// A pairKey of both opponents
  final String oppPair;
}

/// js maFilter
List<MaGame> maFilter(List<MaGame> games, MaFilter f) => [
      for (final g in games)
        if (!(f.from.isNotEmpty && g.m.date.compareTo(f.from) < 0) &&
            !(f.result == 'won' && !g.won) &&
            !(f.result == 'lost' && g.won) &&
            !(f.type == 'doubles' && g.mine.length != 2) &&
            !(f.type == 'singles' && g.mine.length != 1) &&
            !(f.type == 'tournament' && g.tid.isEmpty) &&
            !(f.partner.isNotEmpty && !g.mine.contains(f.partner)) &&
            !(f.opp.isNotEmpty && !g.them.contains(f.opp)) &&
            !(f.oppPair.isNotEmpty && (g.them.length != 2 || pairKey(g.them) != f.oppPair)))
          g,
    ];

class MaSummary {
  const MaSummary(this.n, this.w, this.l, this.pct, this.delta);
  final int n;
  final int w;
  final int l;
  final String pct;
  final int delta;
}

/// js maSummary
MaSummary maSummary(List<MaGame> list) {
  var w = 0;
  var d = 0.0;
  for (final g in list) {
    if (g.won) w++;
    d += g.d ?? 0;
  }
  return MaSummary(list.length, w, list.length - w, pct(w, list.length), jsRound(d).toInt());
}

/// js maTimeRange: "19:00–21:00"
String maTimeRange(String time, double duration) {
  if (time.isEmpty) return '';
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(time);
  if (m == null || duration <= 0) return time;
  final mins = (int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!) + jsRound(duration * 60).toInt()) % 1440;
  return '$time–${(mins ~/ 60).toString().padLeft(2, '0')}:${(mins % 60).toString().padLeft(2, '0')}';
}

class MaBucket {
  final List<MaGame> games = [];
  int w = 0;
  int l = 0;
  double delta = 0;
  void bump(MaGame g) {
    games.add(g);
    if (g.won) {
      w++;
    } else {
      l++;
    }
    delta += g.d ?? 0;
  }
}

class MaSession extends MaBucket {
  MaSession(this.sid, this.s);
  final String sid;
  final SessionDoc s;
  bool tour = false;
}

class MaDay extends MaBucket {
  MaDay(this.date);
  final String date;
  final List<MaSession> sessions = [];
  MaBucket? other;
}

/// js maGroup: days newest first; inside a day, sessions by start time, then "other" (games with no session)
List<MaDay> maGroup(List<MaGame> list, List<SessionDoc> sessions) {
  final byS = {for (final s in sessions) s.id: s};
  final days = <String, MaDay>{};
  final order = <String>[];
  for (final g in list) {
    final date = g.m.date;
    var day = days[date];
    if (day == null) {
      day = days[date] = MaDay(date);
      order.add(date);
    }
    day.bump(g);
    final s = byS[g.sid];
    if (g.sid.isNotEmpty && s != null) {
      var so = day.sessions.where((x) => x.sid == g.sid).firstOrNull;
      if (so == null) {
        so = MaSession(g.sid, s);
        day.sessions.add(so);
      }
      if (g.tid.isNotEmpty) so.tour = true;
      so.bump(g);
    } else {
      (day.other ??= MaBucket()).bump(g);
    }
  }
  final sortedDates = stableSorted<String>(order, (a, b) => a.compareTo(b) < 0 ? 1 : (a.compareTo(b) > 0 ? -1 : 0));
  return [
    for (final date in sortedDates)
      days[date]!
        ..sessions.setAll(0, stableSorted<MaSession>(days[date]!.sessions, (a, b) => localeCompare(a.s.time.isEmpty ? '99:99' : a.s.time, b.s.time.isEmpty ? '99:99' : b.s.time))),
  ];
}

/// js maSets: sets with a score, from the viewer's side
List<({int? me, int? them})> maSets(MaGame g) {
  final mineA = g.m.teamA.contains(g.mine.first);
  return [
    for (final x in g.m.games)
      if (x.a != null || x.b != null) (me: mineA ? x.a : x.b, them: mineA ? x.b : x.a),
  ];
}
