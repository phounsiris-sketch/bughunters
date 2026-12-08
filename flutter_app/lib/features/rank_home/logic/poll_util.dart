// TEMP until P2 (bill/polls) lands: the few poll helpers the bell and Home need (js/polls.js).
library;

import '../../../core/core.dart';

const int bkkMs = 7 * 3600 * 1000;

/// js normalizePoll (also reads polls made by the old multi-option version)
class NormPoll {
  NormPoll({required this.date, required this.time, required this.courtName, required this.answers, required this.responses});
  final String date;
  final String time;
  final String courtName;
  final List<String> answers;
  final Map<String, dynamic> responses;

  factory NormPoll.of(PollDoc p) {
    final r = p.raw;
    if (r['answers'] is List) {
      return NormPoll(date: p.date, time: p.time, courtName: p.courtName, answers: p.answers, responses: p.responses);
    }
    final opts = asMapList(r['options']);
    final idx = r['confirmedOption'] is num ? (r['confirmedOption'] as num).toInt() : 0;
    final opt = idx < opts.length ? opts[idx] : <String, dynamic>{};
    final votes = asMap(r['votes']);
    final resp = <String, dynamic>{for (final u in asStrList(votes['$idx'])) u: 0};
    return NormPoll(date: asStr(opt['date']), time: asStr(opt['time']), courtName: asStr(opt['courtName']), answers: const ['Join', 'Skip'], responses: resp);
  }

  /// js _pollAnswerUids
  List<String> uidsFor(int idx) => [for (final e in responses.entries) if (e.value == idx) e.key];
}

/// js defaultCloseAt
int defaultCloseAt(String date, String time, int createdMs) {
  if (date.isEmpty) return 0;
  final d = date.split('-').map((x) => int.tryParse(x) ?? 0).toList();
  final tm = (time.isEmpty ? '00:00' : time).split(':').map((x) => int.tryParse(x) ?? 0).toList();
  final midnight = DateTime.utc(d[0], d[1], d[2]).millisecondsSinceEpoch - bkkMs;
  final start = DateTime.utc(d[0], d[1], d[2], tm[0], tm.length > 1 ? tm[1] : 0).millisecondsSinceEpoch - bkkMs;
  if (createdMs == 0) return midnight;
  final c = createdMs + 24 * 3600 * 1000;
  return c < start ? c : start;
}

/// js pollClosesAt
int pollClosesAt(PollDoc p) {
  final c = p.closesAtMs;
  if (c != null && c != 0) return c;
  final np = NormPoll.of(p);
  return defaultCloseAt(np.date, np.time, p.createdAtMs ?? 0);
}

/// js pollVotingOpen
bool pollVotingOpen(PollDoc p, int nowMs) => (p.status == 'draft' || p.status == 'open') && nowMs < pollClosesAt(p);

/// js isPollArchived
bool isPollArchived(PollDoc p, String today) {
  if (p.status == 'cancelled') return true;
  final np = NormPoll.of(p);
  return np.date.isNotEmpty && np.date.compareTo(today) < 0;
}

/// js sessionStartMs (date + time are Bangkok time), 0 when there is none
int sessionStartMs(SessionDoc s) {
  if (s.date.isEmpty || s.time.isEmpty) return 0;
  final d = s.date.split('-').map(int.tryParse).toList();
  final tm = s.time.split(':').map(int.tryParse).toList();
  if (d.length < 3 || d[0] == null || d[0] == 0 || tm.isEmpty || tm[0] == null) return 0;
  return DateTime.utc(d[0]!, d[1] ?? 1, d[2] ?? 1, tm[0]!, tm.length > 1 ? (tm[1] ?? 0) : 0).millisecondsSinceEpoch - bkkMs;
}

/// js app.js _todayIso for a Bangkok wall clock
String todayIsoBkk(int nowMs) {
  final l = DateTime.fromMillisecondsSinceEpoch(nowMs + bkkMs, isUtc: true);
  return '${l.year.toString().padLeft(4, '0')}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')}';
}

/// js fmtTimeLeft: "45 min", "5h 30 min", "3 days" (units from i18n)
String fmtTimeLeft(int ms, String Function(String key) t) {
  final m = jsRound(ms / 60e3).toInt().clamp(1, 1 << 40);
  if (m < 60) return '$m ${t('minShort')}';
  final h = m ~/ 60;
  if (h < 48) return '$h${t('hShort')}${h < 6 && m % 60 != 0 ? ' ${m % 60} ${t('minShort')}' : ''}';
  return '${jsRound(h / 24).toInt()} ${t('daysWord')}';
}
