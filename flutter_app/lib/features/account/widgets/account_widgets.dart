// Account-only compositions built from core/ui (no re-drawn buttons, cards or inputs). Everything that has a web
// equivalent in core/ui is used from there directly; this file only holds what needs account state (avatars of users,
// group logos) or glues core/ui pieces together (page layout, labelled field, nav rows, password field).
import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter, TextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/gs_text_util.dart';
import '../../../core/ui/ui.dart';
import '../state/providers.dart';
import 'level_widgets.dart';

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
      actions: [
        GsButton(label: yes ?? t('confirm'), onPressed: () => Navigator.pop(ctx, c.text.trim())),
        GsButton(label: t('cancel'), kind: GsButtonKind.ghost, onPressed: () => Navigator.pop(ctx)),
      ],
      child: GsInput(controller: c, hint: hint, keyboardType: keyboard, group: false),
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
        if (icon != null) ...[GsMenuIcon(icon!, size: 36), const SizedBox(width: Gs.s3)],
        Expanded(child: Text(title, style: TextStyle(fontSize: Gs.tLg, fontWeight: FontWeight.w700, color: tk.text))),
      ]),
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
            if (icon != null) ...[GsIcon.auto(icon!, size: 20, color: danger ? tk.red : null), const SizedBox(width: Gs.s2)],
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

/// web `.settings-section`: a muted uppercase caption between cards (Lao: no uppercase, no spacing)
class SettingsSection extends StatelessWidget {
  const SettingsSection(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final lao = hasLao(text);
    final style = (lao ? GsText.lao(GsText.cardTitle) : GsText.cardTitle).copyWith(color: tk.textMuted, letterSpacing: lao ? 0 : .72);
    return Padding(padding: const EdgeInsets.fromLTRB(4, 20, 4, 8), child: Text(lao ? text : text.toUpperCase(), style: style));
  }
}

/// web `.tgl`: the 50 x 30 switch (--border track, --primary when on, white knob)
class Toggle extends StatelessWidget {
  const Toggle({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Semantics(
      toggled: value,
      enabled: onChanged != null,
      child: GsPressable(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Opacity(
          opacity: onChanged == null ? .45 : 1,
          child: AnimatedContainer(
            duration: Gs.dur,
            width: 50,
            height: 30,
            decoration: BoxDecoration(color: value ? tk.primary : tk.border, borderRadius: BorderRadius.circular(15)),
            child: AnimatedAlign(
              duration: Gs.dur,
              curve: Gs.easeOut,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                margin: const EdgeInsets.all(3),
                width: 24,
                height: 24,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x4D000000), blurRadius: 3, offset: Offset(0, 1))]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A toggle row: title, hint, switch (web `.nav-row` + `.tgl`, or `.look-anim` when [boxed])
class ToggleRow extends StatelessWidget {
  const ToggleRow({super.key, required this.title, required this.value, required this.onChanged, this.hint, this.icon, this.boxed = false, this.toggleKey});
  final String title;
  final String? hint;
  final String? icon;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool boxed;
  final Key? toggleKey;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final row = Row(children: [
      if (icon != null) ...[
        Container(width: 40, height: 40, alignment: Alignment.center, decoration: BoxDecoration(color: tk.chipBg, borderRadius: BorderRadius.circular(Gs.rMd)), child: GsIcon(icon!, size: 22, color: tk.accent)),
        const SizedBox(width: Gs.s3),
      ],
      Expanded(
        child: Opacity(
          opacity: boxed && onChanged == null ? .6 : 1,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: GsText.body.copyWith(fontWeight: FontWeight.w600, color: tk.text)),
            if (hint != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(hint!, style: GsText.small.copyWith(color: boxed ? tk.textSecondary : tk.textMuted))),
          ]),
        ),
      ),
      const SizedBox(width: Gs.s3),
      Toggle(key: toggleKey, value: value, onChanged: onChanged),
    ]);
    if (boxed) {
      return Container(
        margin: const EdgeInsets.only(top: Gs.groupGap),
        padding: const EdgeInsets.symmetric(horizontal: Gs.s3, vertical: 10),
        decoration: BoxDecoration(color: tk.chipBg, borderRadius: BorderRadius.circular(Gs.rMenu)),
        child: row,
      );
    }
    return Padding(padding: const EdgeInsets.symmetric(vertical: 11), child: row);
  }
}

/// web `.set-fold`: a card whose summary row (icon, title, current value, chevron) opens its body
class SetFold extends StatefulWidget {
  const SetFold({super.key, required this.title, required this.value, required this.icon, required this.child, this.open = false});
  final String title;
  final String value;
  final String icon;
  final Widget child;
  final bool open;
  @override
  State<SetFold> createState() => _SetFoldState();
}

class _SetFoldState extends State<SetFold> {
  late bool _open = widget.open;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return GsCard(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GsPressable(
          onTap: () => setState(() => _open = !_open),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gs.s4, vertical: 14),
              child: Row(children: [
                GsIcon(widget.icon, size: 20, color: tk.text),
                const SizedBox(width: 10),
                Expanded(child: Text(widget.title, style: GsText.btn.copyWith(color: tk.text))),
                Flexible(child: Text(widget.value, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: TextStyle(fontSize: 13, color: tk.textMuted))),
                const SizedBox(width: 10),
                AnimatedRotation(turns: _open ? .25 : 0, duration: Gs.dur, child: GsIcon('chevron', size: 18, color: tk.textDim)),
              ]),
            ),
          ),
        ),
        if (_open) Padding(padding: const EdgeInsets.fromLTRB(Gs.s4, 0, Gs.s4, Gs.s4), child: widget.child),
      ]),
    );
  }
}

/// web `.palette-opt`: a swatch strip (4 colours) and the name; the active one has the primary-light border and a check
class PaletteOption extends StatelessWidget {
  const PaletteOption({super.key, required this.name, required this.colors, required this.active, required this.onTap});
  final String name;
  final List<Color> colors;
  final bool active;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return GsPressable(
      onTap: onTap,
      semanticLabel: name,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: tk.surface,
          borderRadius: BorderRadius.circular(Gs.rMd),
          border: Border.all(color: active ? tk.primaryLight : tk.border, width: Gs.bwStrong),
          boxShadow: active ? [BoxShadow(color: tk.accent.withValues(alpha: .25), spreadRadius: 2)] : null,
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: SizedBox(
              height: 24,
              child: Stack(fit: StackFit.expand, children: [
                Row(children: [for (final c in colors) Expanded(child: ColoredBox(color: c, child: const SizedBox.expand()))]),
                if (active) ColoredBox(color: const Color(0x59000000), child: Center(child: GsIcon('check', size: 14, color: Colors.white))),
              ]),
            ),
          ),
          const SizedBox(height: 6),
          Text(name, textAlign: TextAlign.center, style: GsText.small.copyWith(fontWeight: FontWeight.w600, height: 1.25, color: tk.text)),
        ]),
      ),
    );
  }
}

/// A grid of [cols] equal columns with [gap] spacing (css grid-template-columns: repeat(n, minmax(0, 1fr)))
class EvenGrid extends StatelessWidget {
  const EvenGrid({super.key, required this.cols, required this.children, this.gap = 6});
  final int cols;
  final double gap;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += cols) {
      final slice = children.sublist(i, i + cols > children.length ? children.length : i + cols);
      rows.add(Padding(
        padding: EdgeInsets.only(top: i == 0 ? 0 : gap),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var j = 0; j < cols; j++) ...[
              if (j > 0) SizedBox(width: gap),
              Expanded(child: j < slice.length ? slice[j] : const SizedBox.shrink()),
            ],
          ]),
        ),
      ));
    }
    return Column(children: rows);
  }
}

/// web `.dash-tab` strip of a sub page: scrolls sideways, the active tab is a solid primary pill, the others plain muted text
class TabStrip<T> extends StatelessWidget {
  const TabStrip({super.key, required this.options, required this.value, required this.onChanged});
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (final e in options.entries)
          GsPressable(
            onTap: () => onChanged(e.key),
            semanticLabel: e.value,
            child: AnimatedContainer(
              duration: Gs.dur,
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: Gs.s2 + 2),
              decoration: BoxDecoration(color: e.key == value ? tk.primary : Colors.transparent, borderRadius: BorderRadius.circular(Gs.rInput)),
              child: Text(e.value, style: GsText.tab.copyWith(fontSize: Gs.tSm, color: e.key == value ? Colors.white : tk.textMuted)),
            ),
          ),
      ]),
    );
  }
}

/// web `.perm-badge`: a small outlined pill with the role or right in title case (teal when it is a role / right)
class RoleChip extends StatelessWidget {
  const RoleChip(this.text, {super.key, this.strong = false});
  final String text;
  final bool strong;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final c = strong ? tk.accentText(Theme.of(context).brightness) : tk.textSecondary;
    return Container(
      margin: const EdgeInsets.only(right: 4, bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(Gs.rPill), border: Border.all(color: strong ? tk.primaryLight : tk.controlBorder, width: Gs.bw)),
      child: Text(text, style: GsText.chip.copyWith(color: c)),
    );
  }
}

/// A person row of the member and player lists: avatar, name with the level badge, the role chips below, an optional action
class PersonRow extends StatelessWidget {
  const PersonRow({super.key, required this.avatar, required this.name, this.level, this.badges, required this.last, this.onTap, this.action});
  final Widget avatar;
  final String name;
  final Level? level;
  final Widget? badges;
  final bool last;
  final VoidCallback? onTap;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final row = Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: tk.border, width: Gs.bw))),
      child: Row(children: [
        avatar,
        const SizedBox(width: Gs.s3),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Flexible(child: Text(name, style: GsText.bodyMedium.copyWith(color: tk.text))), if (level != null) ...[const SizedBox(width: 6), LevelBadge(level: level)]]),
            if (badges != null) ...[const SizedBox(height: 4), badges!],
          ]),
        ),
        if (action != null) ...[const SizedBox(width: Gs.s2), action!],
      ]),
    );
    return onTap == null ? row : GsPressable(onTap: onTap, child: row);
  }
}


/// A 40 px icon-only row button (web `.edit-btn` / `.delete-btn` with a glyph); [danger] = red outline
class IconBtn extends StatelessWidget {
  const IconBtn(this.icon, {super.key, required this.label, required this.onTap, this.danger = false});
  final String icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final b = Theme.of(context).brightness;
    return GsPressable(
      semanticLabel: label,
      onTap: onTap,
      child: Container(
        width: Gs.btnHSm,
        height: Gs.btnHSm,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: danger ? null : tk.surface,
          borderRadius: BorderRadius.circular(Gs.rMd),
          border: Border.all(color: danger ? tk.red : tk.border, width: Gs.bw),
        ),
        child: GsIcon(icon, size: 18, color: danger ? tk.dangerText(b) : tk.text),
      ),
    );
  }
}
