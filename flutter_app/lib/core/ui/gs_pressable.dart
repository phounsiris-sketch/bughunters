import 'package:material_ui/material_ui.dart';

import '../theme/type_scale.dart';

/// css `:active { transform: scale(.97) }` with `--dur-fast`: wraps any tappable piece. Disabled when [onTap] is null.
class GsPressable extends StatefulWidget {
  const GsPressable({super.key, required this.child, this.onTap, this.onLongPress, this.scale = Gs.pressScale, this.semanticLabel});

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final String? semanticLabel;

  @override
  State<GsPressable> createState() => _GsPressableState();
}

class _GsPressableState extends State<GsPressable> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onTap == null) return;
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: widget.onTap != null,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapUp: (_) => _set(false),
        onTapCancel: () => _set(false),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: AnimatedScale(scale: _down ? widget.scale : 1, duration: Gs.durFast, curve: Gs.easeOut, child: widget.child),
      ),
    );
  }
}
