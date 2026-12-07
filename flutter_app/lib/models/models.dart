/// Plain Dart models built from Firestore maps (see docs/data-model.md).
/// They take plain maps, so they can be unit tested without Firebase.

int? toMillis(Object? v) {
  if (v is num) return v.toInt();
  if (v is DateTime) return v.millisecondsSinceEpoch;
  return null;
}

String _str(Object? v) => v is String ? v : '';

List<String> _strList(Object? v) =>
    v is List ? v.whereType<String>().toList() : const <String>[];

class GroupInfo {
  const GroupInfo({required this.id, required this.name});
  final String id;
  final String name;
}

/// sessions/{id}
class Session {
  const Session({
    required this.id,
    required this.groupId,
    required this.date,
    required this.time,
    required this.durationHours,
    required this.courtName,
    required this.players,
    required this.status,
    required this.createdAtMs,
    required this.createdBy,
    required this.hasTournament,
  });

  final String id;
  final String groupId;

  /// "YYYY-MM-DD" (Bangkok wall-clock date), "" when unset.
  final String date;

  /// "HH:mm", "" when the session has no start time.
  final String time;

  /// Length in hours (web default 2 when missing).
  final double durationHours;
  final String courtName;
  final List<String> players;

  /// "", "cancelled" or "completed".
  final String status;
  final int? createdAtMs;
  final String createdBy;
  final bool hasTournament;

  factory Session.fromMap(String id, Map<String, dynamic> m) {
    final dur = m['duration'];
    return Session(
      id: id,
      groupId: _str(m['groupId']),
      date: _str(m['date']),
      time: _str(m['time']),
      durationHours: dur is num && dur > 0 ? dur.toDouble() : 2.0,
      courtName: _str(m['courtName']),
      players: _strList(m['players']),
      status: _str(m['status']),
      createdAtMs: toMillis(m['createdAt']),
      createdBy: _str(m['createdBy']),
      hasTournament: m['tourney'] is Map,
    );
  }
}

class GameScore {
  const GameScore({this.a, this.b});
  final int? a;
  final int? b;
}

/// matches/{id}: one saved match (best of N games) between two teams.
class MatchRecord {
  const MatchRecord({
    required this.id,
    required this.sessionId,
    required this.date,
    required this.type,
    required this.teamA,
    required this.teamB,
    required this.games,
    required this.createdAtMs,
    required this.confirmed,
  });

  final String id;
  final String sessionId;
  final String date;

  /// md | wd | xd | singles
  final String type;
  final List<String> teamA;
  final List<String> teamB;
  final List<GameScore> games;
  final int createdAtMs;
  final bool confirmed;

  factory MatchRecord.fromMap(String id, Map<String, dynamic> m) {
    final raw = m['games'];
    final games = <GameScore>[];
    if (raw is List) {
      for (final g in raw) {
        if (g is Map) {
          final a = g['a'];
          final b = g['b'];
          games.add(GameScore(a: a is num ? a.toInt() : null, b: b is num ? b.toInt() : null));
        }
      }
    }
    return MatchRecord(
      id: id,
      sessionId: _str(m['sessionId']),
      date: _str(m['date']),
      type: _str(m['type']),
      teamA: _strList(m['teamA']),
      teamB: _strList(m['teamB']),
      games: games,
      createdAtMs: toMillis(m['createdAt']) ?? 0,
      confirmed: m['confirmed'] == true,
    );
  }
}
