import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/gs_text.dart';
import 'gs_text_util.dart';

enum GsPillTone { blue, teal, orange, green, red, gray }

/// css `.pill` + `.pill-blue/teal/orange/green/red/gray`: padding 3 9, radius 999, 12/700, +.3 spacing, UPPERCASE,
/// tinted background (16-20% of the tone) and tone-coloured text. Lao text is not uppercased or spaced.
class GsPill extends StatelessWidget {
  const GsPill(this.label, {super.key, this.tone = GsPillTone.gray});

  final String label;
  final GsPillTone tone;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final (Color c, double a) = switch (tone) {
      GsPillTone.blue => (const Color(0xFF2563EB), .16),
      GsPillTone.teal => (t.accent, .16),
      GsPillTone.orange => (t.orange, .18),
      GsPillTone.green => (const Color(0xFF16A34A), .16),
      GsPillTone.red => (t.red, .16),
      GsPillTone.gray => (t.textMuted, .20),
    };
    final lao = hasLao(label);
    final bg = tone == GsPillTone.teal
        ? c.withValues(alpha: a)
        : tone == GsPillTone.gray
            ? const Color(0xFF8293A8).withValues(alpha: a)
            : c.withValues(alpha: a);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(lao ? label : label.toUpperCase(), maxLines: 1, style: (lao ? GsText.lao(GsText.pill) : GsText.pill).copyWith(color: c)),
    );
  }
}
