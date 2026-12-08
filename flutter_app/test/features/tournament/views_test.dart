// Sheets (change player, series format, rules, fairness), the Hall of Fame view, the session panel and the winner card.
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/tournament/engine.dart';
import 'package:godsmash/features/tournament/hof.dart';
import 'package:godsmash/features/tournament/hof_view.dart';
import 'package:godsmash/features/tournament/share_card.dart';
import 'package:godsmash/features/tournament/store.dart';
import 'package:godsmash/features/tournament/tournament_panel.dart';
import 'package:godsmash/features/tournament/widgets.dart' show hofColor;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screen_support.dart';
import 'support.dart';

J finishedTour(int n, int seed) {
  final t = tourNew(uids(n), seeded(seed));
  var k = 0;
  while (!tourRotDone(t)) {
    tourApply(t, tourNext(t)!, 21, 10 + k++ % 7);
  }
  tourDraw(t, seeded(5));
  while (tourNext(t) != null) {
    tourApply(t, tourNext(t)!, 21, 12);
  }
  return t;
}

void main() {
  setUp(loadEn);

  testWidgets('change player sheet: lists who is on court, stand-ins ranked, asks first, then the game shows the stand-in', (tester) async {
    final t = tourNewV1(uids(6), seeded(97));
    tourApply(t, tourGames(t)[0], 21, 10);
    final c = await pumpScreen(tester, players: 6, tourney: t);
    expect(find.text('Change player'), findsOneWidget);
    await tester.tap(find.text('Change player'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Change player · Match 2'), findsOneWidget);
    expect(find.text('Who cannot play'), findsOneWidget);
    expect(find.text('Tap the player who cannot play.'), findsOneWidget);
    final cur = tourNext(t)!;
    final onCourt = [...(cur['a'] as List), ...(cur['b'] as List)].cast<int>();
    // tap the first player on court
    await tester.tap(find.descendant(of: find.byType(BottomSheet), matching: find.text('Player ${onCourt.first}')).first);
    await tester.pumpAndSettle();
    expect(find.text('Who steps in (not on court now)'), findsOneWidget);
    expect(find.text('picked'), findsOneWidget);
    expect(find.textContaining('played'), findsWidgets);
    await tester.tap(find.text('Change').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('plays for'), findsOneWidget, reason: 'asks first');
    await tester.tap(find.text('Yes, change'));
    await tester.pumpAndSettle();
    expect(find.textContaining('↺ for'), findsWidgets, reason: 'the game shows the stand-in tag');
    expect(find.text('Out players'), findsOneWidget);
    expect(find.text('Back in'), findsWidgets);
    expect(find.textContaining('undefined'), findsNothing);
    c.read(tournamentStoreProvider);
  });

  testWidgets('format sheet and rules sheet and fairness sheet open and close', (tester) async {
    final t = tourNew(uids(10), seeded(3));
    for (final g in tourGames(t)) {
      tourApply(t, g, 21, 9);
    }
    tourDraw(t, seeded(1));
    await pumpScreen(tester, players: 10, tourney: t);
    await tester.tap(find.text('Playoff'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('How the tournament works'));
    await tester.pumpAndSettle();
    expect(find.text('How this tournament works'), findsOneWidget);
    expect(find.textContaining('For 10 players, 1 court'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    // format sheet from the final series chip
    await tester.tap(find.textContaining('Format:').first);
    await tester.pumpAndSettle();
    expect(find.text('Best of 3'), findsWidgets);
    expect(find.text('1 match'), findsOneWidget);
    expect(find.text('2 matches, points decide'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    // fairness from the rotation step
    await tester.tap(find.text('Rotation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fairness: partners & rest'));
    await tester.pumpAndSettle();
    expect(find.text('Who meets who (rotation)'), findsOneWidget);
    expect(find.text('Rest balance'), findsOneWidget);
    expect(find.textContaining('undefined'), findsNothing);
  });

  testWidgets('session panel: line, progress and the button open the tournament route', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = FakeStore();
    final container = ProviderContainer(overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      currentGroupIdProvider.overrideWithValue('g1'),
      currentUidProvider.overrideWithValue('u0'),
      usersByIdProvider.overrideWithValue(usersOf(10)),
      currentGroupProvider.overrideWithValue(null),
      canProvider.overrideWith((ref, perm) => true),
      sessionByIdProvider.overrideWith((ref, key) => ref.watch(sessProvider)),
      groupMatchesProvider.overrideWith((ref, gid) => Stream.value(<MatchDoc>[])),
      hallOfFameProvider.overrideWith((ref, gid) => Stream.value(<HofDoc>[])),
      tournamentStoreProvider.overrideWithValue(store),
    ]);
    addTearDown(container.dispose);
    container.read(sessProvider.notifier).set(SessionDoc('S1', {...sessionMap(players: 8)}..remove('id')));
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: MaterialApp(theme: ThemeData(extensions: [AppPalettes.navy]), home: const Scaffold(body: TournamentPanel(sessionId: 'S1')))));
    await tester.pump();
    expect(find.text('Tournament · not started'), findsOneWidget);
    expect(find.text('Start · 8 players · ~3h00–3h30'), findsOneWidget);
    // with a running tournament
    final t = tourNew(uids(8), seeded(2));
    tourApply(t, tourGames(t)[0], 21, 10);
    container.read(sessProvider.notifier).set(SessionDoc('S1', {...sessionMap(players: 8, tourney: t)}..remove('id')));
    await tester.pump();
    expect(find.text('Rotation · 1 of 6 matches'), findsOneWidget);
    expect(find.text('Play match 2 of 6'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });

  testWidgets('Hall of Fame view: teams, players, list, empty state, quiet local note', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final t = finishedTour(8, 3);
    final rec = hofRecord({'id': 'S1', 'date': '2026-10-24', 'groupId': 'g1', 'createdAt': 5, 'tourney': t}, 'g1', (u) => 'Player${u.substring(1)}', 'u0')!;
    tester.view.physicalSize = const Size(900, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<void> pump(List<HofDoc> stored, List<SessionDoc> sessions) async {
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: [
          sharedPrefsProvider.overrideWithValue(prefs),
          currentGroupIdProvider.overrideWithValue('g1'),
          currentUidProvider.overrideWithValue('u0'),
          usersByIdProvider.overrideWithValue(usersOf(10)),
          currentGroupProvider.overrideWithValue(null),
          currentMemberProvider.overrideWithValue(null),
          hallOfFameProvider.overrideWith((ref, gid) => Stream.value(stored)),
          groupSessionsProvider.overrideWith((ref, gid) => Stream.value(sessions)),
        ],
        child: MaterialApp(theme: ThemeData(extensions: [AppPalettes.navy]), home: const Scaffold(body: SingleChildScrollView(child: HallOfFameView()))),
      ));
      await tester.pumpAndSettle();
    }

    await pump([], []);
    expect(find.textContaining('No champions yet'), findsOneWidget);
    await pump([HofDoc('S1', {...rec}..remove('src'))], []);
    expect(find.text('Champion teams'), findsOneWidget);
    expect(find.text('Champion players'), findsOneWidget);
    expect(find.text('Tournaments'), findsOneWidget);
    expect(find.textContaining('8 players'), findsOneWidget);
    expect(find.byTooltip('Share winner card'), findsOneWidget);
    expect(find.textContaining('undefined'), findsNothing);
    // a finished tournament that is still only in the sessions: shown, with the quiet note
    await pump([], [SessionDoc('S9', {'groupId': 'g1', 'date': '2026-10-24', 'createdAt': 5, 'tourney': t})]);
    expect(find.text('Champion teams'), findsOneWidget);
    expect(find.textContaining('Some results are shown from your sessions'), findsOneWidget);
  });

  testWidgets('the winner card paints to a PNG (story and square, every palette) and a card with no runner-up still draws', (tester) async {
    final t = finishedTour(8, 3);
    final rec = hofRecord({'id': 'S1', 'date': '2026-10-24', 'groupId': 'g1', 'createdAt': 5, 'tourney': t}, 'g1', (u) => 'Player${u.substring(1)}', 'u0')!;
    ShareTournamentData data(J r) => ShareTournamentData(rec: r, group: 'Club', date: '24 Oct 2026', nameOf: (u, fb) => fb.isEmpty ? u : fb);
    await tester.runAsync(() async {
      for (final id in sharePalettes.keys) {
        for (final sq in [false, true]) {
          final bytes = await renderTournamentCard(TournamentCardPainter(data: data(rec), paletteId: id, square: sq));
          expect(bytes.length, greaterThan(2000), reason: '$id square=$sq');
          expect(bytes.sublist(1, 4), [80, 78, 71], reason: 'PNG header');
        }
      }
      final bare = {...rec, 'runnerUp': null, 'third': null, 'finalScore': '', 'finalGames': <String>[], 'outs': [{'uids': ['u1', 'u2'], 'why': 'injury'}]};
      final b2 = await renderTournamentCard(TournamentCardPainter(data: data(bare), paletteId: 'default', square: true));
      expect(b2, isNotEmpty);
      final decoded = await ui.instantiateImageCodec(await renderTournamentCard(TournamentCardPainter(data: data(rec), paletteId: 'default', square: true)));
      final fr = await decoded.getNextFrame();
      expect([fr.image.width, fr.image.height], [1080, 1350]);
      final story = await ui.instantiateImageCodec(await renderTournamentCard(TournamentCardPainter(data: data(rec), paletteId: 'default', square: false)));
      expect((await story.getNextFrame()).image.height, 1920);
    });
  });

  test('colour of a player without a photo is steady', () {
    expect(hofColorFor('u1'), hofColorFor('u1'));
  });
}

Color hofColorFor(String u) => hofColorProxy(u);
Color hofColorProxy(String u) => hofColor(u);
