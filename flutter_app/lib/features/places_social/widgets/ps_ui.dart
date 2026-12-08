// Small web-parity pieces this package needs on top of core/ui: community banner + title, scrolling tab strip, tag, pill
// select, search box, icon-only row buttons. All colours come from AppTokens; the community pink is the one zone colour
// of the web CSS (.public-banner), not a palette token.
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/gs_text_util.dart';
import '../../../core/ui/ui.dart';

/// css `.public-banner`: globe + line on a pink tint, radius 10, 12/600.
class PsBanner extends StatelessWidget {
  const PsBanner(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = dark ? const Color(0xFFF472B6) : const Color(0xFFBE185D);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: const Color(0xFFDB2777).withValues(alpha: .12), borderRadius: BorderRadius.circular(Gs.rInput)),
      child: Row(children: [
        GsIcon('globe', size: 14, color: c),
        const SizedBox(width: 6),
        Expanded(child: Text(text, style: GsText.pill.copyWith(letterSpacing: 0, color: c))),
      ]),
    );
  }
}

/// css `.me-title`: accent glyph + 20/700 title, margin 2 2 14.
class PsTitle extends StatelessWidget {
  const PsTitle(this.text, {super.key, this.icon});
  final String text;
  final String? icon;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 34),
      margin: const EdgeInsets.fromLTRB(2, 2, 2, 14),
      child: Row(children: [
        if (icon != null) ...[GsIcon(icon!, size: 26, color: tk.accent), const SizedBox(width: Gs.s2)],
        Expanded(child: Text(text, style: const TextStyle(fontSize: Gs.tLg, fontWeight: FontWeight.w700).copyWith(color: tk.text))),
      ]),
    );
  }
}

/// css `#publicTabs` / `.tabs-scroll`: a horizontally scrolling row of `.dash-tab` buttons (no track), gap 8. The picked
/// tab is scrolled into view.
class PsTabStrip<T> extends StatefulWidget {
  const PsTabStrip({super.key, required this.tabs, required this.value, required this.onChanged, this.small = false});
  final Map<T, String> tabs;
  final T value;
  final ValueChanged<T> onChanged;

  /// the config strip uses smaller chips
  final bool small;

  @override
  State<PsTabStrip<T>> createState() => _PsTabStripState<T>();
}

class _PsTabStripState<T> extends State<PsTabStrip<T>> {
  final Map<T, GlobalKey> _keys = {};

  GlobalKey _key(T k) => _keys.putIfAbsent(k, GlobalKey.new);

  void _reveal() {
    final c = _key(widget.value).currentContext;
    if (c != null) Scrollable.ensureVisible(c, duration: Gs.dur, curve: Gs.easeOut, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _reveal() : null);
  }

  @override
  void didUpdateWidget(PsTabStrip<T> old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _reveal() : null);
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final e in widget.tabs.entries) ...[
            if (e.key != widget.tabs.keys.first) const SizedBox(width: Gs.s2),
            GsPressable(
              key: _key(e.key),
              onTap: () => widget.onChanged(e.key),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: widget.small ? 10 : 12, vertical: 8),
                decoration: BoxDecoration(color: e.key == widget.value ? tk.primary : Colors.transparent, borderRadius: BorderRadius.circular(Gs.rInput)),
                child: Text(e.value, softWrap: false, style: GsText.tab.copyWith(color: e.key == widget.value ? Colors.white : tk.textMuted)),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

/// css `.tag`: a small outlined pill on --surface (game card facts). [accent] = `.tag.mode-competition`.
class PsTag extends StatelessWidget {
  const PsTag(this.text, {super.key, this.icon, this.accent = false});
  final String text;
  final String? icon;
  final bool accent;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final fg = accent ? tk.accentText(Theme.of(context).brightness) : tk.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: tk.surface, borderRadius: BorderRadius.circular(Gs.rPill), border: Border.all(color: accent ? tk.primaryLight : tk.border)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[GsIcon(icon!, size: 12, color: fg), const SizedBox(width: 4)],
        Flexible(child: Text(text, overflow: TextOverflow.ellipsis, style: GsText.small.copyWith(color: fg))),
      ]),
    );
  }
}

/// css `.form-select`: input look with a chevron. [pill] = the community city filter (`.filter-bar .form-select`).
class PsSelect<T> extends StatelessWidget {
  const PsSelect({super.key, required this.value, required this.items, required this.onChanged, this.pill = false, this.label, this.icon});
  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;
  final bool pill;
  final String? label;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final box = Container(
      constraints: pill ? const BoxConstraints(minWidth: 150) : null,
      padding: EdgeInsets.fromLTRB(pill ? 14 : 12, 2, pill ? 10 : 12, 2),
      decoration: BoxDecoration(color: tk.inputBg, borderRadius: BorderRadius.circular(pill ? Gs.rPill : Gs.rInput), border: Border.all(color: tk.fieldBorder)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: items.containsKey(value) ? value : null,
          isExpanded: !pill,
          isDense: true,
          dropdownColor: tk.card,
          borderRadius: BorderRadius.circular(Gs.rMenu),
          icon: Transform.rotate(angle: 1.5708, child: GsIcon('chevron', size: 14, color: tk.textMuted)),
          style: Theme.of(context).textTheme.bodyMedium!.merge(pill ? GsText.body : GsText.input).copyWith(color: tk.text),
          items: [for (final e in items.entries) DropdownMenuItem<T>(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
          onChanged: (v) {
            if (v is T) onChanged(v);
          },
        ),
      ),
    );
    final field = pill ? Align(alignment: Alignment.centerLeft, child: IntrinsicWidth(child: box)) : box;
    if (label == null) return field;
    return Padding(
      padding: const EdgeInsets.only(bottom: Gs.groupGap),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(label!, style: GsText.formLabel.copyWith(color: tk.textSecondary))),
        field,
      ]),
    );
  }
}

/// css `.mf-search`: --input-bg box radius 12 with a muted glyph and a borderless field.
class PsSearchField extends StatelessWidget {
  const PsSearchField({super.key, this.controller, this.hint, this.onChanged, this.icon = 'filter'});
  final TextEditingController? controller;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final String icon;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: Gs.s3),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(color: tk.inputBg, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: tk.border)),
      child: Row(children: [
        GsIcon(icon, size: 18, color: tk.textMuted),
        Expanded(
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            style: GsText.input.copyWith(color: tk.text),
            cursorColor: tk.accent,
            decoration: InputDecoration(
              hintText: hint,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            ),
          ),
        ),
      ]),
    );
  }
}

/// css `.edit-btn` / `.delete-btn` as the icon-only 40 px row buttons (pencil, trash).
class PsIconBtn extends StatelessWidget {
  const PsIconBtn(this.icon, {super.key, this.onTap, this.danger = false, this.tooltip});
  final String icon;
  final VoidCallback? onTap;
  final bool danger;
  final String? tooltip;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final b = Theme.of(context).brightness;
    final c = danger ? tk.dangerText(b) : tk.textSecondary;
    final btn = GsPressable(
      onTap: onTap,
      semanticLabel: tooltip,
      child: Container(
        width: Gs.btnHSm,
        height: Gs.btnHSm,
        alignment: Alignment.center,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: danger ? tk.red : tk.border)),
        child: GsIcon(icon, size: 18, color: c),
      ),
    );
    return tooltip == null ? btn : Tooltip(message: tooltip!, child: btn);
  }
}

/// css `.rc-add` / the config add buttons: dashed outline add button (radius 12, 13/700). [muted] = the neutral grey look of
/// "+ Add Court" (secondary text on a --control-border dash); default = accent.
class PsDashedAdd extends StatelessWidget {
  const PsDashedAdd(this.label, {super.key, this.onTap, this.icon, this.expand = true, this.muted = false});
  final String label;
  final VoidCallback? onTap;
  final String? icon;
  final bool expand;
  final bool muted;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final c = muted ? tk.textSecondary : tk.accentText(Theme.of(context).brightness);
    return GsPressable(
      onTap: onTap,
      child: CustomPaint(
        painter: _Dashed(muted ? tk.controlBorder : c, Gs.rMd),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          width: expand ? double.infinity : null,
          alignment: Alignment.center,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[GsIcon(icon!, size: 20, color: c), const SizedBox(width: 10)],
            Flexible(child: Text(label, textAlign: TextAlign.center, style: GsText.btn.copyWith(fontSize: Gs.tMd, fontWeight: muted ? FontWeight.w500 : FontWeight.w700, color: c))),
          ]),
        ),
      ),
    );
  }
}

/// css `.card-title` with its icon plate: a small rounded accent plate holding a white glyph, then the UPPERCASE accent title.
class PsCardTitle extends StatelessWidget {
  const PsCardTitle(this.text, {super.key, this.icon, this.trailing});
  final String text;
  final String? icon;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gs.s3),
      child: Row(children: [
        if (icon != null) ...[
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [tk.accent, tk.primary]),
            ),
            child: GsIcon(icon!, size: 14, color: Colors.white),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(child: Text(hasLao(text) ? text : text.toUpperCase(), style: (hasLao(text) ? GsText.lao(GsText.cardTitle) : GsText.cardTitle).copyWith(color: tk.accentText(Theme.of(context).brightness)))),
        ?trailing,
      ]),
    );
  }
}

/// A hairline row of a card list (css `.item-row` / `.cm-row`): content, with a border below except on the last one.
class PsRow extends StatelessWidget {
  const PsRow({super.key, required this.child, this.last = false, this.onTap, this.padding = const EdgeInsets.symmetric(vertical: 10)});
  final Widget child;
  final bool last;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final box = Container(padding: padding, decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: tk.border))), child: child);
    return onTap == null ? box : GsPressable(onTap: onTap, child: box);
  }
}

class _Dashed extends CustomPainter {
  _Dashed(this.color, this.r);
  final Color color;
  final double r;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(.75), Radius.circular(r)));
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 4), p);
        d += 7;
      }
    }
  }

  @override
  bool shouldRepaint(_Dashed o) => o.color != color || o.r != r;
}

/// css `.cm-ic`: 34 px round chip with a glyph (court / restaurant rows).
class PsRoundIcon extends StatelessWidget {
  const PsRoundIcon(this.icon, {super.key, this.off = false, this.size = 34});
  final String icon;
  final bool off;
  final double size;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: tk.chipBg, shape: BoxShape.circle),
      child: GsIcon(icon, size: size * .5, color: off ? tk.textMuted : tk.accent),
    );
  }
}

/// A round loading spinner in the accent colour
class PsSpinner extends StatelessWidget {
  const PsSpinner({super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(Gs.s5),
        child: Center(child: CircularProgressIndicator(color: AppTokens.of(context).accent, strokeWidth: 3)),
      );
}

/// Muted `.form-hint` line (12px)
class PsHint extends StatelessWidget {
  const PsHint(this.text, {super.key, this.top = 4});
  final String text;
  final double top;
  @override
  Widget build(BuildContext context) => Padding(padding: EdgeInsets.only(top: top), child: Text(text, style: GsText.small.copyWith(color: AppTokens.of(context).textMuted)));
}

/// css `.tgl`: the 50 x 30 switch (--border track, --primary when on, white knob).
class PsToggle extends StatelessWidget {
  const PsToggle({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return GsPressable(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: AnimatedContainer(
        duration: Gs.dur,
        curve: Gs.easeOut,
        width: 50,
        height: 30,
        decoration: BoxDecoration(color: value ? tk.primary : tk.border, borderRadius: BorderRadius.circular(15)),
        child: AnimatedAlign(
          duration: Gs.dur,
          curve: Gs.easeOut,
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 24,
            height: 24,
            margin: const EdgeInsets.all(3),
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x4D000000), offset: Offset(0, 1), blurRadius: 3)]),
          ),
        ),
      ),
    );
  }
}

/// A label (+ optional hint) with a [PsToggle] on the right (settings rows, form flags).
class PsSwitchRow extends StatelessWidget {
  const PsSwitchRow({super.key, required this.title, this.subtitle, required this.value, required this.onChanged, this.leading});
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget? leading;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        if (leading != null) ...[leading!, const SizedBox(width: Gs.s3)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: GsText.body.copyWith(fontWeight: FontWeight.w600, color: tk.text)),
            if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(subtitle!, style: GsText.small.copyWith(color: tk.textMuted))),
          ]),
        ),
        const SizedBox(width: Gs.s3),
        PsToggle(value: value, onChanged: onChanged),
      ]),
    );
  }
}

/// css `.more-details`: an accent "title ▸" summary that opens its children.
class PsMore extends StatefulWidget {
  const PsMore({super.key, required this.title, required this.children, this.initiallyOpen = false});
  final String title;
  final List<Widget> children;
  final bool initiallyOpen;
  @override
  State<PsMore> createState() => _PsMoreState();
}

class _PsMoreState extends State<PsMore> {
  late bool open = widget.initiallyOpen;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final c = tk.accentText(Theme.of(context).brightness);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      GsPressable(
        onTap: () => setState(() => open = !open),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Flexible(child: Text(widget.title, style: GsText.body.copyWith(fontWeight: FontWeight.w600, color: c))),
            const SizedBox(width: 4),
            Transform.rotate(angle: open ? 1.5708 : 0, child: GsIcon('chevron', size: 14, color: c)),
          ]),
        ),
      ),
      if (open) ...widget.children,
      const SizedBox(height: Gs.s2),
    ]);
  }
}

/// The title of a sheet or form (css `.modal-title` 18/700) left aligned.
class PsFormTitle extends StatelessWidget {
  const PsFormTitle(this.text, {super.key, this.hint});
  final String text;
  final String? hint;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gs.s3),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text, style: GsText.modalTitle.copyWith(color: tk.text)),
        if (hint != null) PsHint(hint!, top: 6),
      ]),
    );
  }
}

/// css `.breadcrumb`: accent links with a dim chevron between them, the current page last in --text-secondary.
class PsCrumbs extends StatelessWidget {
  const PsCrumbs(this.parts, {super.key, this.routes = const []});

  /// labels, last = current page
  final List<String> parts;

  /// route per link (same length as parts - 1; null = not tappable)
  final List<VoidCallback?> routes;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final accent = tk.accentText(Theme.of(context).brightness);
    final kids = <Widget>[];
    for (var i = 0; i < parts.length; i++) {
      final last = i == parts.length - 1;
      final txt = Text(parts[i], style: GsText.body.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: last ? tk.textSecondary : accent));
      kids.add(last || i >= routes.length || routes[i] == null ? txt : GsPressable(onTap: routes[i], child: txt));
      if (!last) kids.add(Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: GsIcon('chevron', size: 12, color: tk.textDim)));
    }
    return Padding(padding: const EdgeInsets.fromLTRB(4, 4, 4, 14), child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: kids));
  }
}

/// css `.slot-empty`: a 26 px circle with a 2 px dashed --border ring (a free place in a game)
class PsSlot extends StatelessWidget {
  const PsSlot({super.key, this.size = 26});
  final double size;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _SlotPainter(AppTokens.of(context).border));
}

class _SlotPainter extends CustomPainter {
  _SlotPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = Gs.bwStrong;
    final path = Path()..addOval((Offset.zero & size).deflate(1));
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 6) {
        canvas.drawPath(m.extractPath(d, d + 3.5), p);
      }
    }
  }

  @override
  bool shouldRepaint(_SlotPainter o) => o.color != color;
}
