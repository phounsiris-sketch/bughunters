// Renders account screens at 390 x 844 dpr 2 (light = mint, dark = navy) so they can be compared with the web
// screenshots. Goldens are compared on macOS only (font rasterising differs per OS); elsewhere it only renders.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/theme/gs_theme.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:godsmash/features/account/data/auth_api.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/write_guard_test.dart' show FakeBackend, reposFor, testEnv;

Map<String, String> _read(String n) => (jsonDecode(File('assets/i18n/$n.json').readAsStringSync()) as Map<String, dynamic>).map((k, v) => MapEntry(k, v as String));

class GoldenAuth implements AuthApi {
  @override
  Future<void> signIn(String e, String p) async {}
  @override
  Future<void> register(String e, String p) async {}
  @override
  Future<void> sendVerification() async {}
  @override
  Future<void> sendPasswordReset(String e) async {}
  @override
  Future<bool> reloadVerified() async => false;
  @override
  Future<void> signOut() async {}
}

Future<void> loadGoldenFonts() async {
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

/// [shell] true draws the gradient header the real shell draws above shell pages (title "Godsmash", back button)
Future<void> goldenShot(
  WidgetTester tester,
  String name,
  Widget screen, {
  required bool dark,
  bool shell = false,
  bool back = false,
  String lang = 'en',
  List<Override> overrides = const [],
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  tester.view.devicePixelRatio = 2;
  addTearDown(() => tester.binding.setSurfaceSize(null));
  SharedPreferences.setMockInitialValues({});
  final sp = await SharedPreferences.getInstance();
  I18n(en: {..._read('en'), ..._read('fl_en')}, la: {..._read('la'), ..._read('fl_la')}, lang: lang, prefs: sp).install();
  final theme = GsTheme.fromChoice(ThemeChoice(dark: dark));
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(sp),
    i18nProvider.overrideWithValue(I18n.instance),
    appEnvProvider.overrideWithValue(testEnv),
    reposProvider.overrideWithValue(reposFor(testEnv, FakeBackend())),
    authUserProvider.overrideWith((ref) => Stream.value(null)),
    authApiProvider.overrideWithValue(GoldenAuth()),
    ...overrides,
  ]);
  addTearDown(container.dispose);
  await tester.runAsync(() async {
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: I18nScope(
        i18n: I18n.instance,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          home: shell
              ? Scaffold(appBar: GsAppBar(title: 'Godsmash', showBack: back), body: screen)
              : screen,
        ),
      ),
    ));
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump();
  expect(tester.takeException(), isNull);
  if (Platform.isMacOS) {
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/${name}_${dark ? 'dark' : 'light'}.png'));
  }
}
