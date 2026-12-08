import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../_contracts.dart';
import '../logic/stats_helpers.dart';

/// js colorFor: the same colour for the same person everywhere
Color uidColor(String uid) => gsAvatarColor(uid);

/// Photo (https or data URL) or a coloured initial; frames are a ring in the frame's colour. "img:" photo references
/// need the image loader of P0 (parity gap: they show the initial for now, the web does the same until loaded).
class RhAvatar extends ConsumerWidget {
  const RhAvatar(this.uid, {super.key, this.size = 32});
  final String uid;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = ref.watch(usersByIdProvider.select((m) => m[uid]));
    final name = userNameOf({uid: ?u}, uid);
    ImageProvider? img;
    final url = u?.avatarUrl;
    if (url != null) {
      if (url.startsWith('https://')) {
        img = NetworkImage(url);
      } else if (url.startsWith('data:image/')) {
        try {
          img = MemoryImage(base64Decode(url.substring(url.indexOf(',') + 1)));
        } catch (_) {}
      }
    }
    return Semantics(label: name, child: ExcludeSemantics(child: GsAvatar(name: name, uid: uid, image: img, size: size, frame: gsFrameFromName(u?.frame))));
  }
}

/// css .me-btn avatar: square, fills its parent, the photo or the initial (15 / 700)
class RhAvatarSquare extends ConsumerWidget {
  const RhAvatarSquare(this.uid, {super.key});
  final String uid;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = ref.watch(usersByIdProvider.select((m) => m[uid]));
    final name = userNameOf({uid: ?u}, uid);
    final url = u?.avatarUrl;
    ImageProvider? img;
    if (url != null && url.startsWith('https://')) img = NetworkImage(url);
    if (url != null && url.startsWith('data:image/')) {
      try {
        img = MemoryImage(base64Decode(url.substring(url.indexOf(',') + 1)));
      } catch (_) {}
    }
    final initial = name.isEmpty ? '?' : String.fromCharCodes(name.runes.take(1)).toUpperCase();
    return Semantics(
      label: name,
      child: ExcludeSemantics(
        child: Container(
          width: double.infinity,
          height: double.infinity,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: uidColor(uid), image: img == null ? null : DecorationImage(image: img, fit: BoxFit.cover)),
          child: img == null ? Text(initial, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)) : null,
        ),
      ),
    );
  }
}

/// Overlapped avatars (js rank-avatars)
class RhAvatarStack extends StatelessWidget {
  const RhAvatarStack(this.uids, {super.key, this.size = 28});
  final List<String> uids;
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size + (uids.length - 1) * size * 0.65,
        height: size,
        child: Stack(children: [for (var i = 0; i < uids.length; i++) Positioned(left: i * size * 0.65, child: RhAvatar(uids[i], size: size))]),
      );
}

/// js .card (GsCard): card fill, 1px border, radius 16, padding 16, shadow
class RhCard extends StatelessWidget {
  const RhCard({super.key, required this.child, this.padding = const EdgeInsets.all(Gs.s4), this.margin = const EdgeInsets.only(bottom: Gs.s3), this.onTap, this.color, this.borderColor});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  @override
  Widget build(BuildContext context) => GsCard(padding: padding, margin: margin, onTap: onTap, color: color, borderColor: borderColor, child: child);
}

/// The page title of the web (icon + 22 / 700 text, css .page-title): 20 above, 14 below
class PageTitle extends StatelessWidget {
  const PageTitle({super.key, required this.icon, required this.text, this.trailing});
  final String icon;
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 0, 14),
      child: Row(children: [
        GsMenuIcon(icon, visual: GsMenuIcon.titleVisual, color: k.accent),
        const SizedBox(width: Gs.s2),
        Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: k.text, fontSize: 20, fontWeight: FontWeight.w700))),
        ?trailing,
      ]),
    );
  }
}

/// css .form-select: a bordered r10 box with the chosen value and a chevron. [label] sits above (css .form-label).
class RhSelect<T> extends StatelessWidget {
  const RhSelect({super.key, required this.value, required this.items, required this.onChanged, this.label, this.leading, this.fieldKey});
  final T value;
  final List<(T, String)> items;
  final ValueChanged<T?> onChanged;
  final String? label;
  final Widget? leading;
  final Key? fieldKey;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final box = Container(
      constraints: const BoxConstraints(minHeight: 46),
      padding: const EdgeInsets.symmetric(horizontal: Gs.s3),
      decoration: BoxDecoration(color: k.inputBg, borderRadius: BorderRadius.circular(Gs.rInput), border: Border.all(color: k.controlBorder, width: Gs.bw)),
      child: Row(children: [
        if (leading != null) ...[leading!, const SizedBox(width: Gs.s3)],
        Expanded(
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              key: fieldKey,
              value: value,
              isExpanded: true,
              dropdownColor: k.card,
              borderRadius: BorderRadius.circular(Gs.rMenu),
              icon: Transform.rotate(angle: 1.5708, child: GsIcon('chevron', size: 18, color: k.textMuted)),
              style: GsText.body.copyWith(color: k.text, fontSize: 16, fontWeight: FontWeight.w600, fontFamily: Gs.fontFamily, fontFamilyFallback: Gs.fontFallback),
              items: [for (final i in items) DropdownMenuItem<T>(value: i.$1, child: Text(i.$2, maxLines: 1, overflow: TextOverflow.ellipsis))],
              onChanged: onChanged,
            ),
          ),
        ),
      ]),
    );
    if (label == null) return box;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(bottom: 4, left: 2), child: Text(label!, style: GsText.formLabel.copyWith(color: k.textMuted, fontWeight: FontWeight.w500))),
      box,
    ]);
  }
}

/// js calPageHtml (v288): a calendar page with the month and the year on the top band, the day big, the weekday under it.
/// [onGradient] = the glass version on the gradient "Next session" card (.home-next-date).
class CalPage extends StatelessWidget {
  const CalPage(this.iso, {super.key, this.width = 69, this.onGradient = false});
  final String iso;
  final double width;
  final bool onGradient;

  @override
  Widget build(BuildContext context) {
    final d = DateTime.tryParse('${iso}T00:00:00');
    if (d == null) return const SizedBox.shrink();
    final k = AppTokens.of(context);
    final lang = context.lang;
    final lao = lang == 'la';
    final wd = weekdayShortOf(d.weekday % 7, lang: lang);
    final mon = '${monthShortOf(d.month - 1, lang: lang)} ${d.year}';
    final fg = onGradient ? Colors.white : k.text;
    final muted = onGradient ? Colors.white : k.textMuted;
    return Semantics(
      label: '$wd ${fmtDateIso(iso, lang: lang)}',
      child: ExcludeSemantics(
        child: Container(
          key: const ValueKey('calPage'),
          width: width,
          decoration: BoxDecoration(
            color: onGradient ? Colors.white.withValues(alpha: .2) : k.bg,
            borderRadius: BorderRadius.circular(onGradient ? Gs.rMd : Gs.rInput),
            border: onGradient ? null : Border.all(color: k.border, width: Gs.bw),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: double.infinity,
              color: onGradient ? Colors.white.withValues(alpha: .28) : k.primary,
              padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 2),
              child: Text(lao ? mon : mon.toUpperCase(),
                  key: const ValueKey('calMonthYear'), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: lao ? 0 : .42)),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('${d.day}', style: TextStyle(color: fg, fontSize: 22, fontWeight: FontWeight.w800, height: 1)),
            ),
            Padding(padding: const EdgeInsets.only(top: 3, bottom: 6), child: Text(lao ? wd : wd.toUpperCase(), style: TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w700))),
          ]),
        ),
      ),
    );
  }
}

/// The wins/losses text of a rating change: up arrow or down arrow with the size, a dash for no change
class TrendText extends StatelessWidget {
  const TrendText(this.delta, {super.key, this.dash = true});

  /// null = no marker at all
  final int? delta;
  final bool dash;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final d = delta;
    if (d == null) return Text('–', style: TextStyle(color: k.textMuted, fontSize: 12));
    if (d == 0) return Text('–', style: TextStyle(color: k.textMuted, fontSize: 12));
    return Text('${d > 0 ? '▲ ' : '▼ '}${d.abs()}', style: TextStyle(color: d > 0 ? k.stSettled : k.red, fontSize: 12, fontWeight: FontWeight.w700));
  }
}

/// Segmented control (js .seg / .dash-tab). Segments grow with their label like the web (flex 1 1 auto), so "This month" is not cut
/// when "All" sits beside it. [tabs] = the dash-tab look (muted labels, primary active r10); else .seg (r9).
class SegChips<T> extends StatelessWidget {
  const SegChips({super.key, required this.value, required this.options, required this.onChanged, this.tabs = false});
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;
  final bool tabs;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Container(
      padding: const EdgeInsets.all(Gs.s1),
      decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: k.border, width: Gs.bw)),
      child: Row(children: [
        for (final o in options) ...[
          if (o != options.first) const SizedBox(width: Gs.s1),
          Expanded(
            flex: tabs ? (o.$2.runes.length < 4 ? 4 : o.$2.runes.length) : 1,
            child: Semantics(
              button: true,
              selected: o.$1 == value,
              child: GsPressable(
                onTap: () => onChanged(o.$1),
                child: AnimatedContainer(
                  duration: Gs.dur,
                  alignment: Alignment.center,
                  padding: tabs ? const EdgeInsets.symmetric(horizontal: Gs.s2, vertical: Gs.s2) : const EdgeInsets.symmetric(horizontal: Gs.s2, vertical: 9),
                  decoration: BoxDecoration(color: o.$1 == value ? k.primary : Colors.transparent, borderRadius: BorderRadius.circular(tabs ? Gs.rInput : Gs.rSeg)),
                  child: Text(o.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: (tabs ? GsText.tab : GsText.seg).copyWith(color: o.$1 == value ? Colors.white : (tabs ? k.textMuted : k.textSecondary), fontWeight: o.$1 == value ? FontWeight.w600 : (tabs ? FontWeight.w500 : FontWeight.w600))),
                ),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}

/// Line chart of numbers (js _sparkline); [startHollow] draws the first dot hollow, a dashed [baseline] is optional
class SparkChart extends StatelessWidget {
  const SparkChart(this.vals, {super.key, this.height = 70, this.startHollow = false, this.baseline, this.area = false, this.ringLast = false});
  final List<double> vals;
  final double height;
  final bool startHollow;
  final double? baseline;
  final bool area;
  final bool ringLast;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _SparkPainter(vals, k.accent, k.card, startHollow, baseline, area, ringLast, k.textMuted)),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.vals, this.color, this.bg, this.startHollow, this.baseline, this.area, this.ringLast, this.muted);
  final List<double> vals;
  final Color color;
  final Color bg;
  final bool startHollow;
  final double? baseline;
  final bool area;
  final bool ringLast;
  final Color muted;

  @override
  void paint(Canvas canvas, Size size) {
    if (vals.length < 2) return;
    const pad = 8.0;
    final w = size.width - pad * 2, h = size.height - pad * 2;
    final all = [...vals, ?baseline];
    final lo = all.reduce(math.min) - 10, hi = all.reduce(math.max) + 10;
    Offset pt(int i) => Offset(pad + i * w / (vals.length - 1), pad + h - (vals[i] - lo) / (hi - lo) * h);
    final path = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < vals.length; i++) {
      path.lineTo(pt(i).dx, pt(i).dy);
    }
    if (baseline != null) {
      final y = pad + h - (baseline! - lo) / (hi - lo) * h;
      final p = Paint()..color = muted.withValues(alpha: 0.5)..strokeWidth = 1;
      for (double x = pad; x < pad + w; x += 8) {
        canvas.drawLine(Offset(x, y), Offset(math.min(x + 4, pad + w), y), p);
      }
    }
    if (area) {
      final a = Path.from(path)..lineTo(pt(vals.length - 1).dx, size.height)..lineTo(pt(0).dx, size.height)..close();
      canvas.drawPath(a, Paint()..color = color.withValues(alpha: 0.14));
    }
    canvas.drawPath(path, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 2..strokeJoin = StrokeJoin.round);
    for (var i = 0; i < vals.length; i++) {
      final o = pt(i);
      if (startHollow && i == 0) {
        canvas.drawCircle(o, 3.5, Paint()..color = bg);
        canvas.drawCircle(o, 3.5, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.6);
      } else {
        canvas.drawCircle(o, i == vals.length - 1 && ringLast ? 3.4 : 2.6, Paint()..color = color);
      }
    }
    if (ringLast) canvas.drawCircle(pt(vals.length - 1), 6, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.4);
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.vals != vals || old.color != color;
}

/// js pillHtml: a small coloured tag (GsPill). [color] picks the nearest tone.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, required this.color});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final tone = color == k.blue
        ? GsPillTone.blue
        : color == k.orange
            ? GsPillTone.orange
            : color == k.red
                ? GsPillTone.red
                : color == k.stSettled
                    ? GsPillTone.green
                    : color == k.accent || color == k.primary
                        ? GsPillTone.teal
                        : GsPillTone.gray;
    return GsPill(text, tone: tone);
  }
}

/// Section title (js section-title, GsSectionTitle)
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => GsSectionTitle(text);
}

/// Empty state (js empty-state, GsEmpty)
class EmptyBox extends StatelessWidget {
  const EmptyBox(this.text, {super.key, this.icon = 'ranking', this.action});
  final String text;
  final String icon;
  final Widget? action;
  @override
  Widget build(BuildContext context) => GsEmpty(title: text, icon: icon, action: action);
}

/// Bottom sheet on the ROOT navigator (like the web, it covers the header and the bar): css .lg-sheet, radius 18 top, grab handle,
/// title row with an icon plate and a close circle. Full sheets (Progress, badges, help) sit on the page colour so their cards
/// stand out; the short ones (group switcher) use the card fill. [builder] gets a Material above it (ListTile works).
Future<T?> showRhSheet<T>(BuildContext context, {required String title, required Widget Function(BuildContext) builder, String? icon, bool full = true}) {
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: false,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x80000000),
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (ctx) {
      final k = AppTokens.of(ctx);
      final mq = MediaQuery.of(ctx);
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: mq.size.height * (full ? 0.92 : 0.7)),
        child: Material(
          color: full ? k.bg : k.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: EdgeInsets.only(top: 10, bottom: mq.padding.bottom + mq.viewInsets.bottom),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 40, height: 4, margin: const EdgeInsets.only(bottom: Gs.s3), decoration: BoxDecoration(color: k.border, borderRadius: BorderRadius.circular(2))),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 14, Gs.s2),
                child: Row(children: [
                  if (icon != null) ...[GsIcon.auto(icon, size: 16), const SizedBox(width: Gs.s3)],
                  Expanded(child: Text(title, style: GsText.sheetTitle.copyWith(color: k.text))),
                  Tooltip(
                    message: ctx.t('close'),
                    child: GsPressable(
                      onTap: () => Navigator.of(ctx).pop(),
                      child: Padding(padding: const EdgeInsets.all(5), child: Container(width: 24, height: 24, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: k.chipBg), child: GsIcon('close', size: 12, color: k.textSecondary))),
                    ),
                  ),
                ]),
              ),
              Flexible(child: builder(ctx)),
            ]),
          ),
        ),
      );
    },
  );
}

/// Very small renderer for the few i18n strings that hold HTML (<p>, <b>, <i>, <br>, <ul><li>)
class HtmlLite extends StatelessWidget {
  const HtmlLite(this.html, {super.key});
  final String html;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final blocks = html.split(RegExp(r'</p>|<br\s*/?>|</li>')).map((s) => s.replaceAll(RegExp(r'<(p|ul|/ul|li)[^>]*>'), '').trim()).where((s) => s.isNotEmpty);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final b in blocks)
        Padding(padding: const EdgeInsets.only(bottom: 10), child: Text.rich(_spans(b, TextStyle(color: k.textSecondary, fontSize: 14, height: 1.4)))),
    ]);
  }

  TextSpan _spans(String s, TextStyle base) {
    final out = <InlineSpan>[];
    var bold = false;
    for (final part in s.split(RegExp(r'(?=<)|(?<=>)'))) {
      if (part == '<b>' || part == '<strong>') {
        bold = true;
      } else if (part == '</b>' || part == '</strong>') {
        bold = false;
      } else if (part.startsWith('<') && part.endsWith('>')) {
        continue;
      } else if (part.isNotEmpty) {
        out.add(TextSpan(text: part.replaceAll('&amp;', '&').replaceAll('&nbsp;', ' '), style: bold ? base.copyWith(fontWeight: FontWeight.w700, color: base.color) : base));
      }
    }
    return TextSpan(children: out);
  }
}

/// Re-exported so screens need one import
RankSlice sliceOf(int i) => RankSlice.row(i);
