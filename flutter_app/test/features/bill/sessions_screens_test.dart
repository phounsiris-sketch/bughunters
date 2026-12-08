import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:godsmash/features/bill/screens/session_create_screen.dart';
import 'package:godsmash/features/bill/screens/session_detail_screen.dart';
import 'package:godsmash/features/bill/screens/sessions_screen.dart';

import 'harness.dart';
import 'helpers.dart';

String today() => '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}-${DateTime.now().day.toString().padLeft(2, '0')}';

void main() {
  group('sessions list', () {
    testWidgets('shows a card per session with its status and total', (tester) async {
      await setSize(tester);
      final s1 = ses({'courtName': 'Court One', 'courtCost': 200000, 'courtPayer': 'a', 'date': today(), 'createdBy': 'a'}, id: 's1');
      final s2 = ses({'calculated': false, 'courtName': 'Court One', 'date': today()}, id: 's2');
      final h = BillHarness(sessions: [s1, s2]);
      await h.pump(tester, const SessionsScreen());
      expect(find.byKey(const ValueKey('session_s1')), findsOneWidget);
      expect(find.byKey(const ValueKey('session_s2')), findsOneWidget);
      expect(find.text('3 UNPAID'), findsOneWidget);
      expect(find.text('ENTER COSTS'), findsOneWidget);
      expect(find.text('200K ₭'), findsOneWidget);
    });

    testWidgets('empty state', (tester) async {
      await setSize(tester);
      final h = BillHarness();
      await h.pump(tester, const SessionsScreen());
      expect(find.byType(GsEmpty), findsOneWidget);
    });

    testWidgets('a plain member sees no edit or delete actions on someone else\'s session', (tester) async {
      await setSize(tester);
      final s1 = ses({'createdBy': 'b', 'date': today()}, id: 's1');
      final h = BillHarness(me: 'c', role: 'member', sessions: [s1]);
      await h.pump(tester, const SessionsScreen());
      expect(find.byKey(const ValueKey('delete_s1')), findsNothing);
      expect(find.byKey(const ValueKey('editBill_s1')), findsNothing);
    });

    testWidgets('delete asks first, then moves everything to the trash and offers Undo', (tester) async {
      await setSize(tester);
      final s1 = ses({'createdBy': 'a', 'date': today(), 'courtName': 'Court One'}, id: 's1');
      final h = BillHarness(sessions: [s1]);
      h.reads.docs['sessions/s1'] = s1.toMap();
      await h.pump(tester, const SessionsScreen());
      await tester.tap(find.byKey(const ValueKey('delete_s1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('confirmTitle')), findsOneWidget);
      expect(h.backend.commits, isEmpty, reason: 'nothing happens before the answer');
      await tester.tap(find.byKey(const ValueKey('confirmNo')));
      await tester.pumpAndSettle();
      expect(h.backend.commits, isEmpty);
      await tester.tap(find.byKey(const ValueKey('delete_s1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirmYes')));
      await tester.pumpAndSettle();
      expect(h.backend.commits.length, 1);
      expect((h.backend.commits.single.first as SetOp).path, startsWith('trash/'));
      expect(h.backend.commits.single.last.path, 'sessions/s1');
      expect(find.text('Undo'), findsOneWidget);
    });

    testWidgets('the pay banner shows what I owe', (tester) async {
      await setSize(tester);
      final s1 = ses({'courtCost': 200000, 'courtPayer': 'b', 'date': today()}, id: 's1');
      final h = BillHarness(sessions: [s1]);
      await h.pump(tester, const SessionsScreen());
      expect(find.byKey(const ValueKey('payBanner')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('payBanner')));
      await tester.pumpAndSettle();
      expect(find.text('payments page'), findsOneWidget);
    });

    testWidgets('the status filter hides other sessions', (tester) async {
      await setSize(tester);
      final s1 = ses({'courtCost': 200000, 'courtPayer': 'a', 'date': today()}, id: 's1');
      final s2 = ses({'calculated': false, 'date': today()}, id: 's2');
      final h = BillHarness(sessions: [s1, s2]);
      await h.pump(tester, const SessionsScreen());
      await tester.tap(find.byKey(const ValueKey('statusFilter_')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enter costs').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('session_s1')), findsNothing);
      expect(find.byKey(const ValueKey('session_s2')), findsOneWidget);
    });
  });

  group('session create', () {
    testWidgets('two steps, then one session is written with the group and the picked players', (tester) async {
      await setSize(tester);
      final h = BillHarness();
      await h.pump(tester, const SessionCreateScreen());
      await tester.tap(find.byKey(const ValueKey('wizNext')));
      await tester.pumpAndSettle();
      // no players: refused
      await tester.tap(find.byKey(const ValueKey('createSession')));
      await tester.pumpAndSettle();
      expect(h.backend.commits, isEmpty);
      await tester.tap(find.text('Ann'));
      await tester.tap(find.text('Bob'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('createSession')));
      await tester.pumpAndSettle();
      expect(h.backend.commits.length, 1);
      final op = h.backend.commits.single.single as SetOp;
      expect(op.path, startsWith('sessions/'));
      expect(op.data['groupId'], 'g');
      expect(op.data['players'], ['a', 'b']);
      expect(op.data['calculated'], false);
      expect(op.data['courtId'], 'c1');
      expect(op.data['pricePerHour'], 100000);
      expect(op.data['createdBy'], 'a');
      expect(op.data['createdAt'], FieldOp.serverTimestamp);
    });

    testWidgets('weekly repeat writes one session per week', (tester) async {
      await setSize(tester);
      final h = BillHarness();
      await h.pump(tester, const SessionCreateScreen());
      await tester.tap(find.byKey(const ValueKey('wizNext')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ann'));
      await tester.tap(find.text('Repeats weekly'));
      await tester.pump();
      expect(find.byKey(const ValueKey('repeatTimes')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('createSession')));
      await tester.pumpAndSettle();
      final ops = h.backend.all.whereType<SetOp>().toList();
      expect(ops.length, 4);
      expect(ops.map((o) => o.data['seriesId']).toSet().length, 1);
    });
  });

  group('session detail', () {
    testWidgets('an uncalculated session: the organiser enters the bill, the preview shows who pays whom, publish writes it', (tester) async {
      await setSize(tester);
      final s1 = ses({'calculated': false, 'createdBy': 'a', 'courtName': 'Court One', 'courtId': 'c1', 'pricePerHour': 100000, 'date': '2026-10-01'}, id: 's1');
      final h = BillHarness(sessions: [s1]);
      h.reads.sessions['s1'] = s1;
      await h.pump(tester, const SessionDetailScreen(id: 's1', tab: 'bill'));
      expect(find.byKey(const ValueKey('enterBillBtn')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('enterBillBtn')));
      await tester.pumpAndSettle();
      // court cost 2h x 100,000, nobody picked as payer yet: refused with a toast
      expect(find.textContaining('200,000'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('calculateSplit')));
      await tester.pumpAndSettle();
      expect(h.backend.commits, isEmpty);
      // pick Ann as the court payer
      await tester.tap(find.byKey(const ValueKey('courtPayer')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ann').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('calculateSplit')));
      await tester.tap(find.byKey(const ValueKey('calculateSplit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('previewTotal')), findsOneWidget);
      expect(h.backend.commits, isEmpty, reason: 'nothing is written before Publish');
      await tester.tap(find.byKey(const ValueKey('publishBill')));
      await tester.pumpAndSettle();
      expect(h.backend.commits.length, 1);
      final f = (h.backend.commits.single.single as UpdateOp).fields;
      expect(f['calculated'], true);
      expect(f['courtCost'], 200000);
      expect(f['courtPayer'], 'a');
      expect(f['grandTotal'], 200000);
      expect(f['status'], 'active');
      expect(f['billAt'], isA<int>());
    });

    testWidgets('a settled-on-paper bill shows my part and lets me mark my payment as paid', (tester) async {
      await setSize(tester);
      final s1 = ses({'courtCost': 200000, 'courtPayer': 'b', 'courtName': 'Court One', 'date': '2026-10-01'}, id: 's1');
      final h = BillHarness(sessions: [s1]);
      h.reads.sessions['s1'] = s1;
      await h.pump(tester, const SessionDetailScreen(id: 's1', tab: 'bill'));
      expect(find.byKey(const ValueKey('yourPart')), findsOneWidget);
      expect(find.text('50,000 ₭'), findsWidgets);
      final mark = find.byKey(const ValueKey('mark_a__b'));
      expect(mark, findsOneWidget);
      await tester.tap(mark);
      await tester.pumpAndSettle();
      final up = h.backend.all.whereType<UpdateOp>().toList();
      expect(up.length, 1);
      expect(up.single.path, 'sessions/s1');
      expect(up.single.fields['settled.a__b'], true);
    });

    testWidgets('a player waiting for the bill sees the waiting text, no edit buttons', (tester) async {
      await setSize(tester);
      final s1 = ses({'calculated': false, 'createdBy': 'b'}, id: 's1');
      final h = BillHarness(me: 'c', role: 'member', sessions: [s1]);
      await h.pump(tester, const SessionDetailScreen(id: 's1', tab: 'bill'));
      expect(find.byKey(const ValueKey('enterBillBtn')), findsNothing);
      expect(find.text('Waiting for the organiser to enter the bill.'), findsOneWidget);
    });

    testWidgets('the Games tab is the slot: a stand-in until P3 fills it', (tester) async {
      await setSize(tester);
      final s1 = ses({'calculated': false, 'createdBy': 'a'}, id: 's1');
      final h = BillHarness(sessions: [s1]);
      await h.pump(tester, const SessionDetailScreen(id: 's1'));
      expect(find.text('Games of this session appear here.'), findsOneWidget);
    });

    testWidgets('?edit=1 opens the cost form straight away', (tester) async {
      await setSize(tester);
      final s1 = ses({'createdBy': 'a', 'courtCost': 200000, 'courtPayer': 'a'}, id: 's1');
      final h = BillHarness(sessions: [s1]);
      await h.pump(tester, const SessionDetailScreen(id: 's1', tab: 'bill', startEditing: true));
      expect(find.byKey(const ValueKey('calculateSplit')), findsOneWidget);
    });
  });

  group('cancel and leave (always asks first, in the app)', () {
    testWidgets('cancel session asks, then writes status cancelled', (tester) async {
      await setSize(tester);
      final s1 = ses({'calculated': false, 'createdBy': 'a'}, id: 's1');
      final h = BillHarness(sessions: [s1]);
      await h.pump(tester, const SessionDetailScreen(id: 's1', tab: 'bill'));
      await tester.ensureVisible(find.byKey(const ValueKey('cancelSessionBtn')));
      await tester.tap(find.byKey(const ValueKey('cancelSessionBtn')));
      await tester.pumpAndSettle();
      expect(h.backend.commits, isEmpty, reason: 'nothing before the answer');
      await tester.tap(find.byKey(const ValueKey('confirmNo')));
      await tester.pumpAndSettle();
      expect(h.backend.commits, isEmpty);
      await tester.tap(find.byKey(const ValueKey('cancelSessionBtn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirmYes')));
      await tester.pumpAndSettle();
      expect((h.backend.all.single as UpdateOp).fields, {'status': 'cancelled'});
    });

    testWidgets('leaving the cost form with changes asks first; untouched it just closes', (tester) async {
      await setSize(tester);
      final s1 = ses({'createdBy': 'a', 'courtCost': 200000, 'courtPayer': 'a'}, id: 's1');
      final h = BillHarness(sessions: [s1]);
      await h.pump(tester, const SessionDetailScreen(id: 's1', tab: 'bill', startEditing: true));
      // untouched: closes at once
      await tester.ensureVisible(find.byKey(const ValueKey('cancelEdit')));
      await tester.tap(find.byKey(const ValueKey('cancelEdit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('confirmTitle')), findsNothing);
      expect(find.byKey(const ValueKey('calculateSplit')), findsNothing);
    });

    testWidgets('a changed cost form asks before it is thrown away', (tester) async {
      await setSize(tester);
      final s1 = ses({'createdBy': 'a', 'courtCost': 200000, 'courtPayer': 'a'}, id: 's1');
      final h = BillHarness(sessions: [s1]);
      await h.pump(tester, const SessionDetailScreen(id: 's1', tab: 'bill', startEditing: true));
      await tester.ensureVisible(find.byKey(const ValueKey('addDinner')));
      await tester.tap(find.byKey(const ValueKey('addDinner')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('cancelEdit')));
      await tester.tap(find.byKey(const ValueKey('cancelEdit')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('confirmTitle')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('confirmNo')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('calculateSplit')), findsOneWidget, reason: 'keep editing');
      await tester.ensureVisible(find.byKey(const ValueKey('cancelEdit')));
      await tester.tap(find.byKey(const ValueKey('cancelEdit')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('confirmYes')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('calculateSplit')), findsNothing);
      expect(h.backend.commits, isEmpty);
    });
  });
}
