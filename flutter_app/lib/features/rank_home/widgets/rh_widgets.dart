import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../_contracts.dart';
import '../logic/stats_helpers.dart';

/// js app.js COLORS
const List<Color> _avatarColors = [
  Color(0xFF4F46E5), Color(0xFF059669), Color(0xFFD97706), Color(0xFFDC2626),
  Color(0xFF7C3AED), Color(0xFF0891B2), Color(0xFFDB2777), Color(0xFF65A30D),
];

/// js colorFor: the same colour for the same person everywhere
Color uidColor(String uid) {
  var h = 0;
  for (final c in uid.codeUnits) {
    h = (h * 31 + c) & 0xFFFFFFFF;
  }
  return _avatarColors[h % _avatarColors.length];
}

/// Map a web icon name (js icons.js) to a Material icon
IconData rhIcon(String name) => switch (name) {
      'dashboard' => Icons.dashboard_outlined,
      'sessions' => Icons.event_note_outlined,
      'ranking' => Icons.leaderboard_outlined,
      'globe' => Icons.public,
      'settings' => Icons.settings_outlined,
      'bell' => Icons.notifications_none,
      'polls' || 'vote' => Icons.how_to_vote_outlined,
      'users' => Icons.groups_outlined,
      'clock' => Icons.schedule,
      'lock' => Icons.lock_outline,
      'check' => Icons.check_circle_outline,
      'close' => Icons.close,
      'wallet' => Icons.account_balance_wallet_outlined,
      'bill' => Icons.receipt_long_outlined,
      'court' => Icons.sports_tennis,
      'chart' => Icons.show_chart,
      'medal' => Icons.military_tech_outlined,
      'crown' => Icons.emoji_events_outlined,
      'shuttle' => Icons.sports_tennis,
      'scoreboard' => Icons.scoreboard_outlined,
      'pin' => Icons.place_outlined,
      'add' => Icons.add,
      'chevron' => Icons.chevron_right,
      'trash' => Icons.delete_outline,
      'shareOut' => Icons.ios_share,
      'manual' => Icons.edit_note,
      'other' => Icons.storefront_outlined,
      'trophy' => Icons.emoji_events_outlined,
      _ => Icons.circle_outlined,
    };

/// Photo (https or data URL) or a coloured initial; frames are a ring in the frame's colour. "img:" photo references
/// need the image loader of P0 (parity gap: they show the initial for now, the web does the same until loaded).
class RhAvatar extends ConsumerWidget {
  const RhAvatar(this.uid, {super.key, this.size = 32});
  final String uid;
  final double size;

  static const _frameColors = {'gold': Color(0xFFF5B301), 'court': Color(0xFF16A34A), 'neon': Color(0xFF22D3EE), 'dash': Color(0xFFE2E8F0)};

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
    final initial = name.isEmpty ? '?' : String.fromCharCodes(name.runes.take(1)).toUpperCase();
    Widget inner = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: uidColor(uid), image: img == null ? null : DecorationImage(image: img, fit: BoxFit.cover)),
      child: img == null ? Text(initial, style: TextStyle(color: Colors.white, fontSize: size * 0.42, fontWeight: FontWeight.w700)) : null,
    );
    final fr = _frameColors[u?.frame];
    if (fr != null && size >= 22) {
      final r = math.max(2.0, (size * 0.075).roundToDouble());
      inner = Container(padding: EdgeInsets.all(r), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: fr, width: r)), child: inner);
    }
    return Semantics(label: name, child: ExcludeSemantics(child: inner));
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

/// js .card
class RhCard extends StatelessWidget {
  const RhCard({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.margin = const EdgeInsets.only(bottom: 12), this.onTap});
  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Padding(
      padding: margin,
      child: Material(
        color: k.card,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            padding: padding,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: k.border)),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// js calPageHtml (v288): a calendar page with the month and the year on the top band, the day big, the weekday under it
class CalPage extends StatelessWidget {
  const CalPage(this.iso, {super.key, this.width = 64});
  final String iso;
  final double width;

  @override
  Widget build(BuildContext context) {
    final d = DateTime.tryParse('${iso}T00:00:00');
    if (d == null) return const SizedBox.shrink();
    final k = AppTokens.of(context);
    final lang = context.lang;
    final wd = weekdayShortOf(d.weekday % 7, lang: lang);
    return Semantics(
      label: '$wd ${fmtDateIso(iso, lang: lang)}',
      child: ExcludeSemantics(
        child: Container(
          key: const ValueKey('calPage'),
          width: width,
          decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: k.border)),
          clipBehavior: Clip.antiAlias,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: double.infinity,
              color: k.primary,
              padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
              child: Text('${monthShortOf(d.month - 1, lang: lang)} ${d.year}',
                  key: const ValueKey('calMonthYear'), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('${d.day}', style: TextStyle(color: k.text, fontSize: 26, fontWeight: FontWeight.w800, height: 1.1)),
            ),
            Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(wd, style: TextStyle(color: k.textMuted, fontSize: 12))),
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

/// Equal-width segmented control (js ma-seg)
class SegChips<T> extends StatelessWidget {
  const SegChips({super.key, required this.value, required this.options, required this.onChanged});
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: k.chipBg, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        for (final o in options)
          Expanded(
            child: Semantics(
              button: true,
              selected: o.$1 == value,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(o.$1),
                child: AnimatedContainer(
                  duration: Gs.durFast,
                  alignment: Alignment.center,
                  constraints: const BoxConstraints(minHeight: 36),
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  decoration: BoxDecoration(color: o.$1 == value ? k.primary : Colors.transparent, borderRadius: BorderRadius.circular(9)),
                  child: Text(o.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: o.$1 == value ? Colors.white : k.textSecondary)),
                ),
              ),
            ),
          ),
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

/// js pillHtml: a small coloured tag
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, required this.color});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999), border: Border.all(color: color.withValues(alpha: 0.5))),
        child: Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
      );
}

/// Section title (js settings-section)
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
        child: Text(text, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTokens.of(context).textSecondary)),
      );
}

/// Empty state (js empty-state)
class EmptyBox extends StatelessWidget {
  const EmptyBox(this.text, {super.key, this.icon = 'ranking', this.action});
  final String text;
  final String icon;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(rhIcon(icon), size: 44, color: k.textMuted),
        const SizedBox(height: 8),
        Text(text, textAlign: TextAlign.center, style: TextStyle(color: k.textSecondary)),
        if (action != null) ...[const SizedBox(height: 10), action!],
      ]),
    );
  }
}

/// A bottom sheet with a grab handle and a title row with a close button (js sheet + lg-head)
Future<T?> showRhSheet<T>(BuildContext context, {required String title, required Widget Function(BuildContext) builder, IconData? icon, bool full = true}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppTokens.of(context).surface,
    builder: (ctx) {
      final k = AppTokens.of(ctx);
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * (full ? 0.92 : 0.7)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
            child: Row(children: [
              if (icon != null) ...[Icon(icon, size: 18, color: k.text), const SizedBox(width: 6)],
              Expanded(child: Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: k.text))),
              IconButton(tooltip: ctx.t('close'), icon: const Icon(Icons.close), onPressed: () => Navigator.of(ctx).pop()),
            ]),
          ),
          Flexible(child: builder(ctx)),
        ]),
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
