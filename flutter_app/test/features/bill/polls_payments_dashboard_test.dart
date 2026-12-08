import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/bill/screens/dashboard_screen.dart';
import 'package:godsmash/features/bill/screens/payments_screen.dart';
import 'package:godsmash/features/bill/screens/poll_create_screen.dart';
import 'package:godsmash/features/bill/screens/polls_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';
import 'helpers.dart';

int future(int hours) => DateTime.now().millisecondsSinceEpoch + hours * 3600000;
String day(int add) {
  final d = DateTime.now().add(Duration(days: add));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

void main() {
  group('polls list', () {
    testWidgets('an open poll shows the votes, the deadline and my answer buttons; a tap writes my vote', (tester) async {
      await setSize(tester);
      final p = poll({'date': day(3), 'closesAt': future(30), 'minPlayers': 4, 'responses': {'b': 0}, 'createdBy': 'b'}, id: 'p1');
      final h = BillHarness(polls: [p], role: 'member');
      await h.pump(tester, const PollsScreen());
      expect(find.byKey(const ValueKey('poll_p1')), findsOneWidget);
      expect(find.byKey(const ValueKey('deadline_p1')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('answer_p1_0')));
      await tester.pumpAndSettle();
      final f = (h.backend.all.single as UpdateOp).fields;
      expect(f['responses.a'], 0);
      expect((f['voteLog.a'] as Map)['by'], 'a');
    });

    testWidgets('after the deadline there are no answer buttons for a member', (tester) async {
      await setSize(tester);
      final p = poll({'date': day(3), 'closesAt': 1000, 'createdBy': 'b'}, id: 'p1');
      final h = BillHarness(polls: [p], role: 'member');
      await h.pump(tester, const PollsScreen());
      expect(find.byKey(const ValueKey('answer_p1_0')), findsNothing);
    });

    testWidgets('the organiser confirms: asks first, then one batch makes the session', (tester) async {
      await setSize(tester);
      final p = poll({'date': day(3), 'closesAt': future(30), 'minPlayers': 2, 'responses': {'a': 0, 'b': 0, 'c': 1}, 'createdBy': 'a'}, id: 'p1');
      final h = BillHarness(polls: [p]);
      h.reads.polls['p1'] = p;
      await h.pump(tester, const PollsScreen());
      await tester.tap(find.byKey(const ValueKey('confirmPlan_p1')));
      await tester.pumpAndSettle();
      expect(h.backend.commits, isEmpty, reason: 'asks first');
      await tester.tap(find.byKey(const ValueKey('confirmYes')));
      await tester.pumpAndSettle();
      expect(h.backend.commits.length, 1);
      final ops = h.backend.commits.single;
      expect((ops[0] as SetOp).data['players'], ['a', 'b']);
      expect((ops[1] as UpdateOp).fields['status'], 'confirmed');
    });

    testWidgets('too few players: no confirm button, the need is said', (tester) async {
      await setSize(tester);
      final p = poll({'date': day(3), 'closesAt': future(30), 'minPlayers': 4, 'responses': {'a': 0}, 'createdBy': 'a'}, id: 'p1');
      final h = BillHarness(polls: [p]);
      await h.pump(tester, const PollsScreen());
      expect(find.byKey(const ValueKey('confirmPlan_p1')), findsNothing);
    });

    testWidgets('a member cannot manage someone else\'s poll', (tester) async {
      await setSize(tester);
      final p = poll({'date': day(3), 'closesAt': future(30), 'createdBy': 'b'}, id: 'p1');
      final h = BillHarness(me: 'c', role: 'member', polls: [p]);
      await h.pump(tester, const PollsScreen());
      expect(find.byKey(const ValueKey('editPoll_p1')), findsNothing);
      expect(find.byKey(const ValueKey('deletePoll_p1')), findsNothing);
    });

    testWidgets('delete asks first and moves only the poll to the trash', (tester) async {
      await setSize(tester);
      final p = poll({'date': day(3), 'closesAt': future(30), 'createdBy': 'a'}, id: 'p1');
      final h = BillHarness(polls: [p]);
      h.reads.docs['polls/p1'] = p.toMap();
      await h.pump(tester, const PollsScreen());
      await tester.tap(find.byKey(const ValueKey('deletePoll_p1')));
      await tester.pumpAndSettle();
      expect(h.backend.commits, isEmpty);
      await tester.tap(find.byKey(const ValueKey('confirmYes')));
      await tester.pumpAndSettle();
      expect(h.backend.commits.single.map((o) => o.path), [startsWith('trash/'), 'polls/p1']);
    });

    testWidgets('cancel asks first, then writes status cancelled', (tester) async {
      await setSize(tester);
      final p = poll({'date': day(3), 'closesAt': future(30), 'createdBy': 'a'}, id: 'p1');
      final h = BillHarness(polls: [p]);
      await h.pump(tester, const PollsScreen());
      await tester.tap(find.byKey(const ValueKey('manage_p1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('cancelPoll_p1')));
      await tester.pumpAndSettle();
      expect(h.backend.commits, isEmpty);
      await tester.tap(find.byKey(const ValueKey('confirmYes')));
      await tester.pumpAndSettle();
      expect((h.backend.all.single as UpdateOp).fields['status'], 'cancelled');
    });

    testWidgets('a confirmed poll opens its session', (tester) async {
      await setSize(tester);
      final p = poll({'date': day(3), 'status': 'confirmed', 'sessionId': 's9', 'createdBy': 'b'}, id: 'p1');
      final h = BillHarness(polls: [p]);
      await h.pump(tester, const PollsScreen());
      expect(find.byKey(const ValueKey('openSession_p1')), findsOneWidget);
    });

    testWidgets('history keeps polls whose day has passed', (tester) async {
      await setSize(tester);
      final p = poll({'date': '2020-01-01', 'createdBy': 'b'}, id: 'p1');
      final h = BillHarness(polls: [p]);
      await h.pump(tester, const PollsScreen());
      expect(find.byKey(const ValueKey('poll_p1')), findsNothing);
      await tester.tap(find.textContaining('History'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('poll_p1')), findsOneWidget);
    });
  });

  group('poll create', () {
    testWidgets('writes one draft poll with the answers, the deadline and the group', (tester) async {
      await setSize(tester);
      final h = BillHarness();
      await h.pump(tester, const PollCreateScreen());
      await tester.tap(find.byKey(const ValueKey('wizNext')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('createPoll')));
      await tester.pumpAndSettle();
      final op = h.backend.all.single as SetOp;
      expect(op.path, startsWith('polls/'));
      expect(op.data['groupId'], 'g');
      expect(op.data['status'], 'draft');
      expect(op.data['answers'], ['Join', 'Skip']);
      expect(op.data['responses'], isEmpty);
      expect(op.data['minPlayers'], 4);
      expect(op.data['closesAt'], isA<int>());
      expect(op.data['createdAt'], FieldOp.serverTimestamp);
      expect(op.data['sessionId'], isNull);
    });

    testWidgets('an empty answer is refused', (tester) async {
      await setSize(tester);
      final h = BillHarness();
      await h.pump(tester, const PollCreateScreen());
      await tester.tap(find.byKey(const ValueKey('wizNext')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('addAnswer')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('createPoll')));
      await tester.tap(find.byKey(const ValueKey('createPoll')));
      await tester.pumpAndSettle();
      expect(h.backend.commits, isEmpty);
    });
  });

  group('payments', () {
    testWidgets('totals, a card per person, and one confirm sheet per payment', (tester) async {
      await setSize(tester);
      final s1 = ses({'courtCost': 200000, 'courtPayer': 'b', 'date': '2026-10-01', 'courtName': 'Court One'}, id: 's1');
      final s2 = ses({'courtCost': 400000, 'courtPayer': 'a', 'date': '2026-10-02', 'courtName': 'Court One'}, id: 's2');
      final h = BillHarness(sessions: [s1, s2]);
      h.reads.sessions['s1'] = s1;
      await h.pump(tester, const PaymentsScreen());
      expect(find.byKey(const ValueKey('personTotal_owe_b')), findsOneWidget);
      expect(find.text('50,000 ₭'), findsWidgets);
      expect(find.byKey(const ValueKey('owedTotal')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pay_s1_a__b')));
      await tester.pumpAndSettle();
      expect(h.backend.commits, isEmpty, reason: 'asks first');
      await tester.tap(find.byKey(const ValueKey('confirmYes')));
      await tester.pumpAndSettle();
      final f = (h.backend.all.single as UpdateOp).fields;
      expect(f['settled.a__b'], true);
    });

    testWidgets('nothing to pay says so', (tester) async {
      await setSize(tester);
      final h = BillHarness();
      await h.pump(tester, const PaymentsScreen());
      expect(find.text('All paid up'), findsOneWidget);
    });
  });

  group('dashboard', () {
    testWidgets('leaders: a podium card per board, the pay box above', (tester) async {
      await setSize(tester);
      final now = DateTime.now();
      final date = '${now.year}-${now.month.toString().padLeft(2, '0')}-01';
      final s1 = ses({'courtCost': 200000, 'courtPayer': 'b', 'date': date}, id: 's1');
      final h = BillHarness(sessions: [s1]);
      await h.pump(tester, const DashboardScreen());
      expect(find.byKey(const ValueKey('payBox')), findsOneWidget);
      expect(find.byKey(const ValueKey('lbPlayedMost')), findsOneWidget);
      expect(find.byKey(const ValueKey('pod_lbPlayedMost_a')), findsOneWidget);
    });

    testWidgets('spending: the total and the month chart; a tapped column shows its detail', (tester) async {
      await setSize(tester);
      final now = DateTime.now();
      final date = '${now.year}-${now.month.toString().padLeft(2, '0')}-01';
      final s1 = ses({'courtCost': 200000, 'courtPayer': 'b', 'date': date}, id: 's1');
      final h = BillHarness(sessions: [s1]);
      await h.pump(tester, const DashboardScreen(initialTab: 'spending'));
      expect(find.text('200K ₭'), findsWidgets);
      expect(find.byKey(const ValueKey('monthChart')), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('vbar_${now.month - 1}')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('vbarDetail')), findsOneWidget);
    });

    testWidgets('activity: rows per player, a tap opens one player', (tester) async {
      await setSize(tester);
      final now = DateTime.now();
      final date = '${now.year}-${now.month.toString().padLeft(2, '0')}-01';
      final s1 = ses({'courtCost': 200000, 'courtPayer': 'b', 'date': date}, id: 's1');
      final h = BillHarness(sessions: [s1]);
      await h.pump(tester, const DashboardScreen(initialTab: 'activity'));
      expect(find.byKey(const ValueKey('act_a')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('act_a')));
      await tester.pumpAndSettle();
      expect(find.text('SPENDING BY TYPE'), findsOneWidget);
    });

    testWidgets('empty period says no data', (tester) async {
      await setSize(tester);
      final h = BillHarness();
      await h.pump(tester, const DashboardScreen(initialTab: 'spending'));
      expect(find.text('No data available'), findsWidgets);
    });
  });
}
