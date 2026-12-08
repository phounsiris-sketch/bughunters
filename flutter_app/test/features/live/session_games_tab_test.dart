import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/live/ui/session_games_tab.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_fakes.dart';

class RecBackend implements WriteBackend {
  final ops = <WriteOp>[];
  @override
  String newId(String collectionPath) => 'new1';
  @override
  Future<void> commit(List<WriteOp> o) async => ops.addAll(o);
  @override
  Future<bool> createIfAbsent(String path, Map<String, dynamic> data) async => true;
}

Future<RecBackend> pumpTab(WidgetTester tester, {List<MatchDoc> matches = const [], String role = 'member'}) async {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final backend = RecBackend();
  final env = AppEnv.parse(envName: 'test', testApiKey: 'k', testAppId: 'a', testSenderId: 's');
  final repos = GsRepos(env: env, db: () => throw StateError('no db'), backend: backend);
  final session = SessionDoc('s1', {'groupId': 'g1', 'date': '2026-12-07', 'players': ['me', 'a', 'b', 'c'], 'mode': 'competition', 'gameType': 'md', 'createdBy': 'me'});
  final users = {for (final e in names.entries) e.key: UserDoc(e.key, {'displayName': e.value})};
  await tester.pumpWidget(ProviderScope(
    overrides: [
      reposProvider.overrideWithValue(repos),
      currentGroupIdProvider.overrideWithValue('g1'),
      currentUidProvider.overrideWithValue('me'),
      isSuperAdminProvider.overrideWithValue(false),
      currentGroupProvider.overrideWithValue(null),
      currentMemberProvider.overrideWithValue(MemberDoc('g1_me', {'gid': 'g1', 'uid': 'me', 'role': role, 'status': 'active'})),
      usersByIdProvider.overrideWithValue(users),
      sessionByIdProvider((gid: 'g1', id: 's1')).overrideWithValue(session),
      groupMatchesProvider('g1').overrideWithValue(AsyncData(matches)),
    ],
    child: MaterialApp(home: Scaffold(body: SingleChildScrollView(child: SessionGamesTab('s1')))),
  ));
  await tester.pump();
  return backend;
}

void main() {
  setUpAll(installEnglish);

  testWidgets('empty list, Live score and Add score buttons for a player; the form opens on Add score', (tester) async {
    await pumpTab(tester);
    expect(find.byKey(const ValueKey('liveLaunch')), findsOneWidget);
    expect(find.text('Played a match? Add it — pick the pairs and who won.'), findsOneWidget);
    expect(find.byKey(const ValueKey('gfSave')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('addScoreBtn')));
    await tester.pump();
    expect(find.byKey(const ValueKey('gfSave')), findsOneWidget);
  });

  testWidgets('fill the form: validation messages, then one new match with the web fields', (tester) async {
    final b = await pumpTab(tester);
    await tester.tap(find.byKey(const ValueKey('addScoreBtn')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('gfSave')));
    await tester.pump();
    expect(find.textContaining('Pick 2 player'), findsOneWidget, reason: 'toast says pick teams');
    expect(b.ops, isEmpty);
    await tester.tap(find.byKey(const ValueKey('gfAa')));
    await tester.tap(find.byKey(const ValueKey('gfAb')));
    await tester.tap(find.byKey(const ValueKey('gfBc')));
    await tester.tap(find.byKey(const ValueKey('gfBme')));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('gfScorea')), '21');
    await tester.enterText(find.byKey(const ValueKey('gfScoreb')), '25');
    await tester.pump();
    expect(find.byKey(const ValueKey('gfBad')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('gfPlusb')));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('gfScoreb')), '17');
    await tester.pump();
    expect(find.byKey(const ValueKey('gfOk')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('gfSave')));
    await tester.pumpAndSettle();
    expect(b.ops.length, 1);
    final op = b.ops.single as SetOp;
    expect(op.path, 'matches/new1');
    expect(op.data['games'], [
      {'a': 21, 'b': 17}
    ]);
    expect(op.data['teamA'], ['a', 'b']);
    expect(op.data['groupId'], 'g1');
    expect(op.data['sessionId'], 's1');
    expect(op.data['createdBy'], 'me');
    expect(op.data['confirmed'], false);
    expect(op.data.containsKey('live'), isFalse, reason: 'typed games are not "live"');
    // ready for the next game: empty score
    expect(tester.widget<TextField>(find.byKey(const ValueKey('gfScorea'))).controller!.text, '');
  });

  testWidgets('list: newest first, summary, live matches say who counted, only my own can be edited', (tester) async {
    final ms = [
      MatchDoc('m1', {'groupId': 'g1', 'sessionId': 's1', 'type': 'md', 'teamA': ['a', 'b'], 'teamB': ['c', 'd'], 'games': [{'a': 21, 'b': 10}], 'createdBy': 'me', 'createdAt': 1000, 'live': true, 'minutes': 20}),
      MatchDoc('m2', {'groupId': 'g1', 'sessionId': 's1', 'type': 'md', 'teamA': ['a', 'c'], 'teamB': ['b', 'd'], 'games': [{'a': 18, 'b': 21}], 'createdBy': 'a', 'createdAt': 2000}),
      MatchDoc('mx', {'groupId': 'g1', 'sessionId': 'other', 'type': 'md', 'teamA': ['a'], 'teamB': ['b'], 'games': [{'a': 1, 'b': 2}], 'createdBy': 'a', 'createdAt': 3000}),
    ];
    await pumpTab(tester, matches: ms);
    expect(find.byKey(const ValueKey('matchm1')), findsOneWidget);
    expect(find.byKey(const ValueKey('matchmx')), findsNothing);
    expect(tester.getTopLeft(find.byKey(const ValueKey('matchm2'))).dy, lessThan(tester.getTopLeft(find.byKey(const ValueKey('matchm1'))).dy));
    expect(find.text('Matches (2)'), findsOneWidget);
    expect(find.textContaining('Score counted by Me'), findsOneWidget);
    expect(find.byKey(const ValueKey('editm1')), findsOneWidget);
    expect(find.byKey(const ValueKey('editm2')), findsNothing, reason: 'recorded by someone else');
    expect(find.text('20 min', skipOffstage: false), findsNothing);
    expect(find.textContaining('20 min'), findsOneWidget);
  });

  testWidgets('admin can edit any match; edit fills the form and saves an update with updatedBy', (tester) async {
    final ms = [MatchDoc('m2', {'groupId': 'g1', 'sessionId': 's1', 'type': 'md', 'teamA': ['a', 'c'], 'teamB': ['b', 'd'], 'games': [{'a': 18, 'b': 21}], 'createdBy': 'a', 'createdAt': 2000})];
    final b = await pumpTab(tester, matches: ms, role: 'admin');
    await tester.tap(find.byKey(const ValueKey('editm2')));
    await tester.pump();
    expect(tester.widget<TextField>(find.byKey(const ValueKey('gfScorea'))).controller!.text, '18');
    await tester.enterText(find.byKey(const ValueKey('gfScorea')), '19');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('gfSave')));
    await tester.pumpAndSettle();
    final op = b.ops.single as UpdateOp;
    expect(op.path, 'matches/m2');
    expect(op.fields['games'], [
      {'a': 19, 'b': 21}
    ]);
    expect(op.fields['updatedBy'], 'me');
    expect(op.fields.containsKey('createdBy'), isFalse);
  });

  testWidgets('a match with several games cannot be edited here', (tester) async {
    final ms = [MatchDoc('m3', {'groupId': 'g1', 'sessionId': 's1', 'type': 'md', 'teamA': ['a', 'c'], 'teamB': ['b', 'd'], 'games': [{'a': 21, 'b': 1}, {'a': 21, 'b': 2}], 'createdBy': 'me', 'createdAt': 2000})];
    await pumpTab(tester, matches: ms);
    await tester.tap(find.byKey(const ValueKey('editm3')));
    await tester.pump();
    expect(find.textContaining('several matches'), findsOneWidget);
    expect(find.byKey(const ValueKey('gfSave')), findsNothing);
  });
}
