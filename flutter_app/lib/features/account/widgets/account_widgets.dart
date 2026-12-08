// Account-only compositions built from core/ui (no re-drawn buttons, cards or inputs). Everything that has a web
// equivalent in core/ui is used from there directly; this file only holds what needs account state (avatars of users,
// group logos) or glues core/ui pieces together (page layout, labelled field, nav rows, password field).
import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter, TextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../state/providers.dart';

/// js _permError: a readable text for a failed write
String permError(Object e) {
  final s = e.toString();
  if (isWriteRefused(e)) return writeRefusedText();
  if (s.contains('permission-denied')) return t('fl_permissionDenied');
  return s.replaceFirst('Exception: ', '');
}

/// A text prompt sheet (js askConfirm with input). Returns the text or null when cancelled.
Future<String?> askText(BuildContext context, {required String title, String? hint, String? yes, TextInputType? keyboard, String initial = ''}) {
  final c = TextEditingController(text: initial);
  return showGsSheet<String>(
    context,
    builder: (ctx) => GsSheet(
      title: title,
      child: GsInput(controller: c, hint: hint, keyboardType: keyboard, group: false),
      actions: [
        GsButton(label: yes ?? t('confirm'), onPressed: () => Navigator.pop(ctx, c.text.trim())),
        GsButton(label: t('cancel'), kind: GsButtonKind.ghost, onPressed: () => Navigator.pop(ctx)),
      ],
    ),
  );
}

/// The photo (or the first letter) with the person's frame (js avatarHtml). The drawing is core/ui GsAvatar.
class AccountAvatar extends ConsumerWidget {
  const AccountAvatar({super.key, required this.uid, this.size = 32, this.frame, this.user});
  final String uid;
  final double size;

  /// null = the person's own frame; '' = none
  final String? frame;
  final UserDoc? user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = user ?? ref.watch(usersByIdProvider)[uid];
    final url = u?.avatarUrl;
    ImageProvider? image;
    if (url != null) {
      final b = ref.watch(imageBytesProvider(url)).value;
      if (b != null) image = MemoryImage(b);
    }
    return GsAvatar(name: u?.name ?? '?', uid: uid, image: image, size: size, frame: gsFrameFromName(frame ?? u?.frame));
  }
}

/// A group logo (round picture) or its first letter on the brand gradient (js groupLogoHtml)
class GroupLogo extends ConsumerWidget {
  const GroupLogo({super.key, required this.group, this.size = 36, this.radius});
  final GroupDoc? group;
  final double size;

  /// null = round; a number = rounded square (the big logo of the group settings page)
  final double? radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tk = AppTokens.of(context);
    final shape = radius == null ? BoxShape.circle : BoxShape.rectangle;
    final br = radius == null ? null : BorderRadius.circular(radius!);
    final name = (group?.name ?? '?').trim();
    Widget letter() => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: shape, borderRadius: br, gradient: GsGradients.brand(tk)),
          child: Text(name.isEmpty ? '?' : String.fromCharCode(name.runes.first).toUpperCase(),
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * .45)),
        );
    final logo = group?.logo;
    if (logo == null) return letter();
    Widget pic(dynamic b) => Container(
          width: size,
          height: size,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(shape: shape, borderRadius: br),
          child: Image.memory(b, width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true),
        );
    return ref.watch(imageBytesProvider(logo)).when(
          data: (b) => b == null ? letter() : pic(b),
          loading: letter,
          error: (_, _) => letter(),
        );
  }
}

/// The body of an account page inside the shell (the shell draws the gradient header with back, bell and me):
/// breadcrumb, the page title with its icon plate (web `.me-title`), then the cards.
/// [crumb] = the parent page name (tap = [onCrumb]); [icon] = a GsIcon glyph for the title plate; [showTitle] false hides the title row
/// (pages whose first card already carries it).
class AccountPage extends StatelessWidget {
  const AccountPage({super.key, required this.title, required this.children, this.icon, this.crumb, this.onCrumb, this.showTitle = true, this.onRefresh});
  final String title;
  final List<Widget> children;
  final String? icon;
  final String? crumb;
  final VoidCallback? onCrumb;
  final bool showTitle;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final b = Theme.of(context).brightness;
    final lead = <Widget>[
      if (crumb != null)
        Padding(
          padding: const EdgeInsets.only(bottom: Gs.s3),
          child: Row(children: [
            GsPressable(
              onTap: onCrumb,
              child: Padding(padding: const EdgeInsets.all(4), child: Text(crumb!, style: GsText.formLabel.copyWith(color: tk.accentText(b)))),
            ),
            const SizedBox(width: 4),
            GsIcon('chevron', size: 14, color: tk.textDim),
            const SizedBox(width: 4),
            Flexible(child: Padding(padding: const EdgeInsets.all(4), child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: GsText.chip.copyWith(color: tk.textSecondary)))),
          ]),
        ),
      if (showTitle) PageTitle(title: title, icon: icon),
    ];
    Widget list = ListView(padding: const EdgeInsets.fromLTRB(Gs.s4, Gs.s3, Gs.s4, Gs.s5), children: [...lead, ...children]);
    if (onRefresh != null) list = RefreshIndicator(onRefresh: onRefresh!, child: list);
    return list;
  }
}

/// The page heading: icon plate + title (web `.me-title`)
class PageTitle extends StatelessWidget {
  const PageTitle({super.key, required this.title, this.icon});
  final String title;
  final String? icon;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gs.s3),
      child: Row(children: [
        if (icon != null) ...[IconPlate(icon!, size: 40), const SizedBox(width: Gs.s3)],
        Expanded(child: Text(title, style: TextStyle(fontSize: Gs.tLg, fontWeight: FontWeight.w700, color: tk.text))),
      ]),
    );
  }
}

/// The rounded glyph plate that heads a card or page (web `.ico-bx`): brand gradient, white glyph
class IconPlate extends StatelessWidget {
  const IconPlate(this.icon, {super.key, this.size = 32, this.color});
  final String icon;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final c = color ?? tk.primary;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * .3),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color.lerp(c, Colors.white, .25)!, c]),
        boxShadow: [BoxShadow(color: c.withValues(alpha: .35), blurRadius: 4, offset: const Offset(0, 2))],
      ),
      child: GsIcon(icon, size: size * .58, color: Colors.white),
    );
  }
}

/// A card with a heading row: icon plate + the accent title (web `.card-title` with `.ico-bx`) and the content
class TitledCard extends StatelessWidget {
  const TitledCard({super.key, required this.title, required this.child, this.icon, this.trailing, this.danger = false});
  final String title;
  final String? icon;
  final Widget child;
  final Widget? trailing;
  final bool danger;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return GsCard(
      borderColor: danger ? tk.red.withValues(alpha: .5) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Gs.s3),
          child: Row(children: [
            if (icon != null) ...[IconPlate(icon!, color: danger ? tk.red : null), const SizedBox(width: Gs.s2)],
            Expanded(child: GsSectionTitle(title, card: false)),
            ?trailing,
          ]),
        ),
        child,
      ]),
    );
  }
}

/// A label over any control (web `.form-group` + `.form-label`); a field with a plain text box uses GsInput(label:) instead
class FormGroup extends StatelessWidget {
  const FormGroup({super.key, required this.label, required this.child, this.hint, this.trailing});
  final String label;
  final Widget child;
  final String? hint;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gs.groupGap),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [Expanded(child: Text(label, style: GsText.formLabel.copyWith(color: tk.textSecondary))), ?trailing]),
        ),
        child,
        if (hint != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(hint!, style: GsText.small.copyWith(color: tk.textMuted))),
      ]),
    );
  }
}

/// GsInput with a max length (web `maxlength`) and an optional control inside the right edge (the "Show" of the
/// password field, web `.pw-wrap` + `.pw-toggle`).
class AccountField extends StatelessWidget {
  const AccountField({
    super.key,
    this.label,
    this.controller,
    this.hint,
    this.keyboard,
    this.obscure = false,
    this.maxLength,
    this.onChanged,
    this.enabled = true,
    this.maxLines = 1,
    this.prefix,
    this.inside,
    this.formatters,
  });
  final String? label;
  final TextEditingController? controller;
  final String? hint;
  final TextInputType? keyboard;
  final bool obscure;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final int maxLines;
  final String? prefix;
  final Widget? inside;
  final List<TextInputFormatter>? formatters;

  @override
  Widget build(BuildContext context) {
    final input = GsInput(
      label: label,
      controller: controller,
      hint: hint,
      keyboardType: keyboard,
      obscure: obscure,
      onChanged: onChanged,
      enabled: enabled,
      maxLines: maxLines,
      prefixText: prefix,
      inputFormatters: [if (maxLength != null) LengthLimitingTextInputFormatter(maxLength), ...?formatters],
    );
    if (inside == null) return input;
    // the label (if any) sits above the box: the inside control is centred on the 44 px box line
    return Stack(alignment: Alignment.bottomRight, children: [
      input,
      Positioned(right: 4, bottom: Gs.groupGap, child: SizedBox(height: 44, child: Center(child: inside))),
    ]);
  }
}

/// The "Show / Hide" text button inside a password box (web `.pw-toggle`: accent text, 13/600)
class PwToggle extends StatelessWidget {
  const PwToggle({super.key, required this.shown, required this.onTap});
  final bool shown;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return GsPressable(
      onTap: onTap,
      semanticLabel: t(shown ? 'hidePw' : 'showPw'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Text(t(shown ? 'hidePw' : 'showPw'), style: GsText.seg.copyWith(color: tk.accentText(Theme.of(context).brightness))),
      ),
    );
  }
}

/// A nav row of a settings card: icon tile, title, hint, optional count badge, chevron (web `.nav-row`).
/// Put several in one [GsCard] (the hairline sits between them; [last] drops the one under the final row).
class NavRow extends StatelessWidget {
  const NavRow({super.key, required this.icon, required this.title, this.hint, this.onTap, this.trailing, this.badge, this.last = false});
  final String icon;
  final String title;
  final String? hint;
  final VoidCallback? onTap;
  final Widget? trailing;
  final int? badge;
  final bool last;
  @override
  Widget build(BuildContext context) {
    final count = badge ?? 0;
    return GsListRow(
      plain: true,
      last: last,
      icon: icon,
      title: title,
      subtitle: hint == null || hint!.isEmpty ? null : hint,
      trailing: trailing ?? (count > 0 ? GsBadge(count: count) : null),
      chevron: onTap != null && trailing == null,
      onTap: onTap,
    );
  }
}

/// A card that holds nav rows (web `.nav-rows`: padding 2 14): the last row loses its hairline
class NavCard extends StatelessWidget {
  const NavCard({super.key, required this.rows});
  final List<NavRow> rows;
  @override
  Widget build(BuildContext context) {
    return GsCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      child: Column(children: [
        for (var i = 0; i < rows.length; i++)
          NavRow(
            key: rows[i].key,
            icon: rows[i].icon,
            title: rows[i].title,
            hint: rows[i].hint,
            onTap: rows[i].onTap,
            trailing: rows[i].trailing,
            badge: rows[i].badge,
            last: i == rows.length - 1,
          ),
      ]),
    );
  }
}
