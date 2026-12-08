import 'package:material_ui/material_ui.dart';

import 'app_tokens.dart';

/// Pieces of the web CSS that depend on mode and are not part of the generated palette tokens.
extension GsTokenExtras on AppTokens {
  /// css --accent-text: accent on dark; on light the accent darkened 32% toward black (contrast on white).
  Color accentText(Brightness b) => b == Brightness.dark ? accent : Color.lerp(accent, const Color(0xFF000000), 0.32)!;

  /// css --danger-text
  Color dangerText(Brightness b) => b == Brightness.dark ? const Color(0xFFF87171) : const Color(0xFFDC2626);

  /// css --ok-text
  Color okText(Brightness b) => b == Brightness.dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);

  /// css .btn-share after the contrast pass: #128c4a
  Color get shareSolid => const Color(0xFF128C4A);

  /// Border of inputs and controls (specials use --control-border; the other palettes use --border)
  Color get fieldBorder => controlBorder;
}

class GsGradients {
  GsGradients._();

  /// css linear-gradient(135deg, var(--primary), var(--blue)): .header and .btn-primary
  static LinearGradient brand(AppTokens t) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [t.primary, t.blue],
      );

  /// css community zone header (`body.zone-public .header`): linear-gradient(135deg, #7c3aed, #db2777)
  static const LinearGradient community = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF7C3AED), Color(0xFFDB2777)],
  );
}
