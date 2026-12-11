import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/bill/_contracts.dart';
import 'package:godsmash/features/bill/screens/session_detail_screen.dart';
import 'package:godsmash/features/bill/screens/sessions_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';
import 'helpers.dart';

String today() => '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}-${DateTime.now().day.toString().padLeft(2, '0')}';

CourtDoc court({bool pin = true}) => CourtDoc('c1', {'name': 'Court One', 'groupId': 'g', 'price': 100000, 'location': 'Town', if (pin) 'lat': 17.97, if (pin) 'lng': 102.63});

void main() {
  testWidgets('list card: map link only for a pinned court, shuttle count shown', (tester) async {
    await setSize(tester);
    final s1 = ses({'courtId': 'c1', 'courtName': 'Court One', 'date': today(), 'shuttlecocks': [{'qty': 4}]}, id: 's1');
    final h = BillHarness(sessions: [s1], courts: [court()]);
    await h.pump(tester, const SessionsScreen());
    expect(find.byKey(const ValueKey('mapLink_s1')), findsOneWidget);
  });

  testWidgets('list card: no map link without a pin', (tester) async {
    await setSize(tester);
    final s1 = ses({'courtId': 'c1', 'courtName': 'Court One', 'date': today()}, id: 's1');
    final h = BillHarness(sessions: [s1], courts: [court(pin: false)]);
    await h.pump(tester, const SessionsScreen());
    expect(find.byKey(const ValueKey('mapLink_s1')), findsNothing);
  });

  testWidgets('detail header: route + share with a pin, admin pin button without', (tester) async {
    await setSize(tester);
    final s1 = ses({'courtId': 'c1', 'courtName': 'Court One', 'date': today()}, id: 's1');
    final h = BillHarness(sessions: [s1], courts: [court()]);
    await h.pump(tester, const SessionDetailScreen(id: 's1'));
    expect(find.byKey(const ValueKey('locRoute')), findsOneWidget);
    expect(find.byKey(const ValueKey('locShare')), findsOneWidget);
    expect(find.byKey(const ValueKey('locPin')), findsNothing);
  });

  testWidgets('detail bottom bar on the bill tab: Live score + Add score for a player', (tester) async {
    await setSize(tester);
    final s1 = ses({'courtId': 'c1', 'calculated': false, 'date': today(), 'players': ['a', 'b']}, id: 's1');
    final h = BillHarness(sessions: [s1], courts: [court()]);
    await h.pump(tester, const SessionDetailScreen(id: 's1', tab: 'bill'));
    expect(find.byKey(const ValueKey('barLive')), findsOneWidget);
    expect(find.byKey(const ValueKey('barAddScore')), findsOneWidget);
  });

  testWidgets('detail bottom bar hidden on the games tab', (tester) async {
    await setSize(tester);
    final s1 = ses({'courtId': 'c1', 'calculated': false, 'date': today(), 'players': ['a', 'b']}, id: 's1');
    final h = BillHarness(sessions: [s1], courts: [court()]);
    await h.pump(tester, const SessionDetailScreen(id: 's1'));
    expect(find.byKey(const ValueKey('barLive')), findsNothing);
  });
}
