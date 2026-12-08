import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/gs_extras.dart';
import '../theme/gs_text.dart';
import '../theme/type_scale.dart';
import 'gs_icon.dart';
import 'gs_pressable.dart';

/// css `.header`: brand gradient (135deg, primary to blue), white text, padding 12 16 (plus the status bar inset),
/// title 18/700 +.5 spacing, optional `.header-sub` (12, opacity .85, margin-top 4), controls on the right (gap 8).
class GsHeader extends StatelessWidget {
  const GsHeader({super.key, required this.title, this.subtitle, this.leading, this.actions = const [], this.safeTop = true, this.bar = false});

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;
  final bool safeTop;

  /// css `.ls-bar` (live screens): padding 10 x 8, gap 4, min-height 60 (+ status bar inset), 44 x 44 back button
  final bool bar;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final top = safeTop ? MediaQuery.of(context).padding.top : 0.0;
    return Container(
      width: double.infinity,
      constraints: bar ? BoxConstraints(minHeight: 60 + top) : null,
      padding: bar ? EdgeInsets.fromLTRB(8, 10 + top, 8, 10) : EdgeInsets.fromLTRB(Gs.s4, Gs.s3 + top, Gs.s4, Gs.s3),
      decoration: BoxDecoration(gradient: GsGradients.brand(t)),
      child: Row(children: [
        if (leading != null) ...[leading!, SizedBox(width: bar ? 4 : Gs.s2)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: GsText.header.copyWith(color: Colors.white)),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: GsText.headerSub.copyWith(color: Colors.white.withValues(alpha: .85))),
              ),
          ]),
        ),
        for (final a in actions) Padding(padding: const EdgeInsets.only(left: Gs.s2), child: a),
      ]),
    );
  }
}

/// `Scaffold.appBar` with the same gradient: `Scaffold(appBar: GsAppBar(title: 'Home'), ...)`.
class GsAppBar extends StatelessWidget implements PreferredSizeWidget {
  const GsAppBar({super.key, required this.title, this.subtitle, this.actions = const [], this.showBack});

  final String title;
  final String? subtitle;
  final List<Widget> actions;

  /// null = a back button when the route can pop
  final bool? showBack;

  @override
  Size get preferredSize => Size.fromHeight(subtitle == null ? 56 : 72);

  @override
  Widget build(BuildContext context) {
    final back = showBack ?? (ModalRoute.of(context)?.canPop ?? false);
    return GsHeader(
      title: title,
      subtitle: subtitle,
      actions: actions,
      leading: back ? GsHeaderButton(icon: 'back', semanticLabel: MaterialLocalizations.of(context).backButtonTooltip, onTap: () => Navigator.maybePop(context)) : null,
    );
  }
}

/// css `.lang-toggle` / `.theme-toggle`: rgba(255,255,255,.15) fill, 1px rgba(255,255,255,.25), radius 8, padding 6 10, 13/600.
class GsHeaderButton extends StatelessWidget {
  const GsHeaderButton({super.key, this.label, this.icon, this.onTap, this.semanticLabel});

  final String? label;
  final String? icon;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return GsPressable(
      onTap: onTap,
      semanticLabel: semanticLabel ?? label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 32, minWidth: 32),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .15),
          borderRadius: BorderRadius.circular(Gs.rSm),
          border: Border.all(color: Colors.white.withValues(alpha: .25), width: Gs.bw),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
          if (icon != null) GsIcon(icon!, size: 18, color: Colors.white),
          if (icon != null && label != null) const SizedBox(width: 6),
          if (label != null) Text(label!, style: GsText.seg.copyWith(color: Colors.white)),
        ]),
      ),
    );
  }
}
