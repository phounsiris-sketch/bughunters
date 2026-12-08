import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/gs_text.dart';
import '../theme/type_scale.dart';
import 'gs_icon.dart';
import 'gs_pressable.dart';

/// css `.stepper` (40x40 buttons, radius 12, --surface, 1px --border, value 18/700 min-width 40, gap 14), or with
/// [compact] the `.qty-controls` look (28 px round buttons, value 14/600 min-width 24, gap 6).
class GsStepper extends StatelessWidget {
  const GsStepper({super.key, required this.value, required this.onChanged, this.min = 0, this.max = 999, this.step = 1, this.compact = false, this.format});

  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final int step;
  final bool compact;
  final String Function(int)? format;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final canDec = value - step >= min;
    final canInc = value + step <= max;
    final num = Container(
      constraints: BoxConstraints(minWidth: compact ? 24 : 40),
      alignment: Alignment.center,
      child: Text(format?.call(value) ?? '$value', style: (compact ? GsText.amount : GsText.stepperNum).copyWith(color: t.text)),
    );
    return Row(mainAxisSize: MainAxisSize.min, children: [
      _Btn(icon: 'minus', compact: compact, onTap: canDec ? () => onChanged(value - step) : null),
      SizedBox(width: compact ? 6 : 14),
      num,
      SizedBox(width: compact ? 6 : 14),
      _Btn(icon: 'plus', compact: compact, onTap: canInc ? () => onChanged(value + step) : null),
    ]);
  }
}

class _Btn extends StatelessWidget {
  const _Btn({required this.icon, required this.compact, required this.onTap});

  final String icon;
  final bool compact;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final s = compact ? 28.0 : 40.0;
    return Opacity(
      opacity: onTap == null ? Gs.opDisabled : 1,
      child: GsPressable(
        onTap: onTap,
        semanticLabel: icon,
        child: Container(
          width: s,
          height: s,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: t.surface,
            shape: compact ? BoxShape.circle : BoxShape.rectangle,
            borderRadius: compact ? null : BorderRadius.circular(Gs.rMd),
            border: Border.all(color: t.border, width: Gs.bw),
          ),
          child: GsIcon(icon, size: compact ? 14 : 18, color: t.text),
        ),
      ),
    );
  }
}
