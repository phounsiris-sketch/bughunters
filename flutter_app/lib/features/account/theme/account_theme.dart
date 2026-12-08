import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../fx/special_fx.dart';
import '../screens/account_gate.dart';

/// The Flutter ThemeData of a [ThemeChoice] (what css `body[data-palette]` / `[data-special]` did).
/// Dark or light comes from the choice; a special theme forces dark and makes the scaffold transparent so the
/// animated backdrop of [AccountAppWrap] shows through.
ThemeData themeFor(ThemeChoice c) {
  final tk = c.tokens;
  final special = c.dark && c.special.isNotEmpty;
  final b = c.dark ? Brightness.dark : Brightness.light;
  final base = ColorScheme.fromSeed(seedColor: tk.primary, brightness: b);
  final scheme = base.copyWith(
    primary: tk.primary,
    onPrimary: Colors.white,
    secondary: tk.accent,
    error: tk.red,
    surface: tk.bg,
    onSurface: tk.text,
    onSurfaceVariant: tk.textSecondary,
    outline: tk.border,
    surfaceContainerLow: tk.card,
    surfaceContainer: tk.card,
    surfaceContainerHigh: tk.surface,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: b,
    colorScheme: scheme,
    scaffoldBackgroundColor: special ? Colors.transparent : tk.bg,
    canvasColor: tk.bg,
    cardColor: tk.card,
    dividerColor: tk.border,
    fontFamilyFallback: Gs.fontFallback,
    extensions: [tk],
    appBarTheme: AppBarTheme(backgroundColor: Colors.transparent, foregroundColor: tk.text, elevation: 0, scrolledUnderElevation: 0),
    cardTheme: CardThemeData(elevation: 0, color: tk.card, margin: const EdgeInsets.symmetric(vertical: 4), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Gs.rLg))),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: tk.card, surfaceTintColor: Colors.transparent),
    dialogTheme: DialogThemeData(backgroundColor: tk.card, surfaceTintColor: Colors.transparent),
    inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: tk.inputBg, border: OutlineInputBorder(borderRadius: BorderRadius.circular(Gs.rMd), borderSide: BorderSide(color: tk.border))),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(backgroundColor: tk.primary, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Gs.rMd)))),
    chipTheme: ChipThemeData(backgroundColor: tk.chipBg, selectedColor: tk.primary.withValues(alpha: .25), side: BorderSide(color: tk.border), labelStyle: TextStyle(color: tk.text)),
    snackBarTheme: SnackBarThemeData(backgroundColor: tk.card, contentTextStyle: TextStyle(color: tk.text), behavior: SnackBarBehavior.floating),
  );
}

/// The header (status bar) colour of the choice: a special's own colour, else the palette's primary (js headerColor)
Color headerColorFor(ThemeChoice c) {
  final sp = c.dark && c.special.isNotEmpty ? Specials.byId(c.special) : null;
  return sp?.header ?? c.tokens.primary;
}

/// Use as the MaterialApp.router builder child: the special theme backdrop and effect (when one is on),
/// then the [AccountGate] (verify e-mail, profile setup, subscription, app lock).
///
///   MaterialApp.router(theme: themeFor(choice), builder: (c, child) => AccountAppWrap(child: child), ...)
class AccountAppWrap extends ConsumerWidget {
  const AccountAppWrap({super.key, required this.child});
  final Widget? child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(themeChoiceProvider);
    final gated = AccountGate(child: child);
    if (c.dark && c.special.isNotEmpty) return SpecialFxLayer(special: c.special, child: gated);
    return gated;
  }
}
