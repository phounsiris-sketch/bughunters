import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';

/// Animated backgrounds of the 8 special themes (js/fx.js). A simplified port: plain functions of time painted
/// with a CustomPainter, behind the whole app. Colours follow the web (specials.dart / app_palettes.dart).
/// Effects: bats, lanterns, orbs, waves, butterflies, sky, hearts, curse.

/// js _frnd: a deterministic "random" in 0..1 from an index
double frnd(num i) {
  final x = math.sin(i * 127.1 + 311.7) * 43758.5453;
  return x - x.floorToDouble();
}

/// The bottom navigation covers this much of the bottom edge (js FX_NAV)
const double fxNav = 84;

/// The still / animated scene of [effect] at time [t] seconds in a box of [size]. [top] = height of the header.
class SpecialFxPainter extends CustomPainter {
  SpecialFxPainter({required this.effect, required this.t, this.top = 0, this.nav = fxNav});
  final String effect;
  final double t;
  final double top;
  final double nav;

  @override
  void paint(Canvas canvas, Size size) {
    switch (effect) {
      case 'bats':
        _bats(canvas, size);
      case 'lanterns':
        _lanterns(canvas, size);
      case 'orbs':
        _orbs(canvas, size);
      case 'waves':
        _waves(canvas, size);
      case 'butterflies':
        _butterflies(canvas, size);
      case 'sky':
        _sky(canvas, size);
      case 'hearts':
        _hearts(canvas, size);
      case 'curse':
        _curse(canvas, size);
    }
  }

  @override
  bool shouldRepaint(covariant SpecialFxPainter old) => old.t != t || old.effect != effect || old.top != top;

  Paint _fill(Color c) => Paint()..color = c;

  /// rising particle position: progress 0..1 over the free height
  double _rise(int i, double speed, double seed) => (t * (speed + frnd(i) * speed * 1.4) + frnd(i + seed)) % 1;

  void _embers(Canvas c, Size s, Color base, int n) {
    final h = s.height - nav;
    for (var i = 0; i < n; i++) {
      final p = _rise(i, .02, 9);
      final x = frnd(i + 3) * s.width + math.sin(t + i) * 14;
      final y = h - p * h;
      c.drawCircle(Offset(x, y), 1.6 + frnd(i + 5) * 1.6, _fill(base.withValues(alpha: (.25 + .5 * math.sin(t * 2 + i).abs()) * (1 - p))));
    }
  }

  // ---------------------------------------------------------------- halloween: moon, bats, ghost, embers
  void _bat(Canvas c, double x, double y, double sc, double flap) {
    c.save();
    c.translate(x, y);
    c.scale(sc);
    final w = 14 + 8 * flap;
    final p = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(-w * .6, -10 * flap - 4, -w, 2)
      ..quadraticBezierTo(-w * .5, 0, -w * .3, 5)
      ..quadraticBezierTo(0, 2, w * .3, 5)
      ..quadraticBezierTo(w * .5, 0, w, 2)
      ..quadraticBezierTo(w * .6, -10 * flap - 4, 0, 0);
    c.drawPath(p, _fill(const Color(0xFF0B0620)));
    c.drawCircle(const Offset(0, 1), 3.2, _fill(const Color(0xFF0B0620)));
    c.restore();
  }

  void _bats(Canvas c, Size s) {
    // moon
    final moon = Offset(s.width * .78, top + 70);
    c.drawCircle(moon, 54, _fill(const Color(0xFFFDE68A).withValues(alpha: .12)));
    c.drawCircle(moon, 34, _fill(const Color(0xFFFEF3C7).withValues(alpha: .9)));
    for (var i = 0; i < 3; i++) {
      final p = (t * (.05 + i * .02) + i * .33) % 1;
      final x = -40 + p * (s.width + 80);
      final y = top + 60 + i * 70 + math.sin(t * 2 + i * 2) * 18;
      _bat(c, x, y, 1.1 + i * .2, .5 + .5 * math.sin(t * 9 + i));
    }
    // ghost
    final gx = s.width * .2 + math.sin(t * .6) * 26, gy = s.height - nav - 140 + math.sin(t * 1.3) * 10;
    final g = Path()
      ..moveTo(gx - 20, gy + 34)
      ..lineTo(gx - 20, gy)
      ..arcToPoint(Offset(gx + 20, gy), radius: const Radius.circular(20), clockwise: true)
      ..lineTo(gx + 20, gy + 34)
      ..lineTo(gx + 10, gy + 28)
      ..lineTo(gx, gy + 34)
      ..lineTo(gx - 10, gy + 28)
      ..close();
    c.drawPath(g, _fill(Colors.white.withValues(alpha: .28)));
    c.drawCircle(Offset(gx - 7, gy + 2), 3, _fill(const Color(0xFF1B0F45)));
    c.drawCircle(Offset(gx + 7, gy + 2), 3, _fill(const Color(0xFF1B0F45)));
    _embers(c, s, const Color(0xFFFB923C), 16);
  }

  // ---------------------------------------------------------------- cny: swaying lanterns
  void _lantern(Canvas c, double x, double y, double h, double swing) {
    c.save();
    c.translate(x, y);
    c.rotate(swing);
    final w = h * .66, cy = h * .47, ry = h * .31;
    final gold = Paint()
      ..color = const Color(0xFFFCD34D)
      ..strokeWidth = math.max(2, h / 40)
      ..style = PaintingStyle.stroke;
    c.drawLine(Offset(0, -h * .3), Offset(0, h * .1), gold);
    c.drawRect(Rect.fromLTWH(-w * .2, h * .1, w * .4, h * .06), _fill(const Color(0xFFFCD34D)));
    c.drawCircle(Offset(0, cy), h * .9, Paint()..shader = const RadialGradient(colors: [Color(0x59FF7828), Color(0x00FF7828)]).createShader(Rect.fromCircle(center: Offset(0, cy), radius: h * .9)));
    final body = Rect.fromCenter(center: Offset(0, cy), width: w, height: ry * 2);
    c.drawOval(body, Paint()..shader = const RadialGradient(center: Alignment(-.3, -.3), colors: [Color(0xFFFF6B4A), Color(0xFFDC2626), Color(0xFF991B1B)], stops: [0, .6, 1]).createShader(body));
    c.drawLine(Offset(0, cy - ry), Offset(0, cy + ry), Paint()..color = const Color(0xCC7F1D1D)..strokeWidth = 1.2);
    c.drawLine(Offset(0, cy + ry), Offset(0, cy + ry + h * .22), gold);
    c.restore();
  }

  void _lanterns(Canvas c, Size s) {
    final n = 10;
    for (var i = 0; i < n; i++) {
      final x = (i + .5) / n * s.width + (frnd(i) - .5) * 14;
      final h = 54 + frnd(i + 2) * 40;
      final y = top + (i.isEven ? 0 : 26);
      _lantern(c, x, y, h, math.sin(t * 1.1 + i * 1.7) * .12);
    }
    _embers(c, s, const Color(0xFFFCD34D), 12);
  }

  // ---------------------------------------------------------------- orbs
  void _orbs(Canvas c, Size s) {
    final base = s.height - nav;
    for (var i = 0; i < 7; i++) {
      final x = (i + .5) / 7 * s.width + math.sin(t * .7 + i) * 24;
      final y = top + 110 + frnd(i + 4) * (base - top - 260) + math.sin(t * 1.1 + i * 2) * 16;
      final r = 16 + frnd(i + 8) * 12;
      c.drawCircle(Offset(x, y), r * 2.2, Paint()..shader = RadialGradient(colors: [const Color(0xFFFBBF24).withValues(alpha: .35), const Color(0x00FBBF24)]).createShader(Rect.fromCircle(center: Offset(x, y), radius: r * 2.2)));
      c.drawCircle(Offset(x, y), r, Paint()..shader = const RadialGradient(center: Alignment(-.3, -.3), colors: [Color(0xFFFFE9A8), Color(0xFFF59E0B), Color(0xFFC2410C)], stops: [0, .55, 1]).createShader(Rect.fromCircle(center: Offset(x, y), radius: r)));
      // stars (the dragon ball stars)
      final stars = 1 + (i % 7);
      for (var k = 0; k < stars; k++) {
        final a = k * 2 * math.pi / stars + t * .2;
        final rr = stars == 1 ? 0.0 : r * .42;
        c.drawCircle(Offset(x + math.cos(a) * rr, y + math.sin(a) * rr), r * .1, _fill(const Color(0xFFDC2626)));
      }
    }
    _embers(c, s, const Color(0xFFFBBF24), 18);
  }

  // ---------------------------------------------------------------- pirate: waves and a ship
  void _waves(Canvas c, Size s) {
    final base = s.height - nav;
    for (var layer = 0; layer < 3; layer++) {
      final path = Path()..moveTo(0, s.height);
      final yb = base - 18 - layer * 22;
      for (var x = 0.0; x <= s.width; x += 6) {
        path.lineTo(x, yb + math.sin(x / (46 + layer * 20) + t * (1.1 + layer * .4) + layer) * (7 + layer * 2));
      }
      path
        ..lineTo(s.width, s.height)
        ..close();
      c.drawPath(path, _fill(Color.lerp(const Color(0xFF0D2552), const Color(0xFF12399A), layer / 2)!.withValues(alpha: .5)));
    }
    // ship
    final sx = (t * 14) % (s.width + 160) - 80;
    final sy = base - 40 + math.sin(t * 1.4) * 5;
    c.save();
    c.translate(sx, sy);
    c.rotate(math.sin(t * 1.4) * .05);
    c.drawPath(
        Path()
          ..moveTo(-34, 0)
          ..lineTo(34, 0)
          ..lineTo(24, 16)
          ..lineTo(-24, 16)
          ..close(),
        _fill(const Color(0xFF3B2412)));
    c.drawLine(const Offset(0, 0), const Offset(0, -46), Paint()..color = const Color(0xFF3B2412)..strokeWidth = 3);
    c.drawPath(
        Path()
          ..moveTo(2, -44)
          ..lineTo(30, -26)
          ..lineTo(2, -8)
          ..close(),
        _fill(const Color(0xFFFFF7E0)));
    c.drawCircle(const Offset(0, -50), 4, _fill(const Color(0xFFDC2626)));
    c.restore();
  }

  // ---------------------------------------------------------------- reaper: butterflies
  void _butterfly(Canvas c, double x, double y, double sc, double flap, Color col) {
    c.save();
    c.translate(x, y);
    c.scale(sc);
    final w = 14 * (.35 + .65 * flap);
    for (final k in [-1.0, 1.0]) {
      c.drawOval(Rect.fromCenter(center: Offset(k * w * .6, -5), width: w, height: 16), _fill(col.withValues(alpha: .85)));
      c.drawOval(Rect.fromCenter(center: Offset(k * w * .45, 6), width: w * .75, height: 11), _fill(col.withValues(alpha: .6)));
    }
    c.drawLine(const Offset(0, -9), const Offset(0, 10), Paint()..color = const Color(0xFF222222)..strokeWidth = 1.5);
    c.restore();
  }

  void _butterflies(Canvas c, Size s) {
    final moon = Offset(s.width * .22, top + 80);
    c.drawCircle(moon, 46, _fill(Colors.white.withValues(alpha: .07)));
    c.drawCircle(moon, 30, _fill(const Color(0xFFFAFAFA).withValues(alpha: .85)));
    for (var i = 0; i < 5; i++) {
      final x = frnd(i + 1) * s.width + math.sin(t * .6 + i * 2) * 50;
      final y = top + 100 + frnd(i + 6) * (s.height - top - nav - 220) + math.sin(t * .9 + i) * 34;
      _butterfly(c, x, y, 1.1 + frnd(i + 2) * .8, .5 + .5 * math.sin(t * 7 + i * 3), i.isEven ? const Color(0xFFF8FAFC) : const Color(0xFFFB923C));
    }
    _embers(c, s, const Color(0xFFFFB478), 26);
    for (var i = 0; i < 4; i++) {
      final y = s.height - nav - 6 - i * 6.0;
      c.drawLine(Offset(0, y), Offset(s.width, y), Paint()..color = Colors.white.withValues(alpha: .1)..strokeWidth = 1.2);
    }
  }

  // ---------------------------------------------------------------- doraemon: clouds, bells, propellers
  void _cloud(Canvas c, double x, double y, double sc, Color col) {
    final p = _fill(col);
    c.drawCircle(Offset(x, y), 14 * sc, p);
    c.drawCircle(Offset(x + 16 * sc, y - 6 * sc), 18 * sc, p);
    c.drawCircle(Offset(x + 36 * sc, y), 15 * sc, p);
    c.drawCircle(Offset(x + 18 * sc, y + 6 * sc), 16 * sc, p);
  }

  void _sky(Canvas c, Size s) {
    for (var i = 0; i < 6; i++) {
      final p = (t * (.01 + frnd(i) * .012) + frnd(i + 3)) % 1;
      _cloud(c, -80 + p * (s.width + 160), top + 60 + frnd(i + 5) * (s.height - top - nav - 160), .8 + frnd(i + 7) * .7, Colors.white.withValues(alpha: .22));
    }
    for (var i = 0; i < 4; i++) {
      final x = frnd(i + 12) * s.width, y = top + 90 + i * 90.0 + math.sin(t * 1.2 + i) * 10;
      c.save();
      c.translate(x, y);
      c.rotate(math.sin(t * 1.5 + i) * .15);
      c.drawCircle(Offset.zero, 12, Paint()..shader = const LinearGradient(colors: [Color(0xFFFFF3B0), Color(0xFFF59E0B)]).createShader(Rect.fromCircle(center: Offset.zero, radius: 12)));
      c.drawCircle(const Offset(0, 8), 3, _fill(const Color(0xFF92400E)));
      c.restore();
    }
    // a propeller cap drifting by
    final px = (t * 30) % (s.width + 100) - 50, py = top + 140 + math.sin(t * 2) * 12;
    c.drawRect(Rect.fromLTWH(px - 2, py - 2, 4, 22), _fill(const Color(0xFFFDE047)));
    c.drawCircle(Offset(px, py + 20), 6, _fill(const Color(0xFFE11D48)));
    c.drawOval(Rect.fromCenter(center: Offset(px, py - 4), width: 68 * math.sin(t * 22).abs() + 12, height: 8), _fill(Colors.white.withValues(alpha: .9)));
    c.drawRect(Rect.fromLTWH(px - 3, py - 8, 6, 6), _fill(const Color(0xFF38BDF8)));
    c.drawRect(Rect.fromLTWH(0, s.height - nav - 10, s.width, 10), _fill(Colors.white.withValues(alpha: .25)));
  }

  // ---------------------------------------------------------------- valentine: hearts and petals
  void _heart(Canvas c, double x, double y, double sz, Color col) {
    final p = Path()
      ..moveTo(x, y + sz * .35)
      ..cubicTo(x - sz * .9, y - sz * .3, x - sz * .45, y - sz * .95, x, y - sz * .4)
      ..cubicTo(x + sz * .45, y - sz * .95, x + sz * .9, y - sz * .3, x, y + sz * .35);
    c.drawPath(p, _fill(col));
  }

  void _hearts(Canvas c, Size s) {
    final free = s.height - nav - top;
    for (var i = 0; i < 14; i++) {
      final p = _rise(i, .04, 4);
      _heart(c, frnd(i + 8) * s.width + math.sin(t * 1.2 + i) * 20, s.height - nav - p * free, (8 + frnd(i + 2) * 22) * (1 + math.sin(t * 4 + i) * .06),
          (i % 3 == 0 ? const Color(0xFFF43F5E) : const Color(0xFFFB7185)).withValues(alpha: .6 * math.min(1, (1 - p) * 3)));
    }
    for (var i = 0; i < 12; i++) {
      final q = (t * (.05 + frnd(i + 20) * .04) + frnd(i + 30)) % 1;
      c.save();
      c.translate(frnd(i + 40) * s.width + math.sin(t * 1.5 + i) * 30, top + q * free);
      c.rotate(t * 1.4 + i);
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: 14, height: 8), _fill(const Color(0xFFBE123C).withValues(alpha: .7)));
      c.restore();
    }
  }

  // ---------------------------------------------------------------- jujutsu: cursed energy, talismans, torii
  void _curse(Canvas c, Size s) {
    final base = s.height - nav;
    // torii gate
    final gx = s.width * .5, gy = base - 4;
    final torii = Paint()..color = const Color(0xFF7C3AED).withValues(alpha: .35)..strokeWidth = 7..strokeCap = StrokeCap.round;
    c.drawLine(Offset(gx - 46, gy), Offset(gx - 46, gy - 90), torii);
    c.drawLine(Offset(gx + 46, gy), Offset(gx + 46, gy - 90), torii);
    c.drawLine(Offset(gx - 62, gy - 92), Offset(gx + 62, gy - 92), torii);
    c.drawLine(Offset(gx - 50, gy - 72), Offset(gx + 50, gy - 72), torii..strokeWidth = 5);
    // wisps of cursed energy
    for (var i = 0; i < 6; i++) {
      final p = _rise(i, .03, 11);
      final x = frnd(i + 2) * s.width + math.sin(t * .9 + i) * 40;
      final y = base - p * (base - top);
      final col = i.isEven ? const Color(0xFF7C3AED) : const Color(0xFF38BDF8);
      c.drawCircle(Offset(x, y), 26, Paint()..shader = RadialGradient(colors: [col.withValues(alpha: .35 * (1 - p)), col.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: Offset(x, y), radius: 26)));
    }
    // talismans
    for (var i = 0; i < 3; i++) {
      final p = (t * (.03 + i * .01) + i * .31) % 1;
      c.save();
      c.translate(frnd(i + 50) * s.width, top + p * (base - top));
      c.rotate(t * .8 + i);
      c.drawRect(const Rect.fromLTWH(-9, -22, 18, 44), _fill(const Color(0xFFF5F0E1).withValues(alpha: .9)));
      c.drawLine(const Offset(-5, -14), const Offset(5, -14), Paint()..color = const Color(0xFFB91C1C)..strokeWidth = 1.6);
      c.drawLine(const Offset(0, -14), const Offset(0, -2), Paint()..color = const Color(0xFFB91C1C)..strokeWidth = 1.6);
      c.restore();
    }
    _embers(c, s, const Color(0xFFA78BFA), 14);
  }
}

/// Backdrop (a vertical gradient of the special theme) + the effect, behind [child]. Stops animating when the
/// phone asks for reduced motion (draws one still frame) or when [active] is false (e.g. live score open).
class SpecialFxLayer extends StatefulWidget {
  const SpecialFxLayer({super.key, required this.special, required this.child, this.active = true, this.top = 0});
  final String special;
  final Widget child;
  final bool active;
  final double top;
  @override
  State<SpecialFxLayer> createState() => _SpecialFxLayerState();
}

class _SpecialFxLayerState extends State<SpecialFxLayer> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<double> _t = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) => _t.value = d.inMicroseconds / 1e6);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sp = Specials.byId(widget.special);
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final run = widget.active && !reduce && sp != null;
    if (run && !_ticker.isActive) _ticker.start();
    if (!run && _ticker.isActive) _ticker.stop();
    if (sp == null) return widget.child;
    final colors = AppPalettes.specialBackdrop[sp.id] ?? const <Color>[];
    final grad = colors.length >= 2 ? colors : [sp.swatches[0], sp.header];
    return Stack(children: [
      Positioned.fill(
        child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: grad))),
      ),
      if (widget.active)
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: ValueListenableBuilder<double>(
                valueListenable: _t,
                builder: (_, t, _) => CustomPaint(painter: SpecialFxPainter(effect: sp.effect, t: t, top: widget.top)),
              ),
            ),
          ),
        ),
      widget.child,
    ]);
  }
}
