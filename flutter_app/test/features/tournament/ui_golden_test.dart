// The tournament screens at 390 x 844 (dpr 2) in the two default palettes (dark = navy, light = mint), to hold them against the web v288
// screenshots. Goldens are compared on macOS only (font rasterising differs per OS); elsewhere the test only checks that everything renders.
// Update: flutter test --update-goldens test/features/tournament/ui_golden_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/tournament/engine.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';
import 'ui_support.dart';

Future<void> shot(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  if (Platform.isMacOS) await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
}

Future<void> scrollBy(WidgetTester tester, double dy) async {
  await tester.drag(find.byType(ListView).first, Offset(0, -dy));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadFonts);
  setUp(loadEn);

  for (final dark in [true, false]) {
    final m = dark ? 'dark' : 'light';

    testWidgets('start screen ($m)', (tester) async {
      await pumpUi(tester, dark: dark, players: 6);
      await shot(tester, 'tour_start_$m');
    });

    testWidgets('rotation running ($m)', (tester) async {
      await pumpUi(tester, dark: dark, tourney: played(4, games: 2));
      await shot(tester, 'tour_rotation_$m');
      await scrollBy(tester, 560);
      await shot(tester, 'tour_rotation_scrolled_$m');
    });

    testWidgets('score editor open ($m)', (tester) async {
      await pumpUi(tester, dark: dark, tourney: played(4, games: 2));
      await tester.tap(find.text('Play match 3 of 3'));
      await tester.pumpAndSettle();
      await scrollBy(tester, 620);
      await shot(tester, 'tour_editor_$m');
    });

    testWidgets('final playing ($m)', (tester) async {
      await pumpUi(tester, dark: dark, tourney: played(4, games: 3, draw: true));
      await shot(tester, 'tour_final_$m');
    });

    testWidgets('winner ($m)', (tester) async {
      await pumpUi(tester, dark: dark, tourney: played(4, finish: true));
      await shot(tester, 'tour_winner_$m');
      await scrollBy(tester, 620);
      await shot(tester, 'tour_winner_scrolled_$m');
    });

    testWidgets('6 players round robin ($m)', (tester) async {
      await pumpUi(tester, dark: dark, players: 6, tourney: played(6, games: 6, draw: true));
      await shot(tester, 'tour_rr_$m');
    });
  }
}
