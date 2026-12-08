import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../fx/special_fx.dart';
import '../screens/account_gate.dart';

/// The Flutter ThemeData of a [ThemeChoice] (what css `body[data-palette]` / `[data-special]` did).
/// Dark or light comes from the choice; a special theme forces dark and makes the scaffold transparent so the
/// animated backdrop of [AccountAppWrap] shows through.
ThemeData themeFor(ThemeChoice c) {
  final special = c.dark && c.special.isNotEmpty;
  final base = GsTheme.fromChoice(c); // the web design system as ThemeData (core/theme/gs_theme.dart)
  return special ? base.copyWith(scaffoldBackgroundColor: Colors.transparent) : base;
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
