import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/gs_text.dart';
import '../theme/type_scale.dart';

/// css `.badge`: red #dc2626 count bubble, min 18x18, radius 9, 12/700 white, 2px --bg ring.
/// Use alone, or pass [child] to pin it to the top right of an icon (css top -6, right -6; `.nav-badge` is -2 / 22 in).
class GsBadge extends StatelessWidget {
  const GsBadge({super.key, required this.count, this.child, this.max = 99});

  final int count;
  final Widget? child;
  final int max;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return child ?? const SizedBox.shrink();
    final t = AppTokens.of(context);
    final bubble = Container(
      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: const Color(0xFFDC2626), borderRadius: BorderRadius.circular(9), border: Border.all(color: t.bg, width: Gs.bwStrong)),
      child: Text(count > max ? '$max+' : '$count', style: GsText.badge.copyWith(color: Colors.white, height: 1.1)),
    );
    if (child == null) return bubble;
    return Stack(clipBehavior: Clip.none, children: [child!, Positioned(top: -6, right: -6, child: bubble)]);
  }
}
