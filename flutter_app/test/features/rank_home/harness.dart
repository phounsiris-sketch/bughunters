import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/rank_home/_contracts.dart';
import 'package:godsmash/features/rank_home/routes.dart' as rank_home;
import 'package:godsmash/features/rank_home/state/providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 2026-10-18 10:00 Bangkok (03:00 UTC). The web fixtures use the same "today".
final int testNow = DateTime.utc(2026, 10, 18, 3).millisecondsSinceEpoch;

Map<String, String> _json(String f) => (jsonDecode(File('assets/i18n/$f').readAsStringSync()) as Map<String, dynamic>).map((k, v) => MapEntry(k, v.toString()));

I18n testI18n({String lang = 'en'}) {
  final i = I18n(en: {..._json('en.json'), ..._json('fl_en.json')}, la: {..._json('la.json'), ..._json('fl_la.json')}, lang: lang);
  i.install();
  return i;
}

MatchDoc match(String id, String date, List<String> a, List<String> b, bool aWins, {String sessionId = '', int createdAt = 0, List<Map<String, int>>? games}) => MatchDoc.fromMap(id, {
      'groupId': 'g',
      'date': date,
      'teamA': a,
      'teamB': b,
      'sessionId': sessionId,
      'minutes': 20,
      'createdAt': createdAt == 0 ? testNow - 86400000 : createdAt,
      'games': games ?? [aWins ? {'a': 21, 'b': 10} : {'a': 10, 'b': 21}],
    });

class Seed {
  const Seed({this.matches = const [], this.sessions = const [], this.polls = const [], this.users = const {}, this.members = const [], this.boards = const [], this.invites = const [], this.role = 'member', this.perms = const {}, this.groupsOn = true, this.pushState = 'on', this.prefs = const {}, this.now, this.groupName = 'Test Group'});
  final List<MatchDoc> matches;
  final List<SessionDoc> sessions;
  final List<PollDoc> polls;
  final Map<String, String> users; // uid -> display name
  final List<MemberDoc> members;
  final List<LiveBoardDoc> boards;
  final List<InviteDoc> invites;
  final String role;
  final Map<String, dynamic> perms;
  final bool groupsOn;
  final String pushState;
  final Map<String, Object> prefs;
  final int? now;
  final String groupName;
}

/// Everything the screens read, as overrides: no Firebase.
Future<List<dynamic>> seedOverrides(Seed s) async {
  SharedPreferences.setMockInitialValues(s.prefs);
  final prefs = await SharedPreferences.getInstance();
  final users = [for (final e in s.users.entries) UserDoc.fromMap(e.key, {'displayName': e.value})];
  final member = MemberDoc.fromMap('g_me', {'gid': 'g', 'uid': 'me', 'status': 'active', 'role': s.role, 'perms': s.perms});
  final group = GroupDoc.fromMap('g', {'name': s.groupName, 'maxPoints': 30});
  return [
    sharedPrefsProvider.overrideWithValue(prefs),
    currentUidProvider.overrideWithValue('me'),
    currentGroupIdProvider.overrideWithValue('g'),
    currentGroupProvider.overrideWithValue(group),
    currentMemberProvider.overrideWithValue(member),
    myMembershipsProvider.overrideWith((ref) => Stream.value([member])),
    myGroupsProvider.overrideWith((ref) async => [group]),
    groupsOnProvider.overrideWithValue(s.groupsOn),
    nowFnProvider.overrideWithValue(() => s.now ?? testNow),
    minuteTickProvider.overrideWith((ref) => const Stream<int>.empty()),
    usersProvider.overrideWith((ref) => Stream.value(users)),
    groupMatchesProvider('g').overrideWith((ref) => Stream.value(s.matches)),
    groupSessionsProvider('g').overrideWith((ref) => Stream.value(s.sessions)),
    groupPollsProvider('g').overrideWith((ref) => Stream.value(s.polls)),
    groupMembersProvider('g').overrideWith((ref) => Stream.value([member, ...s.members])),
    groupLiveBoardsProvider('g').overrideWith((ref) => Stream.value(s.boards)),
    invitesInProvider.overrideWith((ref) => Stream.value(s.invites)),
    pushLatestProvider.overrideWith((ref) async => 0),
    pushLogProvider.overrideWith((ref) async => <PushLogDoc>[]),
    pushStateProvider.overrideWithValue(s.pushState),
  ];
}

/// Pumps [home] at `/home` inside a router with the P5 routes and the P5 shell
Future<GoRouter> pumpApp(WidgetTester tester, Seed seed, {String initial = '/home', bool shell = true, ThemeData? theme, Size size = const Size(480, 1800), double dpr = 1, List<dynamic> extra = const []}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = dpr;
  addTearDown(tester.view.reset);
  final i18n = testI18n();
  final overrides = await seedOverrides(seed);
  final table = rank_home.routes();
  GoRoute r(String name, String path) => GoRoute(name: name, path: path, builder: (c, st) => table[name] != null ? table[name]!(c, st) : Scaffold(body: Text('page:$name', key: ValueKey('stub-$name'))));
  final router = GoRouter(initialLocation: initial, routes: [
    ShellRoute(
      builder: (c, st, child) => shell ? rank_home.AppShell(location: st.uri.path, child: child) : child,
      routes: [for (final s in routeSpecs.where((s) => s.shell)) r(s.name, s.path)],
    ),
    for (final s in routeSpecs.where((s) => !s.shell)) r(s.name, s.path),
  ]);
  await tester.pumpWidget(ProviderScope(overrides: [...overrides, ...extra].cast(), child: I18nScope(i18n: i18n, child: MaterialApp.router(debugShowCheckedModeBanner: false, theme: theme, routerConfig: router))));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  return router;
}
