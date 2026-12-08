import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/gs_text.dart';
import '../theme/type_scale.dart';
import 'gs_icon.dart';
import 'gs_pressable.dart';

/// The web list rows.
///  - boxed (default) = `.session-item` / `.nav-card`: --card, 1px --border, radius 12, padding 14, margin-bottom 8
///  - plain = `.person-row` / `.item-row`: no box, bottom hairline, padding 10 0
/// [leading] free widget, or [icon] = the 40x40 `.nav-card-icon` tile (--chip-bg, radius 12, accent glyph).
/// [title] 14/500, [subtitle] 12 muted, [trailing] free widget, [chevron] draws the web chevron.
class GsListRow extends StatelessWidget {
  const GsListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.subtitleWidget,
    this.leading,
    this.icon,
    this.trailing,
    this.chevron = false,
    this.onTap,
    this.plain = false,
    this.last = false,
  });

  final String title;
  final String? subtitle;

  /// a free widget instead of the muted [subtitle] line (chips, avatars, mixed styles)
  final Widget? subtitleWidget;
  final Widget? leading;
  final String? icon;
  final Widget? trailing;
  final bool chevron;
  final VoidCallback? onTap;
  final bool plain;

  /// plain rows: the last one has no hairline (`.person-row:last-child`)
  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    Widget? lead = leading;
    if (lead == null && icon != null) {
      lead = Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: t.chipBg, borderRadius: BorderRadius.circular(Gs.rMd)),
        child: GsIcon(icon!, size: 22, color: t.accent), // web nav-row-ico: a flat tinted tile, not an icon-style plate
      );
    }
    final row = Row(children: [
      if (lead != null) ...[lead, const SizedBox(width: Gs.s3)],
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(title, style: GsText.bodyMedium.copyWith(color: t.text)),
          if (subtitleWidget != null)
            Padding(padding: const EdgeInsets.only(top: 2), child: subtitleWidget!)
          else if (subtitle != null)
            Padding(padding: const EdgeInsets.only(top: 2), child: Text(subtitle!, style: GsText.small.copyWith(color: t.textMuted))),
        ]),
      ),
      if (trailing != null) ...[const SizedBox(width: Gs.s2), trailing!],
      if (chevron) ...[const SizedBox(width: Gs.s2), GsIcon('chevron', size: 18, color: t.textMuted)],
    ]);
    final box = plain
        ? Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: t.border, width: Gs.bw))),
            child: row,
          )
        : Container(
            margin: const EdgeInsets.only(bottom: Gs.s2),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: t.card, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: t.border, width: Gs.bw)),
            child: row,
          );
    return onTap == null ? box : GsPressable(onTap: onTap, child: box);
  }
}
