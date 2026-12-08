import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/type_scale.dart';
import 'gs_pressable.dart';

/// css `.card`: --card fill, 1px --border, radius 16, padding 16, --card-shadow, margin-bottom 12.
/// With [onTap] it presses like the web (scale .97).
class GsCard extends StatelessWidget {
  const GsCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Gs.s4),
    this.margin = const EdgeInsets.only(bottom: Gs.s3),
    this.onTap,
    this.color,
    this.borderColor,
    this.radius = Gs.rLg,
    this.shadow = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final double radius;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final box = Container(
      width: double.infinity,
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? t.card,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? t.border, width: Gs.bw),
        boxShadow: shadow ? t.cardShadow : null,
      ),
      child: child,
    );
    return onTap == null ? box : GsPressable(onTap: onTap, child: box);
  }
}
