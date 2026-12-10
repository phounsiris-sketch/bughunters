import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/places_social/logic/health_engine.dart';
import 'package:godsmash/features/places_social/places_social.dart';
import 'package:material_ui/material_ui.dart';

import '../rank_home/harness.dart' show testI18n;

String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

List<Workout> _workouts() {
  final today = _iso(DateTime.now());
  final ms = [
    for (var i = 0; i < 2; i++) HMatch(sessionId: 's1', minutes: 20, teamA: const ['me'], teamB: const ['x'], games: const [HGame(21, 10)], createdAt: 1000 + i, date: today),
  ];
  return healthWorkouts(null, null, 'me', ms, [HSession(id: 's1', date: today, time: '18:00')]);
}

Future<List<String>> _pump(WidgetTester tester, Widget child, List<Workout> ws) async {
  final i18n = testI18n();
  final seen = <String>[];
  tester.view.physicalSize = const Size(480, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (c, s) => Scaffold(body: SingleChildScrollView(child: child))),
    GoRoute(path: '/health', builder: (c, s) { seen.add('health:${s.uri.queryParameters['k']}'); return const Scaffold(); }),
    GoRoute(path: '/workout/:id', builder: (c, s) { seen.add('workout:${s.pathParameters['id']}'); return const Scaffold(); }),
    GoRoute(path: '/profile/:sub', builder: (c, s) { seen.add('profile:${s.pathParameters['sub']}'); return const Scaffold(); }),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: [myWorkoutsProvider.overrideWithValue(ws)],
    child: I18nScope(i18n: i18n, child: MaterialApp.router(routerConfig: router)),
  ));
  await tester.pumpAndSettle();
  return seen;
}

void main() {
  final i18n = testI18n();
  String t(String k) => i18n.t(k);

  testWidgets('Health dash card shows this week and opens Health on week and month', (tester) async {
    final seen = await _pump(tester, const HealthDashCard(), _workouts());
    expect(find.byKey(const ValueKey('healthDashCard')), findsOneWidget);
    expect(find.text(t('healthTitle')), findsOneWidget);
    expect(find.textContaining('1 ${t('healthSessions')}'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('healthDashHead')));
    await tester.pumpAndSettle();
    expect(seen, ['health:week']);
  });

  testWidgets('Health dash card month path opens Health on month', (tester) async {
    final seen = await _pump(tester, const HealthDashCard(), _workouts());
    await tester.tap(find.text(t('healthMonth')));
    await tester.pumpAndSettle();
    expect(seen, ['health:month']);
  });

  testWidgets('latest workout card: tiles, and See workout opens the workout page', (tester) async {
    final seen = await _pump(tester, const HealthLatestCard(), _workouts());
    expect(find.byKey(const ValueKey('healthLatestCard')), findsOneWidget);
    expect(find.textContaining(t('healthLatestWorkout')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('healthSeeWorkout')));
    await tester.pumpAndSettle();
    expect(seen, ['workout:s1']);
  });

  testWidgets('latest workout card is empty without a timed game', (tester) async {
    await _pump(tester, const HealthLatestCard(), const []);
    expect(find.byKey(const ValueKey('healthLatestCard')), findsNothing);
  });

  testWidgets('Health screen starts on the range asked for', (tester) async {
    final i18n2 = testI18n();
    tester.view.physicalSize = const Size(480, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [myWorkoutsProvider.overrideWithValue(const <Workout>[])],
      child: I18nScope(i18n: i18n2, child: const MaterialApp(home: HealthScreen(initialKind: 'month'))),
    ));
    await tester.pump();
    final now = DateTime.now();
    expect(find.textContaining('${now.year}'), findsWidgets);
  });
}
