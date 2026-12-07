import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/i18n/i18n.dart';
import 'package:godsmash/core/router/app_router.dart';
import 'package:godsmash/core/router/redirect.dart';
import 'package:godsmash/core/router/route_registry.dart';
import 'package:godsmash/core/router/routes.dart';
import 'package:material_ui/material_ui.dart';

typedef _S = ({bool authKnown, bool signedIn, bool groupsKnown, String? currentGroupId});

String pathOf(GoRouter r) => r.routerDelegate.currentConfiguration.uri.path;

void main() {
  I18n(en: const {'fl_comingIn': 'coming in {pkg}', 'navHome': 'Home', 'navGames': 'Games', 'navStats': 'Stats', 'navPublic': 'Public', 'navSettings': 'Settings'}, la: const {}, lang: 'en').install();

  test('route names are the web page ids from the inventory, each exactly once', () {
    const expected = [
      'auth', 'lock', 'splash', 'home', 'games', 'stats', 'public', 'settings', 'polls', 'poll-create', 'sessions', 'session-create', 'session-detail', 'payments',
      'dashboard', 'matches-all', 'matches', 'match-record', 'user', 'profile', 'profile-sub', 'config', 'trash', 'reports', 'groups', 'group-create', 'group-settings',
      'group-members', 'game-create', 'health', 'workout', 'live', 'tournament', 'join',
    ];
    final names = routeSpecs.map((s) => s.name).toList();
    expect(names.toSet(), expected.toSet());
    expect(names.length, names.toSet().length, reason: 'no duplicate route name');
    final paths = routeSpecs.map((s) => s.path).toList();
    expect(paths.length, paths.toSet().length);
  });

  test('paths follow the contract', () {
    expect(specByName('session-detail')!.path, '/session/:id');
    expect(specByName('profile-sub')!.path, '/profile/:sub');
    expect(specByName('config')!.path, '/config/:tab');
    expect(specByName('live')!.path, '/live/:sid');
    expect(specByName('tournament')!.path, '/tournament/:sid');
    expect(specByName('join')!.path, '/join/:gidCode');
    expect(Routes.sessionPath('abc', tab: 'bill'), '/session/abc?tab=bill');
    expect(Routes.statsPath(tab: 'hof'), '/stats?tab=hof');
    expect(Routes.joinPath('main', 'AB12'), '/join/main.AB12');
  });

  test('every route belongs to a package (P0 to P6) and the web router rules are kept', () {
    for (final s in routeSpecs) {
      expect(RegExp(r'^P[0-6]$').hasMatch(s.package), isTrue, reason: s.name);
    }
    // js GROUP_PAGES
    const groupPages = ['home', 'games', 'polls', 'sessions', 'dashboard', 'payments', 'config', 'session-detail', 'session-create', 'poll-create', 'group-settings', 'group-members', 'stats', 'matches', 'matches-all', 'match-record', 'reports', 'health', 'workout'];
    for (final n in groupPages) {
      expect(specByName(n)!.groupPage, isTrue, reason: n);
    }
    // js PUBLIC_PAGES
    for (final n in ['public', 'game-create']) {
      expect(specByName(n)!.publicZone, isTrue, reason: n);
    }
    // js navOf
    expect(specByName('polls')!.tab, NavTab.games);
    expect(specByName('session-detail')!.tab, NavTab.games);
    expect(specByName('trash')!.tab, NavTab.settings);
    expect(specByName('game-create')!.tab, NavTab.public);
    expect(specByName('health')!.tab, NavTab.home);
    // full screen routes sit outside the shell
    for (final n in ['auth', 'lock', 'splash', 'live', 'join']) {
      expect(specByName(n)!.shell, isFalse, reason: n);
    }
  });

  test('specForLocation matches paths with params and ignores the query', () {
    expect(specForLocation('/session/abc?tab=bill')!.name, 'session-detail');
    expect(specForLocation('/profile')!.name, 'profile');
    expect(specForLocation('/profile/about')!.name, 'profile-sub');
    expect(specForLocation('/config/players')!.name, 'config');
    expect(specForLocation('/live/s1')!.name, 'live');
    expect(specForLocation('/nope'), isNull);
  });

  group('redirect rules', () {
    String? go(String loc, {bool authKnown = true, bool signedIn = true, bool groupsKnown = true, String? group = 'main'}) =>
        gsRedirect(location: loc, authKnown: authKnown, signedIn: signedIn, groupsKnown: groupsKnown, currentGroupId: group);

    test('unknown sign-in state shows the splash', () {
      expect(go('/home', authKnown: false), '/splash');
      expect(go('/splash', authKnown: false), isNull);
    });
    test('signed out goes to /auth and remembers where it wanted to go', () {
      expect(go('/home', signedIn: false), '/auth?from=%2Fhome');
      expect(go('/session/s1?tab=bill', signedIn: false), '/auth?from=%2Fsession%2Fs1%3Ftab%3Dbill');
      expect(go('/auth', signedIn: false), isNull);
      expect(go('/join/main.AB12', signedIn: false), startsWith('/auth?from='));
    });
    test('signed in leaves /auth and /splash', () {
      expect(go('/auth'), '/home');
      expect(go('/splash'), '/home');
      expect(go('/auth?from=%2Fsession%2Fs1', signedIn: true), '/session/s1');
      expect(go('/auth?from=%2Fauth', signedIn: true), '/home');
      expect(go('/auth?from=https://evil.example', signedIn: true), '/home');
    });
    test('group pages need a current group, others do not', () {
      expect(go('/polls', group: null), '/groups');
      expect(go('/home', group: null), '/groups');
      expect(go('/session/s1', group: null), '/groups');
      expect(go('/settings', group: null), isNull);
      expect(go('/groups', group: null), isNull);
      expect(go('/public', group: null), isNull);
      expect(go('/polls', group: 'main'), isNull);
      expect(go('/polls', group: null, groupsKnown: false), isNull, reason: 'do not bounce while the memberships are loading');
    });
  });

  Future<GoRouter> pumpRouter(WidgetTester tester, {_S? state, RouteTable table = const {}, String start = '/home'}) async {
    final s = state ?? (authKnown: true, signedIn: true, groupsKnown: true, currentGroupId: 'main');
    final router = buildRouter(table: table, refresh: ValueNotifier<int>(0), state: () => s, initialLocation: start);
    await tester.pumpWidget(I18nScope(i18n: I18n.instance, child: MaterialApp.router(routerConfig: router)));
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('a route with no screen shows its name and "coming in Pn"', (tester) async {
    await pumpRouter(tester, start: '/polls');
    expect(find.byKey(const ValueKey('placeholderName')), findsOneWidget);
    expect(find.text('polls'), findsWidgets);
    expect(find.text('coming in P2'), findsOneWidget);
  });

  testWidgets('placeholders carry the right package per route', (tester) async {
    final router = await pumpRouter(tester, start: '/live/s1');
    expect(find.text('coming in P3'), findsOneWidget);
    router.go('/tournament/s1');
    await tester.pumpAndSettle();
    expect(find.text('coming in P4'), findsOneWidget);
    router.go('/public');
    await tester.pumpAndSettle();
    expect(find.text('coming in P6'), findsOneWidget);
    router.go('/settings');
    await tester.pumpAndSettle();
    expect(find.text('coming in P1'), findsOneWidget);
    router.go('/stats');
    await tester.pumpAndSettle();
    expect(find.text('coming in P5'), findsOneWidget);
  });

  testWidgets('a registered screen replaces the placeholder and gets the path parameters', (tester) async {
    final table = <String, GsRouteBuilder>{
      Routes.sessionDetail: (context, state) => Text('SESSION ${state.pathParameters['id']} ${state.uri.queryParameters['tab']}'),
    };
    await pumpRouter(tester, table: table, start: '/session/abc?tab=bill');
    expect(find.text('SESSION abc bill'), findsOneWidget);
    expect(find.byKey(const ValueKey('placeholderName')), findsNothing);
  });

  testWidgets('the shell shows the 5 tabs and switching goes to that route', (tester) async {
    final router = await pumpRouter(tester, start: '/games');
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(pathOf(router), '/settings');
  });

  testWidgets('signed out ends on /auth; the full-screen live route has no shell', (tester) async {
    final router = await pumpRouter(tester, state: (authKnown: true, signedIn: false, groupsKnown: true, currentGroupId: null), start: '/home');
    expect(pathOf(router), '/auth');
    final r2 = await pumpRouter(tester, start: '/live/s1');
    expect(pathOf(r2), '/live/s1');
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('no group sends group pages to /groups', (tester) async {
    final router = await pumpRouter(tester, state: (authKnown: true, signedIn: true, groupsKnown: true, currentGroupId: null), start: '/polls');
    expect(pathOf(router), '/groups');
  });

  testWidgets('the splash is shown while the sign-in state is unknown', (tester) async {
    final router = await pumpRouter(tester, state: (authKnown: false, signedIn: false, groupsKnown: false, currentGroupId: null), start: '/home');
    expect(pathOf(router), '/splash');
  });

  test('activeTabOf follows js navOf', () {
    expect(specForLocation('/polls')!.tab, NavTab.games);
    expect(specForLocation('/matches-all')!.tab, NavTab.stats);
  });
}
