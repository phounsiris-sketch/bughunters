import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/bill/logic/dash_logic.dart';

import 'helpers.dart';

void main() {
  setUpAll(installTestI18n);
  final now = DateTime(2026, 10, 15);

  group('periods', () {
    test('monthly / quarterly / yearly / all', () {
      expect(inPeriod(DateTime(2026, 10, 1), DashPeriod.monthly, now), isTrue);
      expect(inPeriod(DateTime(2026, 9, 30), DashPeriod.monthly, now), isFalse);
      expect(inPeriod(DateTime(2026, 8, 1), DashPeriod.quarterly, now), isFalse);
      expect(inPeriod(DateTime(2026, 11, 1), DashPeriod.quarterly, now), isTrue);
      expect(inPeriod(DateTime(2025, 10, 1), DashPeriod.yearly, now), isFalse);
      expect(inPeriod(DateTime(2026, 1, 1), DashPeriod.yearly, now), isTrue);
      expect(inPeriod(null, DashPeriod.monthly, now), isFalse);
      expect(inPeriod(null, DashPeriod.all, now), isTrue);
      expect(inPeriod(DateTime(2001), DashPeriod.all, now), isTrue);
    });
    test('label', () {
      expect(periodLabel(DashPeriod.monthly, now), 'Oct 2026');
      expect(periodLabel(DashPeriod.quarterly, now), 'Q4 2026');
      expect(periodLabel(DashPeriod.yearly, now), '2026');
    });
  });

  group('leaderboards', () {
    final s1 = ses({'courtCost': 200000, 'courtPayer': 'a', 'pollId': 'p1', 'dinner': {'totalBill': 100000, 'paidBy': 'b', 'diners': ['a', 'b']}}, id: 's1');
    final s2 = ses({'courtCost': 100000, 'courtPayer': 'a', 'players': ['a', 'b']}, id: 's2');
    final p1 = poll({'responses': {'a': 0, 'b': 0, 'c': 1, 'z': 0}}, id: 'p1');
    test('played, dined, paid, answered, no-vote and no-show', () {
      final l = computeLeaders([s1, s2], [p1], [p1]);
      expect(l.played, {'a': 2, 'b': 2, 'c': 1, 'd': 1});
      expect(l.dined, {'a': 1, 'b': 1});
      expect(l.paid['a'], 300000);
      expect(l.paid['b'], 100000);
      expect(l.answered.length, 4);
      expect(l.noVote.keys.toSet(), {'c', 'd'}, reason: 'played without a Join vote');
      expect(l.noShow.keys.toSet(), {'z'}, reason: 'voted Join but did not play');
      expect(l.active['a'], 1 + 2 + 1);
    });
    test('equal values share a rank (1, 1, 3)', () {
      final rows = rankRows({'a': 5, 'b': 5, 'c': 2, 'd': 0});
      expect(rows.map((r) => r.rank), [1, 1, 3]);
      expect(rows.map((r) => r.uid).toSet(), {'a', 'b', 'c'});
    });
    test('tie break decides the order of equals', () {
      final rows = rankRows({'a': 5, 'b': 5}, tieBreak: (x, y) => y.compareTo(x));
      expect(rows.first.uid, 'b');
    });
  });

  group('spending', () {
    final s1 = ses({'courtCost': 200000, 'courtPayer': 'a', 'shuttleTotal': 100000, 'shuttlePayer': 'b', 'date': '2026-10-01'}, id: 's1');
    final s2 = ses({'courtCost': 100000, 'courtPayer': 'a', 'date': '2026-09-10'}, id: 's2');
    test('sums by type and my share', () {
      final sum = sumSessions([s1], 'a');
      expect(sum.court, 200000);
      expect(sum.shuttle, 100000);
      expect(sum.grand, 300000);
      expect(sum.mine, 75000);
      expect(sum.sessions, 1);
      expect(sum.of('court'), 200000);
    });
    test('per player, biggest first', () {
      final ps = playerSpend([s1, s2]);
      expect(ps.uids.length, 4);
      expect(ps.data['a']!.total, 75000 + 25000);
    });
    test('month columns stop at the current month when empty', () {
      final cols = periodColumns([s1, s2], DashPeriod.monthly, now, 'a');
      expect(cols.length, 10, reason: 'Jan..Oct');
      expect(cols.last.label, 'Oct');
      expect(cols.last.sum.grand, 300000);
      expect(cols[8].sum.grand, 100000);
    });
    test('all-time columns are years, oldest left', () {
      final old = ses({'courtCost': 100000, 'courtPayer': 'a', 'date': '2024-02-01'}, id: 's3');
      final cols = periodColumns([s1, old], DashPeriod.all, now, null);
      expect(cols.map((c) => c.label), ['2024', '2026']);
    });
  });

  group('activity', () {
    final s1 = ses({'players': ['a', 'b'], 'dinner': {'diners': ['a'], 'totalBill': 1, 'paidBy': 'a'}}, id: 's1');
    final p1 = poll({'createdBy': 'a', 'responses': {'a': 0, 'b': 1}}, id: 'p1');
    test('rows sorted by score, show-up percent', () {
      final r = computeActivity([s1], [p1], ['z']);
      expect(r.polls, 1);
      expect(r.sessions, 1);
      expect(r.dinners, 1);
      expect(r.rows.first.uid, 'a');
      expect(r.rows.first.score, 4);
      expect(r.rows.first.showUpPct, 100);
      expect(r.rows.firstWhere((x) => x.uid == 'b').showUpPct, isNull);
      expect(r.rows.any((x) => x.uid == 'z'), isTrue, reason: 'roster members are listed too');
    });
    test('one player', () {
      final s = ses({'courtCost': 200000, 'courtPayer': 'a', 'dinner': {'totalBill': 100000, 'paidBy': 'a', 'diners': ['b', 'a']}}, id: 's');
      final a = computePlayerActivity('b', [s], [p1, poll({'responses': <String, dynamic>{}}, id: 'p2')]);
      expect(a.joined, 0);
      expect(a.skipped, 1);
      expect(a.noAnswer, 1);
      expect(a.dinners, 1);
      expect(a.spent, 50000 + 50000);
      expect(a.paidOut, 0);
      expect(a.mine.length, 1);
    });
  });
}
