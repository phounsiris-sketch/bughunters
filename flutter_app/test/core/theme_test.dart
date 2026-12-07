import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/state/prefs.dart';
import 'package:godsmash/core/theme/app_palettes.dart';
import 'package:godsmash/core/theme/app_tokens.dart';
import 'package:godsmash/core/theme/live_colors.dart';
import 'package:godsmash/core/theme/specials.dart';
import 'package:godsmash/core/theme/theme_choice.dart';
import 'package:godsmash/core/theme/type_scale.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('10 palettes: 5 dark and 5 light, ids as the web', () {
    expect(AppPalettes.darkIds, ['navy', 'violet', 'court', 'clean', 'midnight']);
    expect(AppPalettes.lightIds, ['mint', 'lilac', 'sky', 'paper', 'sunrise']);
    for (final id in [...AppPalettes.darkIds, ...AppPalettes.lightIds]) {
      expect(AppPalettes.byId(id), isNotNull, reason: id);
    }
    expect(AppPalettes.byId('nope'), isNull);
  });

  test('palette colours match styles.css', () {
    // :root (navy)
    expect(AppPalettes.navy.bg, const Color(0xFF060D1A));
    expect(AppPalettes.navy.card, const Color(0xFF18304F));
    expect(AppPalettes.navy.primary, const Color(0xFF0F766E));
    expect(AppPalettes.navy.accent, const Color(0xFF4ADE80));
    expect(AppPalettes.navy.text, const Color(0xFFEDF2F8));
    // body[data-palette=violet]
    expect(AppPalettes.violet.bg, const Color(0xFF110E1A));
    expect(AppPalettes.violet.primary, const Color(0xFF7C4DFF));
    expect(AppPalettes.violet.accent, const Color(0xFF5EEAD4));
    // body[data-palette=court]
    expect(AppPalettes.court.card, const Color(0xFF14233D));
    expect(AppPalettes.court.primary, const Color(0xFF1D5FD1));
    // clean + midnight
    expect(AppPalettes.clean.bg, const Color(0xFF121212));
    expect(AppPalettes.midnight.primary, const Color(0xFF5B4DFF));
    // [data-theme=light] (mint) and the light palettes
    expect(AppPalettes.mint.bg, const Color(0xFFE4EAF2));
    expect(AppPalettes.mint.card, const Color(0xFFFFFFFF));
    expect(AppPalettes.mint.accent, const Color(0xFF0D9488));
    expect(AppPalettes.lilac.primary, const Color(0xFF6D4AFF));
    expect(AppPalettes.sky.accent, const Color(0xFF0284C7));
    expect(AppPalettes.paper.bg, const Color(0xFFECECEC));
    expect(AppPalettes.sunrise.primary, const Color(0xFFC74B0A));
    // fixed tokens
    expect(AppPalettes.navy.shareGreen, const Color(0xFF25D366));
    expect(AppPalettes.navy.stUnpaid, const Color(0xFFDC2626));
    expect(AppPalettes.navy.stUnpaidText, const Color(0xFFF87171));
    expect(AppPalettes.mint.stUnpaidText, const Color(0xFFB91C1C), reason: 'light text variant');
    expect(AppPalettes.navy.podGold, const Color(0xFFF5C542));
    expect(AppPalettes.navy.navDot, const Color(0xFFF8FAFC));
    expect(AppPalettes.mint.navDot, const Color(0xFFFFFFFF));
  });

  test('8 special themes with names, swatches, effects, windows', () {
    expect(Specials.all.map((s) => s.id), ['halloween', 'cny', 'orbs', 'pirate', 'reaper', 'doraemon', 'valentine', 'jujutsu']);
    expect(Specials.all.map((s) => s.effect), ['bats', 'lanterns', 'orbs', 'waves', 'butterflies', 'sky', 'hearts', 'curse']);
    for (final s in Specials.all) {
      expect(s.swatches.length, 4, reason: s.id);
      expect(AppPalettes.special(s.id), isNotNull, reason: s.id);
      expect(AppPalettes.special(s.id)!.bg, s.swatches[0], reason: 'special tokens agree with the picker swatch: ${s.id}');
    }
    expect(Specials.byId('cny')!.effectCount, 10);
    expect(Specials.byId('valentine')!.inWindow(DateTime(2027, 2, 10)), isTrue);
    expect(Specials.byId('valentine')!.inWindow(DateTime(2027, 3, 1)), isFalse);
    expect(Specials.byId('orbs')!.inWindow(DateTime(2027, 6, 1)), isTrue, reason: 'no window = always');
    expect(Specials.byId('nope'), isNull);
  });

  test('live team colours: 18 sets, special index, 10 palette teams', () {
    expect(LiveColors.themes.length, 18);
    expect(LiveColors.themes[0].name, 'Classic');
    expect(LiveColors.themes[0].aFrom, const Color(0xFFE2554F));
    expect(LiveColors.specialIndex.length, 8);
    expect(LiveColors.themes[LiveColors.specialIndex['jujutsu']!].name, 'Cursed Night');
    expect(LiveColors.paletteTeams.length, 10);
    expect(LiveColors.paletteTeams['navy']!.bFrom, const Color(0xFFEA580C));
  });

  test('type scale and tokens extension', () {
    expect([Gs.tXs, Gs.tSm, Gs.tMd, Gs.tLg, Gs.tXl], [12, 14, 16, 20, 28]);
    expect([Gs.rSm, Gs.rMd, Gs.rLg], [8, 12, 16]);
    expect([Gs.s1, Gs.s2, Gs.s3, Gs.s4, Gs.s5], [4, 8, 12, 16, 24]);
    expect(AppPalettes.navy.copyWith(primary: const Color(0xFF000000)).primary, const Color(0xFF000000));
    final mid = AppPalettes.navy.lerp(AppPalettes.mint, 0.5);
    expect(mid.bg, Color.lerp(AppPalettes.navy.bg, AppPalettes.mint.bg, 0.5));
    expect(AppPalettes.navy.navIco, isA<Color>());
  });

  testWidgets('AppTokens.of falls back to navy without an extension and reads the theme extension', (tester) async {
    late AppTokens plain, themed;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      plain = AppTokens.of(c);
      return const SizedBox();
    })));
    expect(plain.bg, AppPalettes.navy.bg);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(extensions: const [AppPalettes.sunrise]),
      home: Builder(builder: (c) {
        themed = AppTokens.of(c);
        return const SizedBox();
      }),
    ));
    expect(themed.primary, AppPalettes.sunrise.primary);
  });

  group('ThemeChoice follows the web rules and persists', () {
    Future<ProviderContainer> make([Map<String, Object> initial = const {}]) async {
      SharedPreferences.setMockInitialValues(initial);
      final prefs = await SharedPreferences.getInstance();
      return ProviderContainer(overrides: [sharedPrefsProvider.overrideWithValue(prefs)]);
    }

    test('defaults: dark navy, no special', () async {
      final c = await make();
      final s = c.read(themeChoiceProvider);
      expect(s.dark, isTrue);
      expect(s.palette, 'navy');
      expect(s.paletteLight, 'mint');
      expect(s.special, '');
      expect(s.tokens, AppPalettes.navy);
    });

    test('a light palette switches to light and turns a special off; saved under the web keys', () async {
      final c = await make({PrefKeys.special: 'cny', PrefKeys.theme: 'dark'});
      final n = c.read(themeChoiceProvider.notifier);
      expect(c.read(themeChoiceProvider).special, 'cny');
      expect(c.read(themeChoiceProvider).tokens, AppPalettes.special('cny'));
      n.setPalette('lilac');
      final s = c.read(themeChoiceProvider);
      expect(s.dark, isFalse);
      expect(s.paletteLight, 'lilac');
      expect(s.special, '');
      expect(s.tokens, AppPalettes.lilac);
      final p = c.read(sharedPrefsProvider);
      expect(p.getString(PrefKeys.paletteLight), 'lilac');
      expect(p.getString(PrefKeys.theme), 'light');
      expect(p.getString(PrefKeys.special), '');
    });

    test('a special forces dark mode; unknown ids are ignored', () async {
      final c = await make({PrefKeys.theme: 'light'});
      final n = c.read(themeChoiceProvider.notifier);
      expect(c.read(themeChoiceProvider).dark, isFalse);
      n.setSpecial('pirate');
      expect(c.read(themeChoiceProvider).dark, isTrue);
      expect(c.read(sharedPrefsProvider).getString(PrefKeys.theme), 'dark');
      n.setSpecial('nope');
      expect(c.read(themeChoiceProvider).special, 'pirate');
      n.setPalette('nope');
      expect(c.read(themeChoiceProvider).palette, 'navy');
      n.setPalette('court');
      expect(c.read(themeChoiceProvider).tokens, AppPalettes.court);
      n.toggleMode();
      expect(c.read(themeChoiceProvider).dark, isFalse);
      n.setIconStyle('phosphor');
      expect(c.read(sharedPrefsProvider).getString(PrefKeys.iconStyle), 'phosphor');
    });

    test('unknown saved ids fall back to the defaults', () async {
      final c = await make({PrefKeys.palette: 'zzz', PrefKeys.paletteLight: 'yyy', PrefKeys.special: 'xxx'});
      final s = c.read(themeChoiceProvider);
      expect([s.palette, s.paletteLight, s.special], ['navy', 'mint', '']);
    });
  });
}
