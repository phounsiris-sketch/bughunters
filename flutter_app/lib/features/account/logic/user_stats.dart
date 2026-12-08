/// js/people.js loadUserProfile numbers: sessions played, dinners, join votes, show-up, paid and own share.
library;

import '../../../core/core.dart';

class UserStats {
  const UserStats({this.played = 0, this.dinners = 0, this.joinVotes = 0, this.created = 0, this.paid = 0, this.share = 0});
  final int played, dinners, joinVotes, created;
  final double paid, share;

  /// "75%" or "—" (js showUp)
  String get showUpText => joinVotes == 0 ? '—' : '${(((played < joinVotes ? played : joinVotes) / joinVotes) * 100).round()}%';
}

UserStats userStats(String uid, List<SessionDoc> sessions, List<PollDoc> polls, {int roundToUnit = 1000}) {
  var played = 0, dinners = 0, joinVotes = 0, created = 0;
  var paid = 0.0, share = 0.0;
  for (final s in sessions) {
    if (s.players.contains(uid)) played++;
    final d = s.dinner;
    if (d != null && d['diners'] is List && (d['diners'] as List).contains(uid)) dinners++;
    if (s.calculated) {
      final l = computeLedgerFor(s, roundTo: roundToUnit);
      paid += l.paid[uid] ?? 0;
      share += l.shares[uid]?.total ?? 0;
    }
  }
  for (final p in polls) {
    if (p.raw['createdBy'] == uid) created++;
    if (p.responses[uid] == 0) joinVotes++;
  }
  return UserStats(played: played, dinners: dinners, joinVotes: joinVotes, created: created, paid: paid, share: share);
}

/// js fmtShort number part (TEMP until P0 money formatting): 1.5M, 120K, 950
String fmtShortNum(num n) {
  final v = n.round();
  final a = v.abs();
  String trim(double x, int d) {
    var s = x.toStringAsFixed(d);
    if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
    return s;
  }

  if (a >= 1e9 - 5e6) return '${trim(v / 1e9, 2)}B';
  if (a >= 1e6 - 5e2 && (a / 1e3).round() >= 1000) return '${trim(v / 1e6, 2)}M';
  if (a >= 1e6) return '${trim(v / 1e6, 2)}M';
  if (a >= 1e3) return '${trim(v / 1e3, 1).replaceFirst(RegExp(r'\.0$'), '')}K';
  return '$v';
}

/// js _timeAgo with the web keys; [t] translates
String timeAgo(int? ms, DateTime now, String Function(String) t) {
  if (ms == null || ms == 0) return '';
  final s = ((now.millisecondsSinceEpoch - ms) / 1000).round().clamp(1, 1 << 40);
  if (s < 60) return t('justNow');
  if (s < 3600) return '${(s / 60).round()} ${t('minAgo')}';
  if (s < 86400) return '${(s / 3600).round()} ${t('hAgo')}';
  return '${(s / 86400).round()} ${t('dAgo')}';
}
