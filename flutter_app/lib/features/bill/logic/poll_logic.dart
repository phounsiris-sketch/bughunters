/// Port of the pure parts of js/polls.js: poll model (old and new shape), voting deadline, vote changes,
/// swap of a player, legacy migration, weekly series. Same field names and rules as the web.
library;

import 'package:godsmash/core/core.dart';

import 'format.dart';

/// The poll as the UI reads it (js normalizePoll): old multi-option polls are shown as Join / Skip.
class NormPoll {
  const NormPoll({
    required this.date,
    required this.time,
    required this.duration,
    required this.courtId,
    required this.courtName,
    required this.answers,
    required this.responses,
    required this.responseFor,
  });
  final String date;
  final String time;
  final double duration;
  final String courtId;
  final String courtName;
  final List<String> answers;

  /// uid -> index of the chosen answer
  final Map<String, int> responses;
  final Map<String, String> responseFor;

  /// uids that chose answer [idx] (0 = joining)
  List<String> uidsFor(int idx) => [for (final e in responses.entries) if (e.value == idx) e.key];
}

Map<String, int> _intMap(Object? v) => v is Map ? {for (final e in v.entries) if (e.value is num) e.key.toString(): (e.value as num).toInt()} : <String, int>{};

NormPoll normalizePoll(PollDoc p) {
  final raw = p.raw;
  if (raw['answers'] is List) {
    return NormPoll(
      date: p.date,
      time: p.time,
      duration: p.duration,
      courtId: p.courtId,
      courtName: p.courtName,
      answers: p.answers,
      responses: _intMap(raw['responses']),
      responseFor: {for (final e in p.responseFor.entries) e.key: '${e.value}'},
    );
  }
  // old multi-option poll
  final idx = raw['confirmedOption'] is num ? (raw['confirmedOption'] as num).toInt() : 0;
  final opts = raw['options'] is List ? raw['options'] as List : const [];
  final opt = idx < opts.length && opts[idx] is Map ? Map<String, dynamic>.from(opts[idx] as Map) : <String, dynamic>{};
  final votes = raw['votes'] is Map ? raw['votes'] as Map : const {};
  final responses = <String, int>{};
  final list = votes['$idx'] ?? votes[idx];
  if (list is List) {
    for (final u in list) {
      responses['$u'] = 0;
    }
  }
  return NormPoll(
    date: asStr(opt['date']),
    time: asStr(opt['time']),
    duration: asDouble(opt['duration'], 2),
    courtId: asStr(opt['courtId']),
    courtName: asStr(opt['courtName']),
    answers: [t('answerJoin'), t('answerSkip')],
    responses: responses,
    responseFor: const {},
  );
}

/// Join / Skip in the reader's language, whichever language the poll was made in (js answerLabel)
String answerLabel(String a) {
  if (a == 'Join' || a == 'ມາ') return t('answerJoin');
  if (a == 'Skip' || a == 'ບໍ່ມາ') return t('answerSkip');
  return a;
}

/// js defaultCloseAt. With a creation time: 24 hours after the poll is made, never later than the start time.
/// Without one ([createdMs] 0): midnight before the game day (later weeks of a weekly series).
int defaultCloseAt(String? date, String? time, int createdMs) {
  if (date == null || date.isEmpty) return 0;
  final d = date.split('-').map((x) => int.tryParse(x) ?? 0).toList();
  final tm = (time == null || time.isEmpty ? '00:00' : time).split(':').map((x) => int.tryParse(x) ?? 0).toList();
  final midnight = DateTime.utc(d[0], d[1], d[2]).millisecondsSinceEpoch - bkkMs;
  final start = DateTime.utc(d[0], d[1], d[2], tm[0], tm.length > 1 ? tm[1] : 0).millisecondsSinceEpoch - bkkMs;
  if (createdMs == 0) return midnight;
  final day = createdMs + 24 * 3600000;
  return day < start ? day : start;
}

/// js pollClosesAt
int pollClosesAt(PollDoc p) {
  final c = p.closesAtMs;
  if (c != null && c != 0) return c;
  final np = normalizePoll(p);
  return defaultCloseAt(np.date, np.time, p.createdAtMs ?? 0);
}

bool isPollOpenStatus(PollDoc p) => p.status == 'draft' || p.status == 'open';

/// js pollVotingOpen
bool pollVotingOpen(PollDoc p, int nowMs) => isPollOpenStatus(p) && nowMs < pollClosesAt(p);

/// js isPollArchived: cancelled, or the play date has passed
bool isPollArchived(PollDoc p, String today) {
  if (p.status == 'cancelled') return true;
  final np = normalizePoll(p);
  return np.date.isNotEmpty && np.date.compareTo(today) < 0;
}

/// draft | confirmed | cancelled (js _pollStatusKey)
String pollStatusKey(PollDoc p) => p.status == 'confirmed' ? 'confirmed' : (p.status == 'cancelled' ? 'cancelled' : 'draft');

/// js minPlayersSetting: the group's minPlayers, 4 when unset
int minPlayersOf(GroupDoc? g) => (g?.minPlayers ?? 4) > 0 ? (g?.minPlayers ?? 4) : 4;

int pollMinPlayers(PollDoc p, int groupMin) => p.raw['minPlayers'] is num && (p.raw['minPlayers'] as num) > 0 ? (p.raw['minPlayers'] as num).toInt() : groupMin;

/// js _markReached: first time Join answers reach the minimum, remember when. Returns the field map to add.
Map<String, dynamic> markReached(PollDoc p, Map<String, int> responses, int groupMin, int nowMs) {
  if (p.reachedAtMs != null && p.reachedAtMs != 0) return const {};
  final joins = responses.values.where((v) => v == 0).length;
  return joins >= pollMinPlayers(p, groupMin) ? {'reachedAt': nowMs} : const {};
}

/// The field update of "tap answer [idx]" (js respondPoll): tapping my current answer clears it.
/// Returns the dotted-key update. [full] has the vote log and `reachedAt`; [basic] only the answer (older rules).
({Map<String, dynamic> basic, Map<String, dynamic> full}) voteFields(PollDoc p, String uid, int idx, int groupMin, int nowMs) {
  final responses = Map<String, int>.from(normalizePoll(p).responses);
  final next = responses[uid] == idx ? -1 : idx;
  if (next == -1) {
    responses.remove(uid);
  } else {
    responses[uid] = next;
  }
  final basic = <String, dynamic>{'responses.$uid': next == -1 ? FieldOp.delete : next};
  final full = <String, dynamic>{
    ...basic,
    'voteLog.$uid': {'a': next, 'at': nowMs, 'by': uid},
    ...markReached(p, responses, groupMin, nowMs),
  };
  return (basic: basic, full: full);
}

/// js pollVoteChanges: rows the organiser changed in the sheet, { uid: newAnswer (-1 = no answer) }
Map<String, int> pollVoteChanges(Map<String, int> initial, Map<String, int> chosen) {
  final out = <String, int>{};
  for (final u in {...initial.keys, ...chosen.keys}) {
    final was = initial[u] ?? -1, now = chosen[u] ?? -1;
    if (was != now) out[u] = now;
  }
  return out;
}

/// The update of "organiser enters answers for others" on a fresh poll (js showVoteForOthers).
Map<String, dynamic> proxyVoteFields(PollDoc fresh, Map<String, int> changed, String byUid, int groupMin, int nowMs) {
  final before = normalizePoll(fresh).responses;
  final merged = Map<String, int>.from(before);
  final upd = <String, dynamic>{};
  changed.forEach((u, a) {
    final was = before[u] ?? -1;
    if (a == was) return;
    if (a < 0) {
      upd['responses.$u'] = FieldOp.delete;
      merged.remove(u);
    } else {
      upd['responses.$u'] = a;
      merged[u] = a;
    }
    upd['voteLog.$u'] = {'a': a, 'at': nowMs, 'by': byUid};
  });
  upd.addAll(markReached(fresh, merged, groupMin, nowMs));
  return upd;
}

/// js legacyPollMigration: the first change by a poll manager moves an old poll to the current shape.
({Map<String, dynamic> fields, Map<String, int> responses}) legacyPollMigration(PollDoc p) {
  final raw = p.raw;
  final idx = raw['confirmedOption'] is num ? (raw['confirmedOption'] as num).toInt() : 0;
  final opts = raw['options'] is List ? raw['options'] as List : const [];
  final opt = idx < opts.length && opts[idx] is Map ? Map<String, dynamic>.from(opts[idx] as Map) : <String, dynamic>{};
  final votes = raw['votes'] is Map ? raw['votes'] as Map : const {};
  final responses = <String, int>{};
  final list = votes['$idx'];
  if (list is List) {
    for (final u in list) {
      responses['$u'] = 0;
    }
  }
  final fields = <String, dynamic>{'answers': [t('answerJoin'), t('answerSkip')], 'votes': FieldOp.delete};
  for (final k in ['date', 'time', 'duration', 'courtId', 'courtName']) {
    if (opt[k] != null && raw[k] == null) fields[k] = opt[k];
  }
  fields['responses'] = responses;
  return (fields: fields, responses: responses);
}

/// js pollSwapFields (v242): the update that moves [from]'s answer to [to], or null when [from] has no answer.
Map<String, dynamic>? pollSwapFields(PollDoc poll, String from, String to, String by) {
  final resp = _intMap(poll.raw['responses']);
  if (from.isEmpty || to.isEmpty || from == to || !resp.containsKey(from)) return null;
  final a = resp[from]!;
  final rf = poll.responseFor;
  final log = poll.voteLog;
  final fl = log[from];
  final orig = (rf[from] is String && (rf[from] as String).isNotEmpty) ? rf[from] as String : from;
  final upd = <String, dynamic>{};
  upd['responses.$to'] = a;
  upd['responses.$from'] = FieldOp.delete;
  if (fl is Map && fl.isNotEmpty) {
    final at = fl['at'] is num ? (fl['at'] as num).toInt() : 0;
    upd['voteLog.$to'] = {'a': a, 'at': at, 'by': by, 'for': orig};
    upd['voteLog.$from'] = FieldOp.delete;
  }
  upd['responseFor.$to'] = orig == to ? FieldOp.delete : orig;
  if (rf[from] != null && from != to) upd['responseFor.$from'] = FieldOp.delete;
  return upd;
}

/// js pollSessionChanges: plan fields of an edited confirmed poll that its session must follow.
Map<String, dynamic> pollSessionChanges(SessionDoc ses, Map<String, dynamic> upd, CourtDoc? court, double Function(CourtDoc) price) {
  final out = <String, dynamic>{};
  for (final k in ['date', 'time', 'duration', 'courtId', 'courtName']) {
    if (ses.raw.containsKey(k) && ses.raw[k] != upd[k]) out[k] = upd[k];
  }
  if (ses.raw.containsKey('courtLocation') && court != null) out['courtLocation'] = court.location.isEmpty ? null : court.location;
  if (!ses.calculated && ses.raw.containsKey('pricePerHour') && court != null && upd['courtId'] != ses.courtId) {
    out['pricePerHour'] = price(court);
  }
  return out;
}

/// New series id of a weekly repeat (js "s" + Date.now().toString(36))
String newSeriesId(int nowMs) => 's${nowMs.toRadixString(36)}';

/// Number of weeks of a repeat choice: 1 for none, else 2..12
int repeatWeeks(String repeat, int repeatN) => repeat == 'weekly' ? (repeatN < 2 ? 2 : (repeatN > 12 ? 12 : repeatN)) : 1;

/// The poll document a create writes (js submitPoll), one per week. createdAt is added by the writer.
List<Map<String, dynamic>> buildPollDocs({
  required String uid,
  required String date,
  required String time,
  required double duration,
  required CourtDoc? court,
  required String courtId,
  required List<String> answers,
  required String note,
  required String mode,
  required String gameType,
  required int minPlayers,
  required String repeat,
  required int repeatN,
  required int nowMs,
}) {
  final weeks = repeatWeeks(repeat, repeatN);
  final series = weeks > 1 ? newSeriesId(nowMs) : null;
  return [
    for (var k = 0; k < weeks; k++)
      {
        'createdBy': uid,
        'status': 'draft',
        'note': note.trim().isEmpty ? null : note.trim(),
        'date': addDays(date, 7 * k),
        'time': time,
        'duration': duration > 0 ? duration : 2,
        'courtId': courtId,
        'courtName': court?.name ?? '',
        'answers': List<String>.from(answers),
        'responses': <String, dynamic>{},
        'mode': mode,
        'gameType': gameType,
        'minPlayers': minPlayers,
        'closesAt': defaultCloseAt(addDays(date, 7 * k), time, k > 0 ? 0 : nowMs),
        'sessionId': null,
        'seriesId': ?series,
      },
  ];
}

/// js _autoConfirmPolls: polls an organiser's device should confirm now. At the cut-off, an open poll with enough Join
/// answers becomes a session by itself. [canManage] says if this user runs the poll; [tried] holds ids tried already.
List<PollDoc> pollsDueForAutoConfirm(
  Iterable<PollDoc> polls, {
  required int nowMs,
  required String today,
  required int groupMin,
  required bool Function(PollDoc) canManage,
  Set<String> tried = const {},
}) {
  final out = <PollDoc>[];
  for (final p in polls) {
    if (!isPollOpenStatus(p) || tried.contains(p.id) || p.raw['answers'] is! List) continue;
    if (nowMs < pollClosesAt(p) || !canManage(p)) continue;
    final np = normalizePoll(p);
    if (np.date.isNotEmpty && np.date.compareTo(today) < 0) continue;
    if (np.uidsFor(0).length < pollMinPlayers(p, groupMin)) continue;
    out.add(p);
  }
  return out;
}
