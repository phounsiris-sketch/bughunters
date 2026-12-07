import '../models/models.dart';

/// Pure logic ported from the web app (js/home.js, js/sessions.js, js/stats.js).

/// Bangkok is UTC+7, all session dates and times are Bangkok wall-clock
/// (js/polls.js BKK_MS).
const int bkkOffsetMs = 7 * 3600 * 1000;

class SessionWindow {
  const SessionWindow({required this.startMs, required this.endMs, required this.timed});
  final int startMs;
  final int endMs;
  final bool timed;
}

enum SessionPhase { soon, live, over }

/// Start/end of a session in epoch ms, or null when it has no date.
/// No time set: the whole day counts (web _sesWindow).
SessionWindow? sessionWindow(Session s) {
  final d = s.date.split('-');
  if (d.length != 3) return null;
  final y = int.tryParse(d[0]);
  final mo = int.tryParse(d[1]);
  final da = int.tryParse(d[2]);
  if (y == null || mo == null || da == null) return null;
  var h = 0;
  var mi = 0;
  var timed = false;
  final t = s.time.split(':');
  if (t.length >= 2) {
    final th = int.tryParse(t[0]);
    final tm = int.tryParse(t[1]);
    if (th != null && tm != null) {
      h = th;
      mi = tm;
      timed = true;
    }
  }
  final start = DateTime.utc(y, mo, da, h, mi).millisecondsSinceEpoch - bkkOffsetMs;
  final end = timed ? start + (s.durationHours * 3600 * 1000).round() : start + 24 * 3600 * 1000;
  return SessionWindow(startMs: start, endMs: end, timed: timed);
}

/// "live" while the slot runs, "soon" before it, "over" after it (web _sesPhase,
/// without the live-score board, which this prototype does not read).
SessionPhase sessionPhase(Session s, DateTime now) {
  if (s.status == 'cancelled' || s.status == 'completed') return SessionPhase.over;
  final w = sessionWindow(s);
  if (w == null) return SessionPhase.over;
  final ms = now.millisecondsSinceEpoch;
  if (!w.timed) return ms < w.endMs ? SessionPhase.soon : SessionPhase.over;
  if (ms < w.startMs) return SessionPhase.soon;
  return ms < w.endMs ? SessionPhase.live : SessionPhase.over;
}

/// Local date as "YYYY-MM-DD".
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class HomeSessions {
  const HomeSessions({required this.upcoming, required this.recent});

  /// Not over yet (playing now first, then soonest first).
  final List<Session> upcoming;

  /// Over (or cancelled / completed) within the last 30 days, newest first.
  final List<Session> recent;
}

/// The web "Sessions" list: last 30 days plus what is coming up.
HomeSessions splitSessions(List<Session> all, DateTime now) {
  final cutoff = isoDate(now.subtract(const Duration(days: 30)));
  final upcoming = <Session>[];
  final recent = <Session>[];
  for (final s in all) {
    if (s.date.isEmpty) continue;
    if (sessionPhase(s, now) == SessionPhase.over) {
      if (s.date.compareTo(cutoff) >= 0) recent.add(s);
    } else {
      upcoming.add(s);
    }
  }
  String key(Session s) => '${s.date} ${s.time}';
  upcoming.sort((a, b) {
    final la = sessionPhase(a, now) == SessionPhase.live ? 0 : 1;
    final lb = sessionPhase(b, now) == SessionPhase.live ? 0 : 1;
    return la != lb ? la - lb : key(a).compareTo(key(b));
  });
  recent.sort((a, b) => key(b).compareTo(key(a)));
  return HomeSessions(upcoming: upcoming, recent: recent);
}

/// Games won by each team (web matchScore). pts = team A points minus team B points.
class MatchScore {
  const MatchScore({required this.a, required this.b, required this.pts, required this.games});
  final int a;
  final int b;
  final int pts;
  final int games;
}

MatchScore matchScore(List<GameScore> games) {
  var a = 0, b = 0, pts = 0, n = 0;
  for (final g in games) {
    if (g.a == null && g.b == null) continue;
    n++;
    final ga = g.a ?? 0, gb = g.b ?? 0;
    pts += ga - gb;
    if (ga > gb) {
      a++;
    } else if (gb > ga) {
      b++;
    }
  }
  return MatchScore(a: a, b: b, pts: pts, games: n);
}

/// "A", "B" or null for a draw / no score (web matchWinner).
String? matchWinner(MatchScore s) => s.a > s.b ? 'A' : (s.b > s.a ? 'B' : null);

/// "21-15, 18-21, 21-19" with an en dash, only games that have a score.
String gamesText(List<GameScore> games) => games
    .where((g) => g.a != null || g.b != null)
    .map((g) => '${g.a ?? 0}–${g.b ?? 0}')
    .join(', ');
