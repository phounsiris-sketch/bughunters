import '../../../core/core.dart';

/// One game record for the stats code: a saved match, or a game made from a session tournament (then [tid] is set).
/// Mirrors the objects in the web `lastMatches` (js/stats.js).
class StatMatch {
  const StatMatch({
    required this.id,
    required this.date,
    required this.teamA,
    required this.teamB,
    required this.games,
    this.minutes = 0,
    this.sessionId = '',
    this.tid = '',
    this.createdBy = '',
    this.createdAt = 0,
    this.valid = true,
  });

  factory StatMatch.fromDoc(MatchDoc d) => StatMatch(
        id: d.id,
        date: d.date,
        teamA: d.teamA,
        teamB: d.teamB,
        games: d.games,
        minutes: d.minutes,
        sessionId: d.sessionId,
        tid: asStr(d.raw['tid']),
        createdBy: d.createdBy,
        createdAt: d.createdAtMs,
        valid: d.raw['teamA'] is List && d.raw['teamB'] is List,
      );

  /// From a plain map (tests and fixtures)
  factory StatMatch.fromMap(Map<String, dynamic> m) => StatMatch(
        id: asStr(m['id']),
        date: asStr(m['date']),
        teamA: asStrList(m['teamA']),
        teamB: asStrList(m['teamB']),
        games: asMapList(m['games']).map((g) => MatchGame(asIntOrNull(g['a']), asIntOrNull(g['b']))).toList(),
        minutes: asInt(m['minutes']),
        sessionId: asStr(m['sessionId']),
        tid: asStr(m['tid']),
        createdBy: asStr(m['createdBy']),
        createdAt: asInt(m['createdAt']),
        valid: m['teamA'] is List && m['teamB'] is List,
      );

  final String id;
  final String date;
  final List<String> teamA;
  final List<String> teamB;
  final List<MatchGame> games;
  final int minutes;
  final String sessionId;

  /// Tournament id (set on games that came from a session tournament)
  final String tid;
  final String createdBy;
  final int createdAt;

  /// false = no teamA / teamB lists (the web skips it)
  final bool valid;

  EloMatch toElo() => EloMatch(id: id, date: date, teamA: teamA, teamB: teamB, games: games, minutes: minutes, valid: valid);

  bool has(String uid) => valid && (teamA.contains(uid) || teamB.contains(uid));

  /// js matchWinner
  String? get winner => matchWinner(toElo());
  MatchScore get score => matchScore(toElo());
}

/// Oldest first: by date, then createdAt (js loadMatches sort)
List<StatMatch> sortOldestFirst(Iterable<StatMatch> list) =>
    stableSorted<StatMatch>(list, (a, b) {
      final c = localeCompare(a.date, b.date);
      return c != 0 ? c : a.createdAt - b.createdAt;
    });
