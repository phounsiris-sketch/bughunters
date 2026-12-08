import 'dart:math';

import 'live_rules.dart';

/// State of the "Add score" form of the Games tab (web `gameForm`). Pure, so it can be tested without a screen.
class GameForm {
  GameForm({this.sessionId = '', this.id, this.type = 'md', List<String>? teamA, List<String>? teamB, this.a = '', this.b = '', this.minutes = ''})
      : teamA = teamA ?? <String>[],
        teamB = teamB ?? <String>[];

  /// A blank form for a session (type = the session's game type unless "any")
  factory GameForm.blank(String sessionId, String sessionGameType) =>
      GameForm(sessionId: sessionId, type: sessionGameType != 'any' && sessionGameType.isNotEmpty ? sessionGameType : 'md');

  /// Editing a saved match: only a single game fits the form (web editGame refuses several)
  static GameForm? edit(String sessionId, String matchId, {required String type, required List<String> teamA, required List<String> teamB, required List<({int? a, int? b})> games, int minutes = 0}) {
    if (games.length > 1) return null;
    final g = games.isEmpty ? (a: null, b: null) : games.first;
    return GameForm(
        sessionId: sessionId,
        id: matchId,
        type: type.isEmpty ? 'md' : type,
        teamA: [...teamA],
        teamB: [...teamB],
        a: g.a?.toString() ?? '',
        b: g.b?.toString() ?? '',
        minutes: minutes > 0 ? '$minutes' : '');
  }

  String sessionId;

  /// Set when editing a saved match
  String? id;
  String type;
  List<String> teamA;
  List<String> teamB;

  /// Typed scores (digits only, as text so an empty box stays empty)
  String a;
  String b;
  String minutes;

  int get size => type == 'singles' ? 1 : 2;

  /// Changing the type keeps at most [size] players per team
  void setType(String x) {
    type = x;
    teamA = teamA.take(size).toList();
    teamB = teamB.take(size).toList();
  }

  /// Tap a player chip of a team: untick, add, or (team full) drop the oldest and add
  void pick(String side, String uid) {
    final team = side == 'A' ? teamA : teamB;
    final i = team.indexOf(uid);
    if (i >= 0) {
      team.removeAt(i);
    } else if (team.length < size) {
      team.add(uid);
    } else {
      team.removeAt(0);
      team.add(uid);
    }
  }

  bool isTaken(String side, String uid) => (side == 'A' ? teamB : teamA).contains(uid);

  /// Typing: keep digits, at most 2, at most 99. Returns the cleaned text.
  String setScore(String k, String v) {
    final d = v.replaceAll(RegExp(r'\D'), '');
    final two = d.length > 2 ? d.substring(0, 2) : d;
    final out = two.isEmpty ? '' : '${min(99, int.parse(two))}';
    if (k == 'a') {
      a = out;
    } else {
      b = out;
    }
    return out;
  }

  /// The - / + buttons: an empty box starts at 20 (+) or 22 (-); stays within 0..cap
  void step(String k, int delta, int cap) {
    final cur = (k == 'a' ? a : b);
    final c = cur.isEmpty ? (delta > 0 ? 20 : 22) : int.parse(cur);
    setScore(k, '${max(0, min(cap, c + delta))}');
  }

  /// What the line under the score says
  ({String kind, ScoreProblem? problem, String? winner, String? score}) message(int cap) {
    if (a.isEmpty || b.isEmpty) return (kind: 'type', problem: null, winner: null, score: null);
    final x = int.parse(a), y = int.parse(b), p = scoreProblem(x, y, cap);
    if (p != null) return (kind: 'bad', problem: p, winner: null, score: null);
    return (kind: 'ok', problem: null, winner: x > y ? 'A' : 'B', score: '${max(x, y)}–${min(x, y)}');
  }

  /// Why the form cannot be saved yet: an i18n key (+ args) or null when it can
  ({String key, Map<String, Object?> args})? blocker(int cap) {
    if (teamA.length != size || teamB.length != size) return (key: 'pickTeams', args: {'n': size});
    if (a.isEmpty || b.isEmpty) return (key: 'scoreTypeBoth', args: {'cap': cap});
    final p = scoreProblem(int.parse(a), int.parse(b), cap);
    if (p != null) return (key: p.key, args: p.args);
    final m = int.tryParse(minutes) ?? 0;
    if (m != 0 && (m < 1 || m > 180)) return (key: 'minutesRange', args: const {});
    return null;
  }

  /// The fields of the match (web saveGame `data`): the same for a new and an edited match
  Map<String, dynamic> data() {
    final m = int.tryParse(minutes);
    return {
      'type': type,
      'teamA': [...teamA],
      'teamB': [...teamB],
      'games': [
        {'a': int.parse(a), 'b': int.parse(b)}
      ],
      'minutes': m == null || m == 0 ? null : m,
    };
  }

  /// A new match: [data] plus the fields the web adds (rules: createdBy == me, confirmed == false)
  Map<String, dynamic> newMatch({required String groupId, required String date, required String mode, required String uid, required int now}) => {
        ...data(),
        'groupId': groupId,
        'sessionId': sessionId,
        'date': date,
        'mode': mode.isEmpty ? 'competition' : mode,
        'court': null,
        'shuttles': 0,
        'createdBy': uid,
        'createdAt': now,
        'confirmed': false,
      };

  /// An edited match: [data] plus who changed it and when
  Map<String, dynamic> update({required String uid, required int now}) => {...data(), 'updatedBy': uid, 'updatedAt': now};
}
