// TEMP until P0 core: the only contract P3 needs that core does not have yet.
// P4 (tournament) consumes [LiveResult] through the engine's `onFinish`, and supplies the tournament pair
// preset / stand-in data through [TourneyLiveBridge]. When P0 adds the same types, delete this file and import core.

/// What a saved live game hands back to the caller (the web `tourFromLive(tour, a, b, la, lb, win)`).
class LiveResult {
  const LiveResult({
    required this.sid,
    required this.matchId,
    required this.teamA,
    required this.teamB,
    required this.scoreA,
    required this.scoreB,
    required this.startAt,
    required this.endAt,
    required this.minutes,
    this.tour,
    this.changes = const [],
    this.created = true,
  });

  final String sid;

  /// `{sid}_{gid}_{n}`
  final String matchId;
  final List<String> teamA;
  final List<String> teamB;
  final int scoreA;
  final int scoreB;
  final int startAt;
  final int endAt;
  final int minutes;

  /// The tournament data the game was started with (null for a normal game). Opaque for P3.
  final Map<String, dynamic>? tour;

  /// Who changed during the game (web `changes`: {out, in, at, sa, sb, swap?}), so the tournament can record stand-ins
  final List<Map<String, dynamic>> changes;

  /// false = the match id was already saved (a retry or a second phone)
  final bool created;

  /// "A" or "B"
  String get winner => scoreA > scoreB ? 'A' : 'B';
}

/// Implemented by the tournament package (P4). P3 never reads the content of `tour`.
abstract class TourneyLiveBridge {
  /// A tournament pair already set for this session (web tourLivePreset), or null
  Map<String, dynamic>? preset(String sid);

  /// A tournament game was saved: go back to the tournament screen (web tourFromLive)
  void onGameSaved(LiveResult result);
}
