import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/bill/bill_service.dart';
import 'package:godsmash/features/bill/screens/session_create_screen.dart';
import 'package:godsmash/features/bill/screens/session_detail_screen.dart';
import 'package:godsmash/features/bill/screens/sessions_screen.dart';
import 'package:godsmash/features/bill/state/bill_providers.dart';
import 'package:material_ui/material_ui.dart';

import 'bill_service_test.dart' show FakeBackend, FakeReads, testEnv;
import 'helpers.dart';

export 'bill_service_test.dart' show FakeBackend, FakeReads;

UserDoc user(String id, String name, {bool manual = false}) => UserDoc(id, {'displayName': name, 'email': '$id@x.com', if (manual) 'manual': true, if (manual) 'groupId': 'g'});

class BillHarness {
  BillHarness({
    this.me = 'a',
    this.role = 'owner',
    List<SessionDoc>? sessions,
    List<PollDoc>? polls,
    List<UserDoc>? users,
    List<CourtDoc>? courts,
    List<ShuttlecockDoc>? brands,
    List<MatchDoc>? matches,
    this.currency = 'LAK',
  })  : sessions = sessions ?? [],
        polls = polls ?? [],
        users = users ?? [user('a', 'Ann'), user('b', 'Bob'), user('c', 'Cat'), user('d', 'Dan')],
        courts = courts ?? [CourtDoc('c1', {'name': 'Court One', 'groupId': 'g', 'price': 100000, 'location': 'Town'})],
        brands = brands ?? [],
        matches = matches ?? [];

  final String me;
  final String role;
  final String currency;
  final List<SessionDoc> sessions;
  final List<PollDoc> polls;
  final List<UserDoc> users;
  final List<CourtDoc> courts;
  final List<ShuttlecockDoc> brands;
  final List<MatchDoc> matches;
  final backend = FakeBackend();
  final reads = FakeReads();
  final List<String> visited = [];

  late final repos = GsRepos(env: testEnv, db: () => throw StateError('no database'), backend: backend);

  Future<void> pump(WidgetTester tester, Widget home, {String initial = '/', ThemeData? theme}) async {
    installTestI18n();
    final member = MemberDoc('g_$me', {'gid': 'g', 'uid': me, 'role': role, 'status': 'active'});
    final group = GroupDoc('g', {'name': 'G', 'currency': currency, 'minPlayers': 4});
    final members = [member, for (final u in users) if (u.id != me && !u.manual) MemberDoc('g_${u.id}', {'gid': 'g', 'uid': u.id, 'role': 'member', 'status': 'active'})];
    final router = GoRouter(initialLocation: initial, routes: [
      GoRoute(path: '/', builder: (c, s) => home),
      GoRoute(path: '/sessions', builder: (c, s) => const SessionsScreen()),
      GoRoute(path: '/session-create', builder: (c, s) => const SessionCreateScreen()),
      GoRoute(path: '/session/:id', builder: (c, s) => SessionDetailScreen(id: s.pathParameters['id']!, tab: s.uri.queryParameters['tab'], startEditing: s.uri.queryParameters['edit'] == '1')),
      GoRoute(path: '/payments', builder: (c, s) => const Scaffold(body: Text('payments page'))),
      GoRoute(path: '/poll-create', builder: (c, s) => const Scaffold(body: Text('poll create page'))),
      GoRoute(path: '/polls', builder: (c, s) => const Scaffold(body: Text('polls page'))),
    ]);
    router.routerDelegate.addListener(() => visited.add(router.routerDelegate.currentConfiguration.uri.toString()));
    await tester.pumpWidget(ProviderScope(
      overrides: [
        reposProvider.overrideWithValue(repos),
        billServiceProvider.overrideWithValue(BillService(repos: repos, reads: reads, env: 'test')),
        currentUidProvider.overrideWithValue(me),
        isSuperAdminProvider.overrideWithValue(false),
        currentGroupIdProvider.overrideWithValue('g'),
        currentGroupProvider.overrideWithValue(group),
        currentMemberProvider.overrideWithValue(member),
        myMembershipsProvider.overrideWith((ref) => Stream.value(members)),
        usersProvider.overrideWith((ref) => Stream.value(users)),
        groupMembersProvider('g').overrideWith((ref) => Stream.value(members)),
        groupSessionsProvider('g').overrideWith((ref) => Stream.value(sessions)),
        groupPollsProvider('g').overrideWith((ref) => Stream.value(polls)),
        groupMatchesProvider('g').overrideWith((ref) => Stream.value(matches)),
        groupCourtsProvider('g').overrideWith((ref) => Stream.value(courts)),
        groupShuttlecocksProvider('g').overrideWith((ref) => Stream.value(brands)),
        courtsProvider.overrideWith((ref) => Stream.value(const <CourtDoc>[])),
        hallOfFameProvider('g').overrideWith((ref) => Stream.value(const <HofDoc>[])),
        qrProvider.overrideWith((ref, uid) async => null),
        imageSourceProvider.overrideWith((ref, src) async => null),
        for (final s in sessions) sessionDocProvider(s.id).overrideWith((ref) => Stream.value(s)),
      ],
      child: MaterialApp.router(routerConfig: router, theme: theme, debugShowCheckedModeBanner: false),
    ));
    await tester.pumpAndSettle();
  }
}

@visibleForTesting
Future<void> setSize(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}
