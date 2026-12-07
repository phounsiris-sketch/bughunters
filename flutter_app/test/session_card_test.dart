import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/logic/session_logic.dart';
import 'package:godsmash/models/models.dart';
import 'package:godsmash/widgets/session_card.dart';

void main() {
  testWidgets('SessionCard shows date, time, court and player count', (tester) async {
    final s = Session.fromMap('s1', {
      'groupId': 'main',
      'date': '2026-12-07',
      'time': '18:00',
      'duration': 2,
      'courtName': 'Court One',
      'players': ['a', 'b', 'c', 'd'],
    });
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SessionCard(session: s, phase: SessionPhase.soon)),
    ));
    expect(find.text('Mon 7 Dec 2026'), findsOneWidget);
    expect(find.textContaining('18:00'), findsOneWidget);
    expect(find.text('Court One'), findsOneWidget);
    expect(find.text('4 players'), findsOneWidget);
    expect(find.text('Upcoming'), findsOneWidget);
  });
}
