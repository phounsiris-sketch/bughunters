import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart' show GsButton;
import 'package:godsmash/features/account/data/auth_api.dart';
import 'package:godsmash/features/account/fx/special_fx.dart';
import 'package:godsmash/features/account/logic/image_logic.dart';
import 'package:godsmash/features/account/logic/lock_logic.dart';
import 'package:godsmash/features/account/logic/user_stats.dart';
import 'package:godsmash/features/account/screens/auth_screens.dart';
import 'package:godsmash/features/account/screens/settings_screen.dart';
import 'package:godsmash/features/account/screens/splash_screen.dart';
import 'package:godsmash/features/account/state/lock_controller.dart';
import 'package:godsmash/features/account/widgets/level_widgets.dart';
import 'package:godsmash/features/account/theme/account_theme.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/write_guard_test.dart' show FakeBackend, reposFor, testEnv;

Map<String, String> _read(String n) => (jsonDecode(File('assets/i18n/$n.json').readAsStringSync()) as Map<String, dynamic>).map((k, v) => MapEntry(k, v as String));

class FakeAuthApi implements AuthApi {
  final List<String> calls = [];
  Object? failWith;
  @override
  Future<void> signIn(String e, String p) async {
    calls.add('signIn $e');
    if (failWith != null) throw failWith!;
  }

  @override
  Future<void> register(String e, String p) async => calls.add('register $e');
  @override
  Future<void> sendVerification() async => calls.add('verify');
  @override
  Future<void> sendPasswordReset(String e) async => calls.add('reset $e');
  @override
  Future<bool> reloadVerified() async => false;
  @override
  Future<void> signOut() async => calls.add('signOut');
}

class FakeDeviceAuth implements DeviceAuth {
  String? result;
  int asked = 0;
  @override
  Future<bool> available() async => true;
  @override
  Future<String?> authenticate(String reason) async {
    asked++;
    return result;
  }
}

Future<ProviderContainer> _scope(WidgetTester tester, Widget home, {FakeAuthApi? auth, FakeDeviceAuth? device, Map<String, Object> prefs = const {}}) async {
  tester.view.physicalSize = const Size(900, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(prefs);
  final sp = await SharedPreferences.getInstance();
  I18n(en: {..._read('en'), ..._read('fl_en')}, la: {..._read('la'), ..._read('fl_la')}, lang: 'en', prefs: sp).install();
  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(sp),
    i18nProvider.overrideWithValue(I18n.instance),
    appEnvProvider.overrideWithValue(testEnv),
    reposProvider.overrideWithValue(reposFor(testEnv, FakeBackend())),
    authUserProvider.overrideWith((ref) => Stream.value(null)),
    authApiProvider.overrideWithValue(auth ?? FakeAuthApi()),
    deviceAuthProvider.overrideWithValue(device ?? FakeDeviceAuth()),
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: I18nScope(i18n: I18n.instance, child: Consumer(builder: (c, ref, _) => MaterialApp(theme: themeFor(ref.watch(themeChoiceProvider)), home: home))),
  ));
  await tester.pump();
  return container;
}

void main() {
  group('auth screen', () {
    testWidgets('empty e-mail shows the toast and does not call the server', (tester) async {
      final auth = FakeAuthApi();
      await _scope(tester, const AuthScreen(), auth: auth);
      await tester.tap(find.text('Sign in').last);
      await tester.pump();
      expect(find.text('Enter your email'), findsOneWidget);
      expect(auth.calls, isEmpty);
    });

    testWidgets('sign in sends the trimmed e-mail', (tester) async {
      final auth = FakeAuthApi();
      await _scope(tester, const AuthScreen(), auth: auth);
      await tester.enterText(find.byKey(const ValueKey('authEmail')), '  a@b.co ');
      await tester.enterText(find.byKey(const ValueKey('authPassword')), 'secret1');
      await tester.tap(find.widgetWithText(GsButton, 'Sign in'));
      await tester.pump();
      expect(auth.calls, ['signIn a@b.co']);
    });

    testWidgets('wrong login shows the translated error', (tester) async {
      final auth = FakeAuthApi()..failWith = AuthFailure('invalid-credential', 'x');
      await _scope(tester, const AuthScreen(), auth: auth);
      await tester.enterText(find.byKey(const ValueKey('authEmail')), 'a@b.co');
      await tester.enterText(find.byKey(const ValueKey('authPassword')), 'secret1');
      await tester.tap(find.widgetWithText(GsButton, 'Sign in'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Wrong email or password'), findsOneWidget);
    });

    testWidgets('forgot password asks for an e-mail first, then starts a 60 s cooldown', (tester) async {
      final auth = FakeAuthApi();
      final c = await _scope(tester, const AuthScreen(), auth: auth);
      await tester.tap(find.byKey(const ValueKey('forgotLink')));
      await tester.pump();
      expect(find.text('Enter your email first, then tap Forgot password'), findsOneWidget);
      expect(auth.calls, isEmpty);
      await tester.enterText(find.byKey(const ValueKey('authEmail')), 'a@b.co');
      await tester.pump(const Duration(seconds: 4));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.byKey(const ValueKey('forgotLink')));
      await tester.pump();
      await tester.pump();
      expect(auth.calls, ['reset a@b.co']);
      expect(find.textContaining('Forgot password? ('), findsOneWidget);
      expect(c.read(sharedPrefsProvider).getInt('godsmash_mail_reset'), isNotNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('register shows name, phone and confirm fields and checks them', (tester) async {
      final auth = FakeAuthApi();
      await _scope(tester, const AuthScreen(), auth: auth);
      await tester.tap(find.text('Register').first);
      await tester.pump();
      expect(find.text('Confirm password'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('authEmail')), 'a@b.co');
      await tester.enterText(find.byKey(const ValueKey('authPassword')), 'secret1');
      await tester.tap(find.widgetWithText(GsButton, 'Create account'));
      await tester.pump();
      expect(find.text('Display Name'), findsWidgets); // the name is missing: the toast says so
      expect(auth.calls, isEmpty);
    });
  });

  group('verify screen', () {
    testWidgets('shows the e-mail and resend works once', (tester) async {
      final auth = FakeAuthApi();
      await _scope(tester, const VerifyScreen(email: 'x@y.zz'), auth: auth);
      expect(find.byKey(const ValueKey('verifyEmail')), findsOneWidget);
      expect(find.text('x@y.zz'), findsOneWidget);
      await tester.tap(find.widgetWithText(GsButton, 'Resend email'));
      await tester.pump();
      await tester.pump();
      expect(auth.calls, ['verify']);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('settings: language and theme', () {
    testWidgets('language switch changes the saved language', (tester) async {
      final c = await _scope(tester, const SettingsScreen());
      await tester.tap(find.text('ລາວ'));
      await tester.pump();
      expect(c.read(i18nProvider).lang, 'la');
      expect(c.read(sharedPrefsProvider).getString('lang'), 'la');
    });

    testWidgets('picking a palette, light mode and a special theme (rules of js setPalette / setSpecial)', (tester) async {
      final c = await _scope(tester, const SettingsScreen());
      expect(c.read(themeChoiceProvider).palette, 'navy');
      await tester.tap(find.byKey(const ValueKey('pal_violet')));
      await tester.pump();
      expect(c.read(themeChoiceProvider).palette, 'violet');
      expect(c.read(sharedPrefsProvider).getString('palette'), 'violet');
      // a special forces dark and is saved
      await tester.tap(find.byKey(const ValueKey('pal_sp_halloween')));
      await tester.pump();
      expect(c.read(themeChoiceProvider).special, 'halloween');
      expect(c.read(themeChoiceProvider).dark, true);
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(find.byType(SettingsScreen))).extension<AppTokens>(), AppPalettes.spHalloween);
      // a palette tap turns the special off again
      await tester.tap(find.byKey(const ValueKey('pal_court')));
      await tester.pump();
      expect(c.read(themeChoiceProvider).special, '');
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(find.byType(SettingsScreen))).extension<AppTokens>(), AppPalettes.court);
      // light mode shows the light palettes
      await tester.tap(find.text('Light'));
      await tester.pump();
      expect(c.read(themeChoiceProvider).dark, false);
      expect(find.byKey(const ValueKey('pal_sunrise')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pal_sunrise')));
      await tester.pump();
      expect(c.read(themeChoiceProvider).paletteLight, 'sunrise');
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(find.byType(SettingsScreen))).extension<AppTokens>(), AppPalettes.sunrise);
    });

    testWidgets('icon style is saved', (tester) async {
      final c = await _scope(tester, const SettingsScreen());
      await tester.tap(find.text('Icon style'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('look_clay')));
      await tester.pumpAndSettle();
      expect(c.read(sharedPrefsProvider).getString('iconStyle'), 'clay');
    });
  });

  group('theme builder', () {
    test('palette tokens reach the ThemeData; a special is dark with a transparent scaffold', () {
      final navy = themeFor(const ThemeChoice());
      expect(navy.extension<AppTokens>(), AppPalettes.navy);
      expect(navy.brightness, Brightness.dark);
      expect(navy.scaffoldBackgroundColor, AppPalettes.navy.bg);
      final mint = themeFor(const ThemeChoice(dark: false));
      expect(mint.extension<AppTokens>(), AppPalettes.mint);
      expect(mint.brightness, Brightness.light);
      final sp = themeFor(const ThemeChoice(special: 'cny'));
      expect(sp.extension<AppTokens>(), AppPalettes.spCny);
      expect(sp.scaffoldBackgroundColor, Colors.transparent);
      // light mode ignores a special (a special is dark only)
      expect(themeFor(const ThemeChoice(dark: false, special: 'cny')).extension<AppTokens>(), AppPalettes.mint);
      expect(headerColorFor(const ThemeChoice(special: 'cny')), const Color(0xFF4A0A0A));
      expect(headerColorFor(const ThemeChoice()), AppPalettes.navy.primary);
    });

    test('settings helpers', () {
      expect(paletteNameKey('midnight'), 'palMidnight');
      expect(normIconLook('solar'), '3d'); // core gsIconLook: unset / old value = the web default
      expect(normIconLook(null), '3d');
      expect(normIconLook('classic'), 'classic');
      expect(normIconLook('glass'), 'glass');
      expect(iconLookAnimates('3d'), true);
      expect(iconLookAnimates('clay'), false);
    });

    test('special theme windows (js SPECIALS date windows)', () {
      expect(Specials.byId('halloween')!.inWindow(DateTime(2026, 10, 25)), true);
      expect(Specials.byId('halloween')!.inWindow(DateTime(2026, 12, 1)), false);
      expect(Specials.byId('valentine')!.inWindow(DateTime(2027, 2, 14)), true);
      expect(Specials.byId('orbs')!.inWindow(DateTime(2027, 6, 1)), true, reason: 'no window = always');
    });
  });

  group('special theme effects', () {
    test('every effect paints at several times without error', () {
      for (final sp in Specials.all) {
        for (final t in [0.0, 1.3, 7.9, 60.0]) {
          final rec = ui.PictureRecorder();
          final canvas = ui.Canvas(rec);
          SpecialFxPainter(effect: sp.effect, t: t, top: 56).paint(canvas, const Size(390, 800));
          rec.endRecording().dispose();
        }
      }
      expect(Specials.all.map((s) => s.effect).toSet(), {'bats', 'lanterns', 'orbs', 'waves', 'butterflies', 'sky', 'hearts', 'curse'});
    });

    test('frnd is deterministic and in 0..1', () {
      expect(frnd(3), frnd(3));
      for (var i = 0; i < 50; i++) {
        expect(frnd(i), inInclusiveRange(0, 1));
      }
    });

    testWidgets('the layer shows the backdrop and animates, and stops for reduced motion', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: SpecialFxLayer(special: 'doraemon', child: SizedBox.expand())));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(CustomPaint), findsWidgets);
      await tester.pumpWidget(const MediaQuery(data: MediaQueryData(disableAnimations: true), child: MaterialApp(home: SpecialFxLayer(special: 'doraemon', child: SizedBox.expand()))));
      await tester.pump();
      await tester.pumpWidget(const MaterialApp(home: SpecialFxLayer(special: '', child: Text('plain'))));
      expect(find.text('plain'), findsOneWidget);
    });
  });

  group('app lock controller', () {
    test('enable, due after the time away, unlock, fail counter and reset', () async {
      SharedPreferences.setMockInitialValues({});
      final sp = await SharedPreferences.getInstance();
      final dev = FakeDeviceAuth();
      final c = ProviderContainer(overrides: [sharedPrefsProvider.overrideWithValue(sp), deviceAuthProvider.overrideWithValue(dev)]);
      addTearDown(c.dispose);
      final ctl = c.read(lockControllerProvider.notifier);
      expect(c.read(lockControllerProvider).locked, false);
      dev.result = 'cancelled';
      expect(await ctl.enable('u1', 'x'), 'cancelled');
      expect(sp.getString(lockPrefKey), isNull, reason: 'nothing is saved when the check fails');
      dev.result = null;
      expect(await ctl.enable('u1', 'x'), isNull);
      expect(LockConfig.parse(sp.getString(lockPrefKey))!.after, 5);
      // away 6 minutes -> locks
      final t0 = DateTime(2026, 12, 8, 10);
      ctl.onHidden(t0);
      ctl.onResumed(t0.add(const Duration(minutes: 3)), 'u1');
      expect(c.read(lockControllerProvider).locked, false);
      ctl.onResumed(t0.add(const Duration(minutes: 6)), 'u1');
      expect(c.read(lockControllerProvider).locked, true);
      dev.result = 'failed';
      await ctl.unlock('x');
      await ctl.unlock('x');
      expect(c.read(lockControllerProvider).fails, 2);
      expect(c.read(lockControllerProvider).locked, true);
      dev.result = null;
      await ctl.unlock('x');
      expect(c.read(lockControllerProvider).locked, false);
      await ctl.setAfter(30);
      expect(c.read(lockControllerProvider).config!.after, 30);
      await ctl.setAfter(7);
      expect(c.read(lockControllerProvider).config!.after, 30);
      // another person signs in: the old lock goes
      ctl.onAuth('someone-else');
      expect(sp.getString(lockPrefKey), isNull);
      expect(c.read(lockControllerProvider).config, isNull);
    });

    test('cold start with a stored lock starts locked', () async {
      SharedPreferences.setMockInitialValues({lockPrefKey: const LockConfig(uid: 'u1', after: 0).toRaw()});
      final sp = await SharedPreferences.getInstance();
      final c = ProviderContainer(overrides: [sharedPrefsProvider.overrideWithValue(sp)]);
      addTearDown(c.dispose);
      expect(c.read(lockControllerProvider).locked, true);
    });
  });

  group('images', () {
    Uint8List sample(int w, int h, {bool alpha = false}) {
      final i = img.Image(width: w, height: h, numChannels: alpha ? 4 : 3);
      img.fill(i, color: alpha ? img.ColorRgba8(255, 0, 0, 100) : img.ColorRgb8(10, 120, 200));
      return Uint8List.fromList(img.encodePng(i));
    }

    test('resize keeps the aspect ratio and limits the longest side', () {
      final url = resizeToDataUrl(sample(2000, 1000), 500);
      expect(url, startsWith('data:image/jpeg;base64,'));
      final out = img.decodeJpg(bytesFromDataUrl(url)!)!;
      expect(out.width, 500);
      expect(out.height, 250);
      final small = img.decodeJpg(bytesFromDataUrl(resizeToDataUrl(sample(100, 80), 500))!)!;
      expect(small.width, 100, reason: 'never enlarged');
      expect(url.length, lessThan(maxDataUrlChars));
    });

    test('avatar is a centre-cropped 256 square', () {
      final out = img.decodeJpg(bytesFromDataUrl(avatarToDataUrl(sample(800, 400)))!)!;
      expect(out.width, 256);
      expect(out.height, 256);
    });

    test('alpha is flattened on white, bad input throws', () {
      final out = img.decodeJpg(bytesFromDataUrl(resizeToDataUrl(sample(40, 40, alpha: true), 40))!)!;
      final px = out.getPixel(5, 5);
      expect(px.r, greaterThan(200));
      expect(px.g, greaterThan(100));
      expect(() => resizeToDataUrl(Uint8List.fromList([1, 2, 3]), 100), throwsFormatException);
    });

    test('data URL helpers', () {
      expect(bytesFromDataUrl('img:abc'), isNull);
      expect(bytesFromDataUrl('data:image/png;base64,@@@'), isNull);
      expect(isImgRef('img:abc'), true);
      expect(isImgRef('data:image'), false);
      expect(bytesFromDataUrl(toDataUrl(Uint8List.fromList([1, 2, 3]))), [1, 2, 3]);
    });
  });

  group('user stats and formats', () {
    test('fmtShortNum (js fmtShort number part)', () {
      expect(fmtShortNum(0), '0');
      expect(fmtShortNum(950), '950');
      expect(fmtShortNum(1500), '1.5K');
      expect(fmtShortNum(120000), '120K');
      expect(fmtShortNum(999950), '1M');
      expect(fmtShortNum(1250000), '1.25M');
      expect(fmtShortNum(2500000000), '2.5B');
    });

    test('timeAgo', () {
      String tr(String k) => {'justNow': 'now', 'minAgo': 'min ago', 'hAgo': 'h ago', 'dAgo': 'd ago'}[k]!;
      final now = DateTime(2026, 12, 8, 12);
      int ago(Duration d) => now.subtract(d).millisecondsSinceEpoch;
      expect(timeAgo(ago(const Duration(seconds: 20)), now, tr), 'now');
      expect(timeAgo(ago(const Duration(minutes: 5)), now, tr), '5 min ago');
      expect(timeAgo(ago(const Duration(hours: 3)), now, tr), '3 h ago');
      expect(timeAgo(ago(const Duration(days: 2)), now, tr), '2 d ago');
      expect(timeAgo(null, now, tr), '');
    });

    test('userStats counts sessions, dinners, votes and show-up', () {
      final sessions = [
        SessionDoc('s1', {'players': ['u', 'v'], 'dinner': {'diners': ['u']}}),
        SessionDoc('s2', {'players': ['v']}),
        SessionDoc('s3', {'players': ['u']}),
      ];
      final polls = [
        PollDoc('p1', {'responses': {'u': 0}, 'createdBy': 'u'}),
        PollDoc('p2', {'responses': {'u': 1}}),
        PollDoc('p3', {'responses': {'u': 0}}),
      ];
      final st = userStats('u', sessions, polls);
      expect(st.played, 2);
      expect(st.dinners, 1);
      expect(st.joinVotes, 2);
      expect(st.created, 1);
      expect(st.showUpText, '100%');
      expect(const UserStats().showUpText, '—');
    });
  });

  testWidgets('level picker: tap selects, tap again clears, hint shows the name', (tester) async {
    Level? picked = Level.s;
    await _scope(tester, Scaffold(body: StatefulBuilder(builder: (c, set) => LevelPicker(selected: picked, onChanged: (l) => set(() => picked = l)))));
    expect(find.textContaining(I18n.instance.t('lvName_S')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('level_P')));
    await tester.pump();
    expect(picked, Level.p);
    await tester.tap(find.byKey(const ValueKey('level_P')));
    await tester.pump();
    expect(picked, isNull);
    expect(find.text('B&A'), findsOneWidget);
    expect(find.text('C'), findsOneWidget);
  });

  group('opening splash', () {
    test('palette follows the theme choice like js pickPal', () {
      expect(splashPaletteFor(const ThemeChoice()).hot, [20, 184, 166]);
      expect(splashPaletteFor(const ThemeChoice(special: 'cny')).deep, [22, 3, 3]);
      expect(splashPaletteFor(const ThemeChoice(dark: false)).hot, [13, 148, 136]);
      expect(splashPaletteFor(const ThemeChoice(dark: false, special: 'cny')).hot, [13, 148, 136], reason: 'light ignores a special');
      expect(splashPalettes.keys.toSet(), {...AppPalettes.darkIds, ...AppPalettes.lightIds, ...Specials.all.map((s) => s.id)});
    });

    testWidgets('plays, then calls onDone once; a tap skips', (tester) async {
      var n = 0;
      await _scope(tester, OpeningSplash(onDone: () => n++));
      await tester.pump(const Duration(milliseconds: 500));
      expect(n, 0);
      await tester.pump(const Duration(seconds: 3));
      expect(n, 1);
      var m = 0;
      await tester.pumpWidget(const SizedBox());
      await _scope(tester, OpeningSplash(onDone: () => m++));
      await tester.tap(find.byType(OpeningSplash));
      await tester.pump();
      expect(m, 1);
      await tester.pump(const Duration(seconds: 3));
      expect(m, 1);
    });
  });
}
