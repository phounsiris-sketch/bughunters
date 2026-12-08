import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/gs_text.dart';
import '../theme/type_scale.dart';
import 'gs_icon.dart';
import 'gs_pressable.dart';

/// css `.chip` / `.chip.active`: padding 6 14, radius 20, 13/500, --chip-bg, 1px --border, --text-secondary;
/// selected = --primary fill and border, white text. Put several in a [GsChips] wrap (gap 8).
class GsChip extends StatelessWidget {
  const GsChip(this.label, {super.key, this.selected = false, this.onTap, this.icon});

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final fg = selected ? Colors.white : t.textSecondary;
    return GsPressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: Gs.dur,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? t.primary : t.chipBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? t.primary : t.border, width: Gs.bw),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[GsIcon(icon!, size: 14, color: fg), const SizedBox(width: 6)],
          Text(label, style: GsText.chip.copyWith(color: fg)),
        ]),
      ),
    );
  }
}

/// css `.chips`: flex-wrap, gap 8, margin-bottom 12
class GsChips extends StatelessWidget {
  const GsChips({super.key, required this.children, this.margin = const EdgeInsets.only(bottom: Gs.s3)});

  final List<Widget> children;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) => Padding(padding: margin, child: Wrap(spacing: Gs.s2, runSpacing: Gs.s2, children: children));
}
