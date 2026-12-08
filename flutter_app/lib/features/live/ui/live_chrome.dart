import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';

// The full-bleed live score paints on the two team gradients, not on the theme surface, so its controls use the fixed
// colours of the web css (.ls-mid-btn, .ls-pill, .ls-menu ...). They are the same in light and dark. Team colours come
// from core LiveColors; everything else here is white / black at the alphas of the web css.

/// rgba(15,27,45,.85): history / gear / pill / swap buttons on the seam
const Color kLsDark = Color(0xD90F1B2D);

/// rgba(15,27,45,.55): Exit / Take over buttons
const Color kLsDarkSoft = Color(0x8C0F1B2D);

/// rgba(15,27,45,.75): the sync pill
const Color kLsSyncBg = Color(0xBF0F1B2D);

/// .ls-menu panel and tiles
const Color kLsMenuBg = Color(0xFF0E0E0E);
const Color kLsMenuTile = Color(0xFF2B2B2B);

/// swap button "on" (sides swapped) and "Change ends" Swap button
const Color kLsSwapOn = Color(0xFF0EA5E9);

/// game point label text
const Color kLsGpText = Color(0xFFB45309);

/// medal tile at game over
const Color kLsGold = Color(0xFFF59E0B);

/// css `@media (max-width: 767px), (max-height: 500px)`: phones show the minimal score screen
bool lsPhone(BuildContext c) {
  final s = MediaQuery.sizeOf(c);
  return s.width < 768 || s.height < 500;
}

/// css landscape (tablet / phone on its side): halves side by side
bool lsWide(BuildContext c) => MediaQuery.orientationOf(c) == Orientation.landscape && MediaQuery.sizeOf(c).width >= 560;

double lsClamp(double v, double lo, double hi) => math.min(math.max(v, lo), hi);

/// css `.ls-score` font size: min(39.6vh, 44vw, 209px) portrait, min(70vh, 28.6vw, 396px) landscape
double lsScoreSize(BuildContext c) {
  final s = MediaQuery.sizeOf(c);
  if (lsWide(c)) {
    final h = s.height <= 480 ? 63.8 : 70.0;
    return math.min(math.min(s.height * h / 100, s.width * .286), s.height <= 480 ? 242 : 396);
  }
  return math.min(math.min(s.height * .396, s.width * .44), 209);
}

/// css `.ls-mid-btn`: 48 round, dark glass, soft shadow. [size] 56 = the swap button (2px white ring)
class LsMidButton extends StatelessWidget {
  const LsMidButton({super.key, required this.child, required this.onPressed, this.tooltip, this.size = 48, this.ring = false, this.on = false});
  final Widget child;
  final VoidCallback onPressed;
  final String? tooltip;
  final double size;
  final bool ring;
  final bool on;

  @override
  Widget build(BuildContext context) {
    Widget b = GsPressable(
      onTap: onPressed,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? kLsSwapOn : kLsDark,
          shape: BoxShape.circle,
          border: ring ? Border.all(color: on ? Colors.white : const Color(0x8CFFFFFF), width: 2) : null,
          boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 14, offset: Offset(0, 4))],
        ),
        child: IconTheme(data: const IconThemeData(color: Colors.white), child: child),
      ),
    );
    if (tooltip != null) b = Semantics(button: true, label: tooltip, excludeSemantics: true, child: Tooltip(message: tooltip!, child: b));
    return b;
  }
}

/// css `.ls-pill`: dark capsule with the game label
class LsPill extends StatelessWidget {
  const LsPill(this.text, {super.key, this.textKey});
  final String text;
  final Key? textKey;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: const BoxDecoration(color: kLsDark, borderRadius: BorderRadius.all(Radius.circular(999)), boxShadow: [BoxShadow(color: Color(0x59000000), blurRadius: 14, offset: Offset(0, 4))]),
        child: Text(text, key: textKey, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
      );
}

/// js `_lsSwapIcon`: two arrows, stroke 2.4
class LsSwapIcon extends StatelessWidget {
  const LsSwapIcon({super.key, this.size = 28, this.color = Colors.white});
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _SwapPainter(color));
}

class _SwapPainter extends CustomPainter {
  _SwapPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final k = s.width / 24;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 * k
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(4 * k, 8 * k)
      ..lineTo(19 * k, 8 * k)
      ..moveTo(15 * k, 4 * k)
      ..lineTo(19 * k, 8 * k)
      ..lineTo(15 * k, 12 * k)
      ..moveTo(20 * k, 16 * k)
      ..lineTo(5 * k, 16 * k)
      ..moveTo(9 * k, 12 * k)
      ..lineTo(5 * k, 16 * k)
      ..lineTo(9 * k, 20 * k);
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(_SwapPainter old) => old.color != color;
}

/// css `.ls-gp span`: white capsule, amber text
class LsGamePoint extends StatelessWidget {
  const LsGamePoint(this.text, {super.key, this.textKey});
  final String text;
  final Key? textKey;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.all(Radius.circular(999))),
        child: Text(text, key: textKey, style: const TextStyle(color: kLsGpText, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: .5)),
      );
}

/// Vertical centre of the seam (css `.ls-mid` top: 50%; landscape: along the bottom)
class LsMidRow extends StatelessWidget {
  const LsMidRow({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final row = Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(width: 10), if (children[i] is LsPill) Flexible(child: children[i]) else children[i]],
    ]);
    if (lsWide(context)) {
      return Positioned(left: 0, right: 0, bottom: 16 + MediaQuery.paddingOf(context).bottom, child: row);
    }
    return Positioned.fill(child: Center(child: row));
  }
}

/// Dashed capsule / rounded border (css `border: 1.5px dashed`); Flutter has none built in
class LsDashedBorder extends StatelessWidget {
  const LsDashedBorder({super.key, required this.color, required this.child, this.radius = 999, this.width = 1.5, this.fill});
  final Color color;
  final Widget child;
  final double radius;
  final double width;
  final Color? fill;
  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: _DashPainter(color, radius, width),
        child: DecoratedBox(decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(radius)), child: child),
      );
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color, this.radius, this.width);
  final Color color;
  final double radius;
  final double width;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final r = RRect.fromRectAndRadius((Offset.zero & s).deflate(width / 2), Radius.circular(math.min(radius, s.shortestSide / 2)));
    final path = Path()..addRRect(r);
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, math.min(d + 5, m.length)), p);
        d += 8;
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color || old.radius != radius || old.width != width;
}

/// Small rounded colour tile with a white glyph: the flat stand-in of the web 3D icon plates (`.ico-bx`) until core has the packs
class LsPlate extends StatelessWidget {
  const LsPlate(this.icon, {super.key, required this.color, this.size = 28});
  final String icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * .3),
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(color, Colors.white, .25)!, color]),
          boxShadow: [BoxShadow(color: Color.lerp(color, Colors.black, .35)!, offset: const Offset(0, 2))],
        ),
        child: GsIcon(icon, size: size * .58, color: Colors.white),
      );
}

/// css `.seg.ls-seg-sm`: track (surface, 1px border, radius 12, padding 3, gap 2), buttons 36 high, 12/600, active = primary
class LsSegSm<T> extends StatelessWidget {
  const LsSegSm(this.items, this.cur, this.on, {super.key});
  final List<(T, String, String)> items;
  final T cur;
  final void Function(T) on;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: tk.surface, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: tk.border)),
      child: Row(children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 2),
          Expanded(
            child: Tooltip(
              message: items[i].$3,
              child: GsPressable(
                onTap: () => on(items[i].$1),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 36),
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: items[i].$1 == cur ? tk.primary : null, borderRadius: BorderRadius.circular(Gs.rSeg)),
                  child: Text(items[i].$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: items[i].$1 == cur ? Colors.white : tk.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}

