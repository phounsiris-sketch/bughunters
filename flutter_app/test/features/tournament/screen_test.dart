// The tournament screen end to end with the real widgets (providers overridden, a fake store that feeds saves back like the
// Firestore stream does). Mirrors the screen assertions of tests/tournament.test.js section 8 and tournament-v249 section 11.
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/tournament/engine.dart';
import 'package:godsmash/features/tournament/widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

import 'screen_support.dart';

void main() {
  setUp(loadEn);

  testWidgets('start, draw, play a score, make the pairs, playoff, winner podium, tabs, clear asks', (tester) async {
    await pumpScreen(tester);
    expect(find.text('Start · 8 players · ~3h00–3h30'), findsOneWidget);
    expect(find.text('How it works'), findsOneWidget);
    await tester.tap(find.text('Start · 8 players · ~3h00–3h30'));
    await tester.pumpAndSettle();
    expect(find.text('Start tournament?'), findsOneWidget, reason: 'start asks before drawing');
    await tester.tap(find.text('Yes, draw now'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    // after the draw
    expect(find.text('Cancel tournament · play normal'), findsOneWidget);
    expect(find.text('Rotation'), findsOneWidget);
    expect(find.text('Pairs'), findsOneWidget);
    expect(find.text('Playoff'), findsOneWidget);
    expect(find.text('Winner'), findsOneWidget);
    expect(count('Waiting'), 5, reason: 'the 5 matches after the up-next one say Waiting');
    expect(count('Live score'), 1, reason: 'only the up-next match has Live score');
    expect(find.text('Fairness: partners & rest'), findsOneWidget);
    expect(find.text('Player standings'), findsOneWidget);
    expect(find.text('Who meets who (rotation)'), findsNothing);
    expect(find.textContaining('undefined'), findsNothing);
    expect(find.textContaining('NaN'), findsNothing);
    // the stage button opens the score editor, save puts the score
    await tester.tap(find.text('Play match 1 of 6'));
    await tester.pumpAndSettle();
    expect(find.text('Save score'), findsOneWidget);
    await tester.tap(find.text('Save score'));
    await tester.pumpAndSettle();
    expect(find.text('Score saved.'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    // play the rest of the rotation through the screen
    for (var i = 2; i <= 6; i++) {
      await tester.tap(find.text('Play match $i of 6'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save score'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Make the pairs'), findsWidgets);
    expect(find.textContaining('Rotation done: 6 matches'), findsOneWidget);
    await tester.tap(find.text('Make the pairs').first);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Playoff bracket'), findsOneWidget);
    // play until the tournament is done (each tap: the stage button then Save score)
    var guard = 0;
    while (find.text('See the winner').evaluate().isEmpty && guard++ < 20) {
      final play = find.byWidgetPredicate((w) => w is Text && (w.data ?? '').startsWith('Play '));
      expect(play, findsWidgets);
      await tester.tap(play.first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save score'));
      await tester.pumpAndSettle();
    }
    expect(find.text('See the winner'), findsOneWidget);
    // the podium: 2nd, 1st, 3rd from left to right
    Finder inPodium(String s) => find.descendant(of: find.byType(TnPodium), matching: find.text(s));
    final x2 = tester.getCenter(inPodium('2nd')).dx, x1 = tester.getCenter(inPodium('1st')).dx, x3 = tester.getCenter(inPodium('3rd')).dx;
    expect(x2 < x1 && x1 < x3, isTrue, reason: 'podium order: 2nd, 1st, 3rd');
    expect(find.text('Share winner card'), findsOneWidget);
    expect(find.text('Cancel tournament · play normal'), findsNothing, reason: 'no cancel once done');
    // an earlier step opens for a look, then back to now
    await tester.tap(find.text('Rotation'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Rotation, random partners'), findsOneWidget);
    expect(find.textContaining('Back to now: Winner'), findsOneWidget);
    await tester.tap(find.textContaining('Back to now: Winner'));
    await tester.pumpAndSettle();
    // clear asks first (danger)
    await tester.tap(find.text('Reset tournament'));
    await tester.pumpAndSettle();
    expect(find.text('Clear this tournament?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.textContaining('undefined'), findsNothing);
  });

  testWidgets('a viewer sees no edit buttons and can open a finished tournament', (tester) async {
    final t = tourNew(uids(8), seeded(7));
    var k = 0;
    while (!tourRotDone(t)) {
      tourApply(t, tourNext(t)!, 21, 10 + k++ % 7);
    }
    tourDraw(t, seeded(5));
    while (tourNext(t) != null) {
      tourApply(t, tourNext(t)!, 21, 12);
    }
    await pumpScreen(tester, tourney: t, canRun: false);
    expect(find.text('See the winner'), findsOneWidget);
    expect(find.text('Reset tournament'), findsNothing);
    expect(find.text('Live score'), findsNothing);
    expect(find.text('Share winner card'), findsOneWidget);
  });

  testWidgets('act=start from the session card asks the start question at once', (tester) async {
    await pumpScreen(tester, act: 'start');
    await tester.pumpAndSettle();
    expect(find.text('Start tournament?'), findsOneWidget);
  });

  testWidgets('format 2 sizes render every step without errors: 4, 5, 7 and 12 players', (tester) async {
    for (final n in [4, 5, 7, 12]) {
      final t = tourNew(uids(n), seeded(n));
      await pumpScreen(tester, players: n, tourney: t);
      expect(find.text('Player standings'), findsOneWidget, reason: 'n=$n');
      expect(find.textContaining('undefined'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a pair out shows the out tag and the playoff series renders', (tester) async {
    final t = tourNew(uids(10), seeded(3));
    for (final g in tourGames(t)) {
      tourApply(t, g, 21, 9);
    }
    tourDraw(t, seeded(1));
    tourMarkOut(t, 0, 'injury', 'knee');
    await pumpScreen(tester, players: 10, tourney: t);
    expect(find.textContaining('Out: injury'), findsWidgets);
    expect(find.text('Playoff bracket'), findsOneWidget);
    expect(find.textContaining('Final · best of 3'), findsOneWidget);
    expect(find.text('Format:'), findsWidgets, reason: 'organiser sees the format chip');
  });
}
