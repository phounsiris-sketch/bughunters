// Pumps the real tournament screen / panel with the real theme (navy dark, mint light) at 390 x 844, dpr 2, for the look goldens.
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/tournament/controller.dart';
import 'package:godsmash/features/tournament/engine.dart';
import 'package:godsmash/features/tournament/store.dart';
import 'package:godsmash/features/tournament/tn_style.dart';
import 'package:godsmash/features/tournament/tournament_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screen_support.dart' show SessBox, sessProvider;
import 'support.dart';

export 'screen_support.dart' show sessProvider;

const names = ['Me', 'John', 'Ton', 'Mike', 'Al', 'Bo'];

Future<void> loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final l = FontLoader(family);
    for (final f in files) {
      l.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await l.load();
  }

  await load('Montserrat', ['Montserrat-Regular.ttf', 'Montserrat-Medium.ttf', 'Montserrat-SemiBold.ttf', 'Montserrat-Bold.ttf', 'Montserrat-ExtraBold.ttf']);
  await load('Noto Sans Lao', ['NotoSansLao-Regular.ttf', 'NotoSansLao-Bold.ttf']);
}

ThemeData themeFor(bool dark) => GsTheme.build(dark ? AppPalettes.navy : AppPalettes.mint, dark: dark);

/// A tournament that plays [games] games with a 21-15 win for the first side (and draws the pairs when the rotation is over and [draw])
J played(int n, {int games = 0, bool draw = false, int seed = 3, bool finish = false}) {
  draw = draw || finish;
  final t = tourNew(uids(n), seeded(seed));
  var k = 0;
  while (true) {
    final g = tourNext(t);
    if (g == null) break;
    if (!finish && k >= games) break;
    if (g['ph'] != 'rot' && t['drawn'] != true) break;
    tourApply(t, g, k == 0 ? 21 : 21, k == 0 ? 12 : (k == 1 ? 13 : 15));
    k++;
    if (tourRotDone(t) && t['drawn'] != true && draw) tourDraw(t, seeded(seed + 1));
  }
  if (draw && tourRotDone(t) && t['drawn'] != true) tourDraw(t, seeded(seed + 1));
  return t;
}

Future<ProviderContainer> pumpUi(WidgetTester tester, {required bool dark, int players = 4, J? tourney, bool canRun = true, String? act, Widget Function(Widget screen)? wrap}) async {
  tester.view.physicalSize = const Size(780, 1688);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  tnNow = () => DateTime(2026, 12, 5, 17, 28);
  addTearDown(() => tnNow = DateTime.now);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final fake = FakeStore();
  final users = {for (var i = 0; i < 6; i++) 'u$i': UserDoc('u$i', {'displayName': names[i]})};
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    currentGroupIdProvider.overrideWithValue('g1'),
    currentUidProvider.overrideWithValue(canRun ? 'u0' : 'u99'),
    usersByIdProvider.overrideWithValue(users),
    currentGroupProvider.overrideWithValue(GroupDoc('g1', {'name': 'Godsmash Club'})),
    canProvider.overrideWith((ref, perm) => canRun),
    sessionByIdProvider.overrideWith((ref, key) => ref.watch(sessProvider)),
    groupMatchesProvider.overrideWith((ref, gid) => Stream.value(<MatchDoc>[])),
    hallOfFameProvider.overrideWith((ref, gid) => Stream.value(<HofDoc>[])),
    tournamentStoreProvider.overrideWithValue(fake),
  ]);
  addTearDown(container.dispose);
  SessionDoc doc(J? t) => SessionDoc('S1', {...sessionMap(players: players, tourney: t), 'date': '2026-12-05', 'courtName': 'Sports Center', 'createdBy': canRun ? 'u0' : 'someone'}..remove('id'));
  container.read(sessProvider.notifier).set(doc(tourney));
  fake.onChange = (t) => container.read(sessProvider.notifier).set(doc(t));
  final screen = TournamentScreen(sessionId: 'S1', act: act);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(debugShowCheckedModeBanner: false, theme: themeFor(dark), home: wrap == null ? screen : wrap(screen)),
  ));
  await tester.pump();
  return container;
}
