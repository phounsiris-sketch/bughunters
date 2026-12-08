import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/gs_extras.dart';
import '../theme/gs_text.dart';
import '../theme/type_scale.dart';
import 'gs_icon.dart';
import 'gs_pressable.dart';

enum GsButtonKind { primary, secondary, ghost, danger, share }

enum GsButtonSize { normal, small }

/// The web buttons.
///  - primary   = `.btn-primary`: brand gradient 135deg primary to blue, white, radius 12, 46 px, 16/700
///  - secondary = `.btn-secondary`: --surface fill, 1px --border, --text
///  - ghost     = `.btn-cancel`: transparent, 1px --border, --text-muted, 14/500
///  - danger    = `.btn-danger`: transparent, 1px --red, red text (pressed: red fill, white text)
///  - share     = `.btn-share`: #128c4a, white
/// [expand] true = full width (the web default, width:100%). [small] = `.edit-btn` (40 px, 13/600, content width).
/// Disabled / loading: opacity .5 and no tap.
class GsButton extends StatefulWidget {
  const GsButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = GsButtonKind.primary,
    this.size = GsButtonSize.normal,
    this.icon,
    this.expand = true,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final GsButtonKind kind;
  final GsButtonSize size;

  /// name of a GsIcon glyph, drawn before the label
  final String? icon;
  final bool expand;
  final bool loading;

  @override
  State<GsButton> createState() => _GsButtonState();
}

class _GsButtonState extends State<GsButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final b = Theme.of(context).brightness;
    final small = widget.size == GsButtonSize.small;
    final enabled = widget.onPressed != null && !widget.loading;
    final danger = widget.kind == GsButtonKind.danger;
    final pressedDanger = danger && _down && enabled;

    Color fg;
    Color? fill;
    Gradient? grad;
    Color? border;
    switch (widget.kind) {
      case GsButtonKind.primary:
        fg = Colors.white;
        grad = GsGradients.brand(t);
      case GsButtonKind.secondary:
        fg = t.text;
        fill = t.surface;
        border = t.border;
      case GsButtonKind.ghost:
        fg = t.textMuted;
        border = t.border;
      case GsButtonKind.danger:
        fg = pressedDanger ? Colors.white : t.dangerText(b);
        fill = pressedDanger ? t.red : null;
        border = t.red;
      case GsButtonKind.share:
        fg = Colors.white;
        fill = t.shareSolid;
    }

    final base = small
        ? GsText.btnSm
        : (widget.kind == GsButtonKind.ghost ? const TextStyle(fontSize: Gs.tSm, fontWeight: FontWeight.w500) : GsText.btn);
    final style = base.copyWith(color: fg);

    final content = Row(
      mainAxisSize: widget.expand && !small ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.loading)
          SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
        else if (widget.icon != null)
          GsIcon(widget.icon!, size: 18, color: fg),
        if (widget.loading || widget.icon != null) const SizedBox(width: Gs.s2),
        Flexible(child: Text(widget.label, style: style, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis)),
      ],
    );

    final box = Container(
      constraints: BoxConstraints(minHeight: small ? Gs.btnHSm : Gs.btnH),
      padding: small ? const EdgeInsets.symmetric(horizontal: 14, vertical: Gs.s2) : const EdgeInsets.all(Gs.s3),
      decoration: BoxDecoration(
        color: fill,
        gradient: grad,
        borderRadius: BorderRadius.circular(Gs.rMd),
        border: border == null ? null : Border.all(color: border, width: Gs.bw),
      ),
      child: content,
    );

    return Opacity(
      opacity: enabled || widget.loading ? 1 : Gs.opDisabled,
      child: Listener(
        onPointerDown: (_) => danger && enabled ? setState(() => _down = true) : null,
        onPointerUp: (_) => _down ? setState(() => _down = false) : null,
        onPointerCancel: (_) => _down ? setState(() => _down = false) : null,
        child: GsPressable(onTap: enabled ? widget.onPressed : null, semanticLabel: widget.label, child: box),
      ),
    );
  }
}
