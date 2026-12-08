// The tournament screens at 390 x 844 (dpr 2) in the two default palettes (dark = navy, light = mint), to hold them against the web v288
// screenshots. Goldens are compared on macOS only (font rasterising differs per OS); elsewhere the test only checks that everything renders.
// Update: flutter test --update-goldens test/features/tournament/ui_golden_test.dart
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:godsmash/features/tournament/hof.dart';
import 'package:godsmash/features/tournament/hof_view.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/tournament/tournament_panel.dart';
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

  for (final dark in [true, false]) {
    final m = dark ? 'dark' : 'light';

    // the strip under a session card (js tourCardHtml): not started, running, finished
    for (final st in ['start', 'running', 'done']) {
      testWidgets('session strip $st ($m)', (tester) async {
        final tn = st == 'start' ? null : (st == 'running' ? played(4, games: 2) : played(4, finish: true));
        await pumpUi(
          tester,
          dark: dark,
          players: st == 'start' ? 6 : 4,
          tourney: tn,
          home: Builder(builder: (ctx) {
            final k = AppTokens.of(ctx);
            return Scaffold(
              backgroundColor: k.bg,
              body: Padding(
                padding: const EdgeInsets.fromLTRB(16, 60, 16, 0),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ClipRRect(borderRadius: BorderRadius.circular(16), child: DecoratedBox(decoration: BoxDecoration(color: k.card, border: Border.all(color: k.border)), child: const TournamentPanel(sessionId: 'S1'))),
                ),
              ),
            );
          }),
        );
        await shot(tester, 'tour_strip_${st}_$m');
      });
    }

    testWidgets('ask sheet: start question ($m)', (tester) async {
      await pumpUi(tester, dark: dark, players: 6);
      await tester.tap(find.textContaining('Start · 6 players'));
      await tester.pumpAndSettle();
      await shot(tester, 'tour_sheet_ask_$m');
    });

    testWidgets('ask sheet: danger (cancel tournament) ($m)', (tester) async {
      await pumpUi(tester, dark: dark, tourney: played(4, games: 2));
      await tester.tap(find.text('Cancel tournament · play normal'));
      await tester.pumpAndSettle();
      await shot(tester, 'tour_sheet_danger_$m');
    });

    testWidgets('info sheet ($m)', (tester) async {
      await pumpUi(tester, dark: dark, tourney: played(4, games: 2));
      await tester.tap(find.byTooltip('How the tournament works'));
      await tester.pumpAndSettle();
      await shot(tester, 'tour_sheet_info_$m');
    });

    testWidgets('fairness sheet ($m)', (tester) async {
      await pumpUi(tester, dark: dark, tourney: played(4, games: 2));
      await tester.scrollUntilVisible(find.text('Fairness: partners & rest'), 300, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('Fairness: partners & rest'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fairness: partners & rest'));
      await tester.pumpAndSettle();
      await shot(tester, 'tour_sheet_fair_$m');
    });

    testWidgets('series format sheet ($m)', (tester) async {
      await pumpUi(tester, dark: dark, tourney: played(4, games: 3, draw: true));
      await tester.tap(find.textContaining('Format:').first);
      await tester.pumpAndSettle();
      await shot(tester, 'tour_sheet_format_$m');
    });

    testWidgets('change player sheet ($m)', (tester) async {
      await pumpUi(tester, dark: dark, tourney: played(4, games: 2));
      await tester.scrollUntilVisible(find.text('Change player'), 300, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('Change player'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Change player').first);
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('Mike')).first);
      await tester.pumpAndSettle();
      await shot(tester, 'tour_sheet_sub_$m');
    });
  }

  // Hall of Fame (the Stats tab content): empty and with champions, then the share sheet
  for (final dark in [true, false]) {
    final m = dark ? 'dark' : 'light';
    for (final filled in [false, true]) {
      testWidgets('hall of fame ${filled ? 'list' : 'empty'} ($m)', (tester) async {
        await tester.runAsync(loadFonts);
        tester.view.physicalSize = const Size(780, 1688);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final users = {for (var i = 0; i < 6; i++) 'u$i': UserDoc('u$i', {'displayName': names[i]})};
        final rec = hofRecord({'id': 'S1', 'date': '2026-12-05', 'groupId': 'g1', 'createdAt': 5, 'tourney': played(4, finish: true)}, 'g1', (u) => names[int.parse(u.substring(1))], 'u0')!;
        final rec2 = hofRecord({'id': 'S2', 'date': '2026-11-28', 'groupId': 'g1', 'createdAt': 4, 'tourney': played(6, finish: true, seed: 5)}, 'g1', (u) => names[int.parse(u.substring(1))], 'u0')!;
        await tester.pumpWidget(ProviderScope(
          overrides: [
            sharedPrefsProvider.overrideWithValue(prefs),
            currentGroupIdProvider.overrideWithValue('g1'),
            currentUidProvider.overrideWithValue('u0'),
            usersByIdProvider.overrideWithValue(users),
            currentGroupProvider.overrideWithValue(GroupDoc('g1', {'name': 'Godsmash Club'})),
            currentMemberProvider.overrideWithValue(null),
            hallOfFameProvider.overrideWith((ref, gid) => Stream.value(filled ? [HofDoc('S1', {...rec}..remove('src')), HofDoc('S2', {...rec2}..remove('src'))] : <HofDoc>[])),
            groupSessionsProvider.overrideWith((ref, gid) => Stream.value(<SessionDoc>[])),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: themeFor(dark),
            home: Builder(builder: (ctx) => Scaffold(backgroundColor: AppTokens.of(ctx).bg, body: SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.all(16), child: const HallOfFameView())))),
          ),
        ));
        await shot(tester, 'tour_hof_${filled ? 'list' : 'empty'}_$m');
        if (filled) {
          await tester.tap(find.byTooltip('Share winner card').first);
          await tester.pumpAndSettle();
          await shot(tester, 'tour_share_sheet_$m');
        }
      });
    }
  }
}
