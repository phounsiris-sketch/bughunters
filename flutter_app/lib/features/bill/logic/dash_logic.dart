/// Port of the pure parts of js/dashboard.js: period filter, leaderboards, activity, spending sums, month chart buckets.
library;

import 'package:godsmash/core/core.dart';

import 'format.dart';
import 'poll_logic.dart';

enum DashPeriod { monthly, quarterly, yearly, all }

/// js _inPeriod. A date that cannot be read only counts in "all".
bool inPeriod(DateTime? d, DashPeriod period, DateTime now) {
  if (d == null) return period == DashPeriod.all;
  if (period == DashPeriod.all) return true;
  if (d.year != now.year) return false;
  if (period == DashPeriod.yearly) return true;
  if (period == DashPeriod.quarterly) return (d.month - 1) ~/ 3 == (now.month - 1) ~/ 3;
  return d.month == now.month;
}

DateTime? sessionDate(SessionDoc s) => s.date.isEmpty ? null : DateTime.tryParse('${s.date}T00:00:00');

/// Polls carry only the server `createdAt`
DateTime? pollDate(PollDoc p) => flexTime(p.raw['createdAt']);

String periodLabel(DashPeriod p, DateTime now) => switch (p) {
      DashPeriod.monthly => '${monthShort(now.month - 1)} ${now.year}',
      DashPeriod.quarterly => 'Q${(now.month - 1) ~/ 3 + 1} ${now.year}',
      DashPeriod.yearly => '${now.year}',
      DashPeriod.all => t('allTime'),
    };

// ------------------------------------------------------------------ leaderboards

class Leaders {
  final Map<String, double> played = {};
  final Map<String, double> paid = {};
  final Map<String, double> answered = {};
  final Map<String, double> dined = {};
  final Map<String, double> noVote = {};
  final Map<String, double> noShow = {};
  final Map<String, double> active = {};
}

void _inc(Map<String, double> m, String? uid, [double n = 1]) {
  if (uid == null || uid.isEmpty) return;
  m[uid] = (m[uid] ?? 0) + n;
}

/// js _renderLeaderboard maths. [sessions] and [polls] are already filtered by period (polls: not cancelled).
Leaders computeLeaders(List<SessionDoc> sessions, List<PollDoc> polls, List<PollDoc> allPolls, {int roundTo = 1000}) {
  final r = Leaders();
  final pollById = {for (final p in allPolls) p.id: p};
  for (final s in sessions) {
    final players = s.players;
    for (final u in players) {
      _inc(r.played, u);
    }
    final din = s.dinner;
    if (din != null) {
      for (final u in asStrList(din['diners'])) {
        _inc(r.dined, u);
      }
    }
    if (s.calculated) {
      final l = computeLedger(s.raw, roundTo: roundTo);
      l.paid.forEach((u, v) {
        if (v > 0) _inc(r.paid, u, v);
      });
    }
    final poll = s.pollId == null ? null : pollById[s.pollId];
    if (poll != null) {
      final resp = normalizePoll(poll).responses;
      for (final u in players) {
        if (resp[u] != 0) _inc(r.noVote, u);
      }
      resp.forEach((u, a) {
        if (a == 0 && !players.contains(u)) _inc(r.noShow, u);
      });
    }
  }
  for (final p in polls) {
    for (final u in normalizePoll(p).responses.keys) {
      _inc(r.answered, u);
    }
  }
  for (final m in [r.answered, r.played, r.dined]) {
    m.forEach((u, v) => _inc(r.active, u, v));
  }
  return r;
}

/// One ranked row of a leaderboard card
class RankRow {
  const RankRow(this.uid, this.value, this.rank);
  final String uid;
  final double value;
  final int rank;
}

/// js _topCard ordering: value descending (then [tieBreak]); equal values share a rank (1, 1, 3 ...)
List<RankRow> rankRows(Map<String, double> map, {int Function(String, String)? tieBreak}) {
  final uids = [for (final e in map.entries) if (e.value > 0) e.key];
  final sorted = stableSorted<String>(uids, (a, b) {
    final c = signOf(map[b]! - map[a]!);
    return c != 0 ? c : (tieBreak?.call(a, b) ?? 0);
  });
  final rank = <String, int>{};
  final out = <RankRow>[];
  for (var i = 0; i < sorted.length; i++) {
    final u = sorted[i];
    rank[u] = i > 0 && map[u] == map[sorted[i - 1]] ? rank[sorted[i - 1]]! : i + 1;
    out.add(RankRow(u, map[u]!, rank[u]!));
  }
  return out;
}

// ------------------------------------------------------------------ spending

class SpendSum {
  int sessions = 0;
  double court = 0, shuttle = 0, other = 0, dinner = 0, grand = 0, mine = 0;
  double of(String key) => switch (key) { 'court' => court, 'shuttle' => shuttle, 'other' => other, _ => dinner };
}

/// js _sumSessions
SpendSum sumSessions(List<SessionDoc> sessions, String? me, {int roundTo = 1000}) {
  final sum = SpendSum()..sessions = sessions.length;
  for (final s in sessions) {
    final l = computeLedger(s.raw, roundTo: roundTo);
    sum.court += l.totals.court;
    sum.shuttle += l.totals.shuttle;
    sum.other += l.totals.other;
    sum.dinner += l.totals.dinner;
    sum.grand += l.totals.grand;
    if (me != null && l.shares[me] != null) sum.mine += l.shares[me]!.total;
  }
  return sum;
}

/// js _playerSpend: each player's share by cost type, biggest first
({List<String> uids, Map<String, LedgerShare> data}) playerSpend(List<SessionDoc> sessions, {int roundTo = 1000}) {
  final data = <String, LedgerShare>{};
  for (final s in sessions) {
    final l = computeLedger(s.raw, roundTo: roundTo);
    l.shares.forEach((u, sh) {
      final row = data.putIfAbsent(u, LedgerShare.new);
      row.court += sh.court;
      row.shuttle += sh.shuttle;
      row.other += sh.other;
      row.dinner += sh.dinner;
      row.total += sh.total;
    });
  }
  final list = stableSorted<String>([for (final e in data.entries) if (e.value.total > 0) e.key], (a, b) => signOf(data[b]!.total - data[a]!.total));
  return (uids: list, data: data);
}

/// One column of the month (or year) chart
class VbarCol {
  VbarCol(this.label, this.full, this.sum);
  final String label;
  final String full;
  final SpendSum sum;
}

/// js _renderPeriodTable buckets: 12 months of this year (months after the current one are left out when empty),
/// or one column per year for "all", oldest on the left.
List<VbarCol> periodColumns(List<SessionDoc> calculated, DashPeriod period, DateTime now, String? me, {int roundTo = 1000}) {
  final byYear = period == DashPeriod.all;
  final buckets = <String, ({String label, List<SessionDoc> list})>{};
  final order = <String>[];
  if (!byYear) {
    for (var m = 0; m < 12; m++) {
      final k = '${now.year}-$m';
      buckets[k] = (label: '${monthShort(m)} ${now.year}', list: <SessionDoc>[]);
      order.add(k);
    }
  }
  for (final s in calculated) {
    final d = sessionDate(s);
    if (d == null) continue;
    final key = byYear ? '${d.year}' : '${d.year}-${d.month - 1}';
    if (!buckets.containsKey(key)) {
      if (!byYear) continue;
      buckets[key] = (label: key, list: <SessionDoc>[]);
      order.add(key);
    }
    buckets[key]!.list.add(s);
  }
  if (byYear) order.sort((a, b) => b.compareTo(a));
  final cols = <VbarCol>[];
  for (final k in order) {
    final b = buckets[k]!;
    if (b.list.isEmpty && !byYear && int.parse(k.split('-')[1]) > now.month - 1) continue;
    final sum = sumSessions(b.list, me, roundTo: roundTo);
    cols.add(VbarCol(byYear ? b.label : monthShort(int.parse(k.split('-')[1])), b.label, sum));
  }
  return byYear ? cols.reversed.toList() : cols;
}

// ------------------------------------------------------------------ activity

class ActivityRow {
  ActivityRow(this.uid);
  final String uid;
  int played = 0, voted = 0, dined = 0, created = 0;
  int get score => played + voted + dined + created;

  /// Show-up: games played compared with Join votes (null = no Join votes)
  int? get showUpPct => voted == 0 ? null : ((played < voted ? played : voted) / voted * 100).round();
}

class ActivityTotals {
  int polls = 0, sessions = 0, dinners = 0;
  List<ActivityRow> rows = [];
}

/// js _renderActivityTab (everyone view)
ActivityTotals computeActivity(List<SessionDoc> sessions, List<PollDoc> polls, Iterable<String> rosterUids) {
  final rows = <String, ActivityRow>{};
  ActivityRow row(String u) => rows.putIfAbsent(u, () => ActivityRow(u));
  var dinners = 0;
  for (final s in sessions) {
    for (final u in s.players) {
      row(u).played++;
    }
    final diners = asStrList(s.dinner?['diners']);
    if (diners.isNotEmpty) {
      dinners++;
      for (final u in diners) {
        row(u).dined++;
      }
    }
  }
  for (final p in polls) {
    if (p.createdBy.isNotEmpty) row(p.createdBy).created++;
    normalizePoll(p).responses.forEach((u, a) {
      if (a == 0) row(u).voted++;
    });
  }
  for (final u in rosterUids) {
    row(u);
  }
  final list = stableSorted<ActivityRow>(rows.values, (a, b) {
    final c = b.score - a.score;
    return c != 0 ? c : b.played - a.played;
  });
  return ActivityTotals()
    ..polls = polls.length
    ..sessions = sessions.length
    ..dinners = dinners
    ..rows = list;
}

/// One player's activity (js _renderPlayerActivity maths)
class PlayerActivity {
  int joined = 0, skipped = 0, noAnswer = 0, dinners = 0;
  double spent = 0, paidOut = 0;
  final byType = {'court': 0.0, 'shuttle': 0.0, 'other': 0.0, 'dinner': 0.0};
  List<SessionDoc> mine = [];
}

PlayerActivity computePlayerActivity(String uid, List<SessionDoc> sessions, List<PollDoc> polls, {int roundTo = 1000}) {
  final r = PlayerActivity();
  r.mine = [for (final s in sessions) if (s.players.contains(uid)) s];
  for (final p in polls) {
    final resp = normalizePoll(p).responses;
    if (!resp.containsKey(uid)) {
      r.noAnswer++;
    } else if (resp[uid] == 0) {
      r.joined++;
    } else {
      r.skipped++;
    }
  }
  for (final s in sessions) {
    if (asStrList(s.dinner?['diners']).contains(uid)) r.dinners++;
    if (!s.calculated) continue;
    final l = computeLedger(s.raw, roundTo: roundTo);
    final sh = l.shares[uid];
    if (sh != null) {
      r.spent += sh.total;
      r.byType['court'] = r.byType['court']! + sh.court;
      r.byType['shuttle'] = r.byType['shuttle']! + sh.shuttle;
      r.byType['other'] = r.byType['other']! + sh.other;
      r.byType['dinner'] = r.byType['dinner']! + sh.dinner;
    }
    if (l.paid[uid] != null) r.paidOut += l.paid[uid]!;
  }
  return r;
}
