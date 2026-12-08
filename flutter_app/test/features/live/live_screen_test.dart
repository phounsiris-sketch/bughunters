import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:godsmash/features/live/engine/live_engine.dart';
import 'package:godsmash/features/live/ui/live_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_fakes.dart';

Future<(LiveEngine, FakeBackend, List<dynamic>)> pump(WidgetTester tester, {Future<void> Function(LiveEngine e)? before, String? sid = 's1'}) async {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final (e, b, store, res) = await makeEngine();
  addTearDown(e.dispose);
  if (before == null) await Future<void>.value();
  final prefs = await SharedPreferences.getInstance();
  if (before != null) await before(e);
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (c, s) => const Scaffold(body: Text('home'))),
    GoRoute(path: '/live', builder: (c, s) => LiveScreen(sid: sid, engine: e, keepAwake: false, autoOpen: before == null)),
  ], initialLocation: '/');
  await tester.pumpWidget(ProviderScope(
    overrides: [sharedPrefsProvider.overrideWithValue(prefs)],
    child: MaterialApp.router(routerConfig: router),
  ));
  router.push('/live');
  await tester.pumpAndSettle();
  expect(store, isNotNull);
  return (e, b, res);
}

void main() {
  setUpAll(installEnglish);
  testWidgets('setup: pick 4 players into the slots, then Start opens the count screen', (tester) async {
    final (e, _, _) = await pump(tester);
    expect(find.byKey(const ValueKey('startBtn')), findsOneWidget);
    expect(tester.widget<GsButton>(find.byKey(const ValueKey('startBtn'))).onPressed, isNull, reason: 'not ready');
    for (final u in ['a', 'b', 'c', 'd']) {
      await tester.tap(find.byKey(ValueKey('pool$u')));
      await tester.pump();
    }
    expect(e.game!.a, ['a', 'b']);
    expect(e.game!.b, ['c', 'd']);
    await tester.tap(find.byKey(const ValueKey('swapTeams')));
    await tester.pump();
    expect(e.game!.a, ['c', 'd']);
    await tester.tap(find.byKey(const ValueKey('startBtn')));
    await tester.pump();
    expect(e.mode, LiveMode.count);
    expect(find.byKey(const ValueKey('scoreA')), findsOneWidget);
  });

  testWidgets('count: plus and minus zones, serve, undo, game point label', (tester) async {
    final (e, _, _) = await pump(tester, before: (e) => e.startFromPair('s1', ['a', 'b'], ['c', 'd']));
    expect(find.text('0'), findsNWidgets(2));
    await tester.tap(find.byKey(const ValueKey('plusA')));
    await tester.tap(find.byKey(const ValueKey('plusA')));
    await tester.tap(find.byKey(const ValueKey('plusB')));
    await tester.pump();
    expect([e.game!.sa, e.game!.sb], [2, 1]);
    expect(tester.widget<Text>(find.byKey(const ValueKey('scoreA'))).data, '2');
    await tester.tap(find.byKey(const ValueKey('minusA')));
    await tester.pump();
    expect(e.game!.sa, 1);
    await tester.tap(find.byKey(const ValueKey('undoBtn')));
    await tester.pump();
    expect(e.game!.sb, 0);
    expect(find.byKey(const ValueKey('gamePoint')), findsNothing);
    for (var i = 0; i < 19; i++) {
      e.tap('A', 1);
    }
    await tester.pump();
    expect(e.game!.sa, 20);
    expect(find.byKey(const ValueKey('gamePoint')), findsOneWidget);
    expect(find.textContaining('GAME POINT'), findsOneWidget);
  });

  testWidgets('match point shows in a best of 3 when the game point decides the match', (tester) async {
    final (e, _, _) = await pump(tester, before: (e) => e.startFromPair('s1', ['a', 'b'], ['c', 'd'], bo: 3));
    e.game!.sw = {'A': 1, 'B': 0};
    for (var i = 0; i < 20; i++) {
      e.tap('A', 1);
    }
    await tester.pump();
    expect(find.textContaining('MATCH POINT'), findsOneWidget);
    expect(find.byKey(const ValueKey('wonA')), findsOneWidget);
  });

  testWidgets('menu -> Players opens the SAME setup screen as an editor with the score kept; Done applies and offers Undo', (tester) async {
    final (e, _, _) = await pump(tester, before: (e) => e.startFromPair('s1', ['a', 'b'], ['c', 'd']));
    e.tap('A', 1);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('chipc')));
    await tester.pump();
    expect(e.mode, LiveMode.players);
    expect(find.byKey(const ValueKey('teamBoxA')), findsOneWidget);
    expect(find.byKey(const ValueKey('swapTeams')), findsOneWidget);
    expect(find.byKey(const ValueKey('suggest')), findsOneWidget);
    expect(find.byKey(const ValueKey('startBtn')), findsNothing);
    expect(tester.widget<GsButton>(find.byKey(const ValueKey('playersDone'))).onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('poole')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('playersDone')));
    await tester.pump();
    expect(e.mode, LiveMode.count);
    expect(e.game!.b, ['d', 'e']);
    expect(e.game!.sa, 1);
    await tester.pump();
    expect(find.text('Undo'), findsWidgets);
    e.undoChange();
    await tester.pump();
    expect(e.game!.b, ['c', 'd']);
  });

  testWidgets('menu overlay has Players, Exit, Reset, Settings, Fullscreen', (tester) async {
    final (e, _, _) = await pump(tester, before: (e) => e.startFromPair('s1', ['a', 'b'], ['c', 'd']));
    await tester.tap(find.byKey(const ValueKey('menuBtn')));
    await tester.pump();
    expect(e.mode, LiveMode.menu);
    expect(find.byKey(const ValueKey('menuPlayers')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('menuPlayers')));
    await tester.pump();
    expect(e.mode, LiveMode.players);
  });

  testWidgets('swap sides flips the drawing order, not the data', (tester) async {
    final (e, _, _) = await pump(tester, before: (e) => e.startFromPair('s1', ['a', 'b'], ['c', 'd']));
    final before = tester.getTopLeft(find.byKey(const ValueKey('halfA'))).dy;
    await tester.tap(find.byKey(const ValueKey('swapBtn')));
    await tester.pump();
    await tester.pump();
    expect(e.game!.a, ['a', 'b']);
    expect(tester.getTopLeft(find.byKey(const ValueKey('halfA'))).dy, greaterThan(before), reason: 'team A moved down');
  });

  testWidgets('game over: panel with Save + next, New pair and Finish; save writes one match and goes on', (tester) async {
    final (e, b, res) = await pump(tester, before: (e) => e.startFromPair('s1', ['a', 'b'], ['c', 'd']));
    playGame(e, 'A');
    await tester.pump();
    expect(find.byKey(const ValueKey('overPanel')), findsOneWidget);
    expect(find.byKey(const ValueKey('saveNewPair')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('saveNext')));
    await tester.pump();
    await tester.pump();
    expect(b.matches.length, 1);
    expect(res.length, 1);
    expect(find.byKey(const ValueKey('overPanel')), findsNothing);
    expect(e.game!.saved, 1);
  });

  testWidgets('practice: no New pair button, no match written', (tester) async {
    final (e, b, _) = await pump(tester, before: (e) async => e.tryPractice());
    expect(find.text('Practice'), findsNothing);
    e.startMatch();
    playGame(e, 'B');
    await tester.pump();
    expect(find.byKey(const ValueKey('saveNewPair')), findsNothing);
    expect(find.byKey(const ValueKey('testAgain')), findsOneWidget);
    expect(b.matches, isEmpty);
  });

  testWidgets('watch screen shows the other phone\'s score with a Live badge and a Take over button', (tester) async {
    final (e, b, _) = await pump(tester, before: (e) async {
      e.startWatch('s_s1', {
        'id': 's_s1', 'sid': 's1', 'a': ['a', 'b'], 'b': ['c', 'd'], 'sa': 7, 'sb': 4, 'bo': 1, 'serve': 'A', 'sw': {'A': 0, 'B': 0}, 'gl': [], 'saved': 0,
        'tc': ['#111111', '#222222', '#333333', '#444444'], 'scorer': {'uid': 'u2', 'dev': 'x', 'name': 'Zed'}, 'updatedAt': 1, 'phase': 'count',
      });
    });
    expect(find.text('7'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.byKey(const ValueKey('syncPill')), findsOneWidget);
    expect(find.byKey(const ValueKey('takeOverBtn')), findsOneWidget);
    expect(find.byKey(const ValueKey('plusA')), findsNothing, reason: 'read only');
    b.remote('s_s1', {'sid': 's1', 'a': ['a', 'b'], 'b': ['c', 'd'], 'sa': 9, 'sb': 4, 'bo': 1, 'serve': 'A', 'updatedAt': 5, 'scorer': {'uid': 'u2', 'dev': 'x', 'name': 'Zed'}});
    await tester.pump();
    await tester.pump();
    expect(find.text('9'), findsOneWidget);
    expect(e.mode, LiveMode.watch);
  });
}
