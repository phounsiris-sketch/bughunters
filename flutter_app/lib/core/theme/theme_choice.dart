import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../state/prefs.dart';
import 'app_palettes.dart';
import 'app_tokens.dart';
import 'specials.dart';

/// What the user picked: dark or light, which palette, which special theme, which icon style.
/// Same rules as js/app.js: picking a palette switches to its mode and turns a special off; a special forces dark.
class ThemeChoice {
  const ThemeChoice({
    this.dark = true,
    this.palette = 'navy',
    this.paletteLight = 'mint',
    this.special = '',
    this.iconStyle = 'solar',
  });

  final bool dark;
  final String palette;
  final String paletteLight;

  /// '' = no special theme
  final String special;
  final String iconStyle;

  /// The tokens that are active: a special's own tokens (dark only), else the dark or light palette.
  AppTokens get tokens {
    if (dark && special.isNotEmpty) {
      final sp = AppPalettes.special(special);
      if (sp != null) return sp;
    }
    return AppPalettes.byId(dark ? palette : paletteLight) ?? (dark ? AppPalettes.navy : AppPalettes.mint);
  }

  ThemeChoice copyWith({bool? dark, String? palette, String? paletteLight, String? special, String? iconStyle}) => ThemeChoice(
        dark: dark ?? this.dark,
        palette: palette ?? this.palette,
        paletteLight: paletteLight ?? this.paletteLight,
        special: special ?? this.special,
        iconStyle: iconStyle ?? this.iconStyle,
      );

  /// Reads the saved choice (unknown ids fall back to the defaults, like js _savedPalette).
  static ThemeChoice load(SharedPreferences p) {
    final pal = p.getString(PrefKeys.palette);
    final lp = p.getString(PrefKeys.paletteLight);
    final sp = p.getString(PrefKeys.special);
    return ThemeChoice(
      dark: p.getString(PrefKeys.theme) != 'light',
      palette: AppPalettes.darkIds.contains(pal) ? pal! : 'navy',
      paletteLight: AppPalettes.lightIds.contains(lp) ? lp! : 'mint',
      special: Specials.byId(sp) != null ? sp! : '',
      iconStyle: p.getString(PrefKeys.iconStyle) ?? 'solar',
    );
  }
}

/// The theme choice, saved to SharedPreferences on every change. P1 builds the picker on top of this.
class ThemeChoiceNotifier extends Notifier<ThemeChoice> {
  @override
  ThemeChoice build() => ThemeChoice.load(ref.watch(sharedPrefsProvider));

  SharedPreferences get _p => ref.read(sharedPrefsProvider);

  /// js setPalette: a light id switches to light mode, a dark id to dark; a special turns off.
  void setPalette(String id) {
    final light = AppPalettes.lightIds.contains(id);
    if (!light && !AppPalettes.darkIds.contains(id)) return;
    state = state.copyWith(
      dark: !light,
      palette: light ? state.palette : id,
      paletteLight: light ? id : state.paletteLight,
      special: '',
    );
    _p
      ..setString(light ? PrefKeys.paletteLight : PrefKeys.palette, id)
      ..setString(PrefKeys.theme, light ? 'light' : 'dark')
      ..setString(PrefKeys.special, '');
  }

  /// js setSpecial: '' turns it off; a special forces dark mode.
  void setSpecial(String id) {
    if (id.isNotEmpty && Specials.byId(id) == null) return;
    state = state.copyWith(special: id, dark: id.isNotEmpty ? true : state.dark);
    _p.setString(PrefKeys.special, id);
    if (id.isNotEmpty) _p.setString(PrefKeys.theme, 'dark');
  }

  /// js toggleTheme
  void toggleMode() {
    state = state.copyWith(dark: !state.dark);
    _p.setString(PrefKeys.theme, state.dark ? 'dark' : 'light');
  }

  void setIconStyle(String id) {
    state = state.copyWith(iconStyle: id);
    _p.setString(PrefKeys.iconStyle, id);
  }
}

final themeChoiceProvider = NotifierProvider<ThemeChoiceNotifier, ThemeChoice>(ThemeChoiceNotifier.new);
