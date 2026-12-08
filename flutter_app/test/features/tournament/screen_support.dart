// The tournament screen end to end with the real widgets (providers overridden, a fake store that feeds saves back like the
// Firestore stream does). Mirrors the screen assertions of tests/tournament.test.js section 8 and tournament-v249 section 11.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/tournament/engine.dart';
import 'package:godsmash/features/tournament/store.dart';
import 'package:godsmash/features/tournament/tournament_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

class SessBox extends Notifier<SessionDoc?> {
  @override
  SessionDoc? build() => null;
  void set(SessionDoc? s) => state = s;
}

final sessProvider = NotifierProvider<SessBox, SessionDoc?>(SessBox.new);

Future<ProviderContainer> pumpScreen(WidgetTester tester, {int players = 8, J? tourney, bool canRun = true, FakeStore? store, String? act}) async {
  tester.view.physicalSize = const Size(900, 9000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final fake = store ?? FakeStore();
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    currentGroupIdProvider.overrideWithValue('g1'),
    currentUidProvider.overrideWithValue(canRun ? 'u0' : 'u99'),
    usersByIdProvider.overrideWithValue(usersOf(players + 2)),
    currentGroupProvider.overrideWithValue(null),
    canProvider.overrideWith((ref, perm) => canRun),
    sessionByIdProvider.overrideWith((ref, key) => ref.watch(sessProvider)),
    groupMatchesProvider.overrideWith((ref, gid) => Stream.value(<MatchDoc>[])),
    hallOfFameProvider.overrideWith((ref, gid) => Stream.value(<HofDoc>[])),
    tournamentStoreProvider.overrideWithValue(fake),
  ]);
  addTearDown(container.dispose);
  SessionDoc doc(J? t) => SessionDoc('S1', {...sessionMap(players: players, tourney: t), 'createdBy': canRun ? 'u0' : 'someone'}..remove('id'));
  container.read(sessProvider.notifier).set(doc(tourney));
  fake.onChange = (t) => container.read(sessProvider.notifier).set(doc(t));
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(theme: ThemeData(extensions: [AppPalettes.navy]), home: TournamentScreen(sessionId: 'S1', act: act)),
  ));
  await tester.pump();
  return container;
}

int count(String text) => find.text(text).evaluate().length;

