import '../../../core/core.dart';

/// Port of js/public.js rules: confirmed / expired / start time, join-leave-waitlist, visible list, calendar counts.

const int publicGameTtlHours = 24;
const int publicGameMinPlayers = 4;
const int bkkMs = 7 * 3600 * 1000;

/// js gameConfirmed: at least 4 players (or all the places when fewer than 4)
bool gameConfirmed(OpenGameDoc g) {
  final slots = g.slots > 0 ? g.slots : publicGameMinPlayers;
  final need = slots < publicGameMinPlayers ? slots : publicGameMinPlayers;
  return g.players.length >= need;
}

/// js _gameExpired: open/full, not confirmed a day after it was posted
bool gameExpired(OpenGameDoc g, int nowMs) {
  final at = g.createdAtMs;
  return (g.status == 'open' || g.status == 'full') &&
      at != null &&
      at != 0 &&
      !gameConfirmed(g) &&
      nowMs > at + publicGameTtlHours * 3600000;
}

/// js gameStartMs: Vientiane time (UTC+7). 0 when date or time is missing.
int gameStartMs(String date, String time) {
  if (date.isEmpty || time.isEmpty) return 0;
  final d = date.split('-').map(int.parse).toList();
  final h = time.split(':').map(int.parse).toList();
  return DateTime.utc(d[0], d[1], d[2], h[0] - 7, h.length > 1 ? h[1] : 0).millisecondsSinceEpoch;
}

/// js defaultCloseAt (polls.js): voting / joining closes one day after posting, never after the start.
int defaultCloseAt(String date, String time, int createdMs) {
  if (date.isEmpty) return 0;
  final d = date.split('-').map(int.parse).toList();
  final tm = (time.isEmpty ? '00:00' : time).split(':').map((e) => int.tryParse(e) ?? 0).toList();
  final midnight = DateTime.utc(d[0], d[1], d[2]).millisecondsSinceEpoch - bkkMs;
  final start = DateTime.utc(d[0], d[1], d[2], tm[0], tm.length > 1 ? tm[1] : 0).millisecondsSinceEpoch - bkkMs;
  if (createdMs == 0) return midnight;
  final c = createdMs + 24 * 3600000;
  return c < start ? c : start;
}

/// Games shown on the Public tab: not over, city matches (or I am in / host it), host not blocked. Soonest first.
List<OpenGameDoc> visibleGames(
  List<OpenGameDoc> all, {
  required String city,
  required String me,
  required int nowMs,
  bool Function(String uid)? isBlocked,
}) {
  final out = all.where((g) {
    final end = gameStartMs(g.date, g.time) + (g.duration * 3600000).round();
    if (isBlocked != null && isBlocked(g.hostId)) return false;
    if (gameExpired(g, nowMs)) return false;
    if (end <= nowMs) return false;
    return city == 'all' || g.city == city || g.players.contains(me) || g.hostId == me;
  }).toList();
  out.sort((a, b) => gameStartMs(a.date, a.time).compareTo(gameStartMs(b.date, b.time)));
  return out;
}

/// Number of games per date (the calendar dots)
Map<String, int> gameCountsByDate(Iterable<OpenGameDoc> games) {
  final m = <String, int>{};
  for (final g in games) {
    m[g.date] = (m[g.date] ?? 0) + 1;
  }
  return m;
}

enum JoinOutcome { joined, joinedWaitlist, left }

class JoinResult {
  JoinResult(this.update, this.outcome);

  /// Field map for `openGames.patch` (dotted key `log.<uid>`): exactly the keys the rules allow
  /// (players, waitlist, status, fullAt, log)
  final Map<String, dynamic> update;
  final JoinOutcome outcome;

  /// i18n key of the toast
  String get toastKey => switch (outcome) {
        JoinOutcome.joined => 'joinedGame',
        JoinOutcome.joinedWaitlist => 'joinedWaitlist',
        JoinOutcome.left => 'leftGame',
      };
}

class GameClosed implements Exception {
  GameClosed(this.i18nKey);
  final String i18nKey;
}

/// js toggleGame, as a pure function over the freshly read game. Join when free, waitlist when full, leave (the first on
/// the waitlist moves up). Throws [GameClosed] when cancelled.
JoinResult toggleJoin(OpenGameDoc g, String me, int nowMs) {
  if (g.status != 'open' && g.status != 'full') throw GameClosed('gameCancelled');
  final players = [...g.players], wait = [...g.waitlist];
  late final String action;
  late final JoinOutcome outcome;
  if (players.contains(me)) {
    players.remove(me);
    if (wait.isNotEmpty) players.add(wait.removeAt(0));
    action = 'leave';
    outcome = JoinOutcome.left;
  } else if (wait.contains(me)) {
    wait.remove(me);
    action = 'leave';
    outcome = JoinOutcome.left;
  } else if (players.length < g.slots) {
    players.add(me);
    action = 'join';
    outcome = JoinOutcome.joined;
  } else {
    wait.add(me);
    action = 'wait';
    outcome = JoinOutcome.joinedWaitlist;
  }
  final status = players.length >= g.slots ? 'full' : 'open';
  return JoinResult({
    'players': players,
    'waitlist': wait,
    'status': status,
    if (status == 'full' && g.status != 'full') 'fullAt': nowMs,
    'log.$me': {'a': action, 'at': nowMs},
  }, outcome);
}

/// Fields written when a host posts a game (js submitGame). Exactly the web keys.
Map<String, dynamic> newGameData({
  required String hostId,
  required String title,
  required String date,
  required String time,
  required double duration,
  required String courtId,
  required String courtName,
  required String city,
  required int slots,
  required bool hostPlays,
  required String gameType,
  required String mode,
  String? levelMin,
  String? levelMax,
  required double price,
  required String currency,
  required bool dinner,
  required String note,
  required int nowMs,
  String? photoRef,
  String? seriesId,
}) {
  return {
    'hostId': hostId,
    'title': title,
    'date': date,
    'time': time,
    'duration': duration,
    'courtId': courtId,
    'courtName': courtName,
    'city': city,
    'slots': slots,
    'players': hostPlays ? [hostId] : <String>[],
    'waitlist': <String>[],
    'gameType': gameType,
    'mode': mode,
    'levelMin': (levelMin ?? '').isEmpty ? null : levelMin,
    'levelMax': (levelMax ?? '').isEmpty ? null : levelMax,
    'price': price,
    'currency': currency,
    'dinner': dinner,
    'note': note.trim(),
    'status': 'open',
    'log': <String, dynamic>{},
    'closesAt': defaultCloseAt(date, time, nowMs),
    'createdAt': nowMs,
    'photo': ?photoRef,
    'seriesId': ?seriesId,
  };
}

/// js _addDays on an ISO date
String addDays(String iso, int n) {
  final p = iso.split('-').map(int.parse).toList();
  return DateTime.utc(p[0], p[1], p[2] + n).toIso8601String().substring(0, 10);
}

/// Dates of a weekly series (js submitGame: 2..12 weeks) and the first one closes from now, the rest from the start
List<String> seriesDates(String date, int weeks) => [for (var k = 0; k < weeks; k++) addDays(date, 7 * k)];
