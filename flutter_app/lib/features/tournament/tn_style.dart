/// Look of the tournament screens: the CSS variables the web declares on `.tn-screen` (gold, up-next amber) and the few
/// shapes core/ui does not have (dashed border, trophy tile, square header button). Everything else comes from AppTokens, Gs and GsText.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

/// css `.tn-screen { --tn-gold, --tn-goldbg, --tn-cur, --tn-curline }` and the podium metals (same in every palette)
class TnColors {
  TnColors._();
  static const Color gold = Color(0xFFE0A418);
  static const Color goldBg = Color(0x29E0A418); // .16
  static const Color cur = Color(0x21F59E0B); // .13
  static const Color curLine = Color(0xFFD9A52B);
  static const Color warn = Color(0xFFD39A12); // .tn-si, .tn-warn
  static const Color badge = Color(0xFFF59E0B); // .tn-bdg
  static const Color stepNowDark = Color(0xFFFCD34D); // .tn-steps --stp-cur
  static const Color stepNowLight = Color(0xFFD97706);
  static const Color red = Color(0xFFEF4444); // .tn-toast / out tags (rgba(239,68,68))
  static const Color dangerSolid = Color(0xFFDC2626); // .ask-btns .btn-danger
}

/// The clock of the time-left line; tests set it so the screenshots do not change by the minute
DateTime Function() tnNow = DateTime.now;

/// "2026-12-05" to "5 Dec 2026" (js fmtDate)
String tnFmtDate(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  final d = DateTime.tryParse('${iso}T00:00:00');
  if (d == null) return iso;
  const en = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  const la = ['ມັງກອນ', 'ກຸມພາ', 'ມີນາ', 'ເມສາ', 'ພຶດສະພາ', 'ມິຖຸນາ', 'ກໍລະກົດ', 'ສິງຫາ', 'ກັນຍາ', 'ຕຸລາ', 'ພະຈິກ', 'ທັນວາ'];
  return '${d.day} ${(I18n.instance.isLao ? la : en)[d.month - 1]} ${d.year}';
}

/// Dashed outline (Flutter has none): used by Cancel tournament, locked step circles and the editor divider
class TnDashedBox extends StatelessWidget {
  const TnDashedBox({super.key, required this.color, this.radius = 0, this.width = 1, this.dash = 4, this.gap = 3, this.circle = false, this.fill, this.child});
  final Color color;
  final double radius;
  final double width;
  final double dash;
  final double gap;
  final bool circle;
  final Color? fill;
  final Widget? child;

  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: _DashPainter(color, radius, width, dash, gap, circle),
        child: DecoratedBox(
          decoration: BoxDecoration(color: fill, shape: circle ? BoxShape.circle : BoxShape.rectangle, borderRadius: circle ? null : BorderRadius.circular(radius)),
          child: child,
        ),
      );
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color, this.radius, this.width, this.dash, this.gap, this.circle);
  final Color color;
  final double radius, width, dash, gap;
  final bool circle;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(width / 2, width / 2, size.width - width, size.height - width);
    final path = Path()..addRRect(circle ? RRect.fromRectAndRadius(r, Radius.circular(r.shortestSide / 2)) : RRect.fromRectAndRadius(r, Radius.circular(radius)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    for (final m in path.computeMetrics()) {
      // an even number of dashes round the loop, so the pattern closes cleanly
      final n = (m.length / (dash + gap)).round().clamp(1, 1 << 20);
      final step = m.length / n, d = step * dash / (dash + gap);
      for (var i = 0; i < n; i++) {
        canvas.drawPath(m.extractPath(i * step, i * step + d), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter o) => o.color != color || o.radius != radius || o.width != width || o.circle != circle;
}

/// The yellow rounded tile with a trophy (the web's 3D trophy object)
class TnTrophyTile extends StatelessWidget {
  const TnTrophyTile({super.key, this.size = 34});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFCD34D), Color(0xFFF59E0B)]),
          borderRadius: BorderRadius.circular(size * 0.3),
          boxShadow: const [BoxShadow(color: Color(0x33B45309), offset: Offset(0, 1), blurRadius: 2)],
        ),
        child: GsIcon('trophy', size: size * 0.62, color: Colors.white),
      );
}

/// css `.tn-close` / `.tn-info`: 40 x 40, r12, 1px border, card fill
class TnSquareBtn extends StatelessWidget {
  const TnSquareBtn({super.key, required this.child, required this.onTap, required this.label, this.size = 40});
  final Widget child;
  final VoidCallback onTap;
  final String label;
  final double size;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Tooltip(
      message: label,
      child: GsPressable(
        onTap: onTap,
        semanticLabel: label,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: k.border, width: Gs.bw)),
          child: child,
        ),
      ),
    );
  }
}

/// Uppercase small caption with letter spacing (css `.tn-sec h3`, `.tn-bt`, `.tn-lbl`); Lao keeps its case and spacing
TextStyle tnCaption(BuildContext context, {double size = 12, FontWeight weight = FontWeight.w700, double spacing = 0.06}) {
  final k = AppTokens.of(context);
  return TextStyle(color: k.textMuted, fontSize: size, fontWeight: weight, letterSpacing: size * spacing);
}

/// The text of a caption: upper case unless it holds Lao
String tnCap(String s) => RegExp('[຀-໿]').hasMatch(s) ? s : s.toUpperCase();

/// Rays and confetti behind the winner (css `.tn-win::before`, `.tn-conf`): drawn once, no animation
class TnWinBackdrop extends StatelessWidget {
  const TnWinBackdrop({super.key});
  @override
  Widget build(BuildContext context) => Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _WinPainter())));
}

class _WinPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final c = Offset(size.width / 2, size.height * 0.24);
    // glow: radial-gradient(ellipse at 50% 30%, rgba(255,226,130,.26), transparent 68%)
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(Offset(size.width / 2, size.height * 0.3), size.width * 0.68, const [Color(0x42FFE282), Color(0x00FFE282)]),
    );
    // rays: repeating-conic 9deg on, 13deg off, masked by a radial fade
    canvas.saveLayer(rect, Paint());
    final ray = Paint()..color = const Color(0x17FFE696);
    const rad = 3.141592653589793 / 180;
    final big = size.longestSide * 1.5;
    for (var a = -90.0; a < 270; a += 22) {
      final p = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + big * math.cos(a * rad), c.dy + big * math.sin(a * rad))
        ..lineTo(c.dx + big * math.cos((a + 9) * rad), c.dy + big * math.sin((a + 9) * rad))
        ..close();
      canvas.drawPath(p, ray);
    }
    canvas.drawRect(
      rect,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.radial(c, size.width * 0.72, const [Color(0xFF000000), Color(0x00000000)], null, TileMode.clamp, null, null)
        ..isAntiAlias = true,
    );
    canvas.restore();
    // confetti: a fixed scatter
    const cols = [Color(0xFFF87171), Color(0xFF4ADE80), Color(0xFF60A5FA), Color(0xFFFBBF24)];
    const spots = [
      [.06, .03], [.20, .13], [.45, .06], [.62, .1], [.78, .2], [.93, .12], [.10, .34], [.27, .24], [.86, .38],
      [.04, .66], [.94, .6], [.72, .5], [.36, .52], [.52, .3],
    ];
    for (var i = 0; i < spots.length; i++) {
      final p = Paint()..color = cols[i % 4].withValues(alpha: .6);
      final o = Offset(size.width * spots[i][0], size.height * spots[i][1]);
      if (i % 3 == 0) {
        canvas.drawCircle(o, 3, p);
      } else {
        canvas.save();
        canvas.translate(o.dx, o.dy);
        canvas.rotate(25 * rad + i);
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-4, -2, 8, 4), const Radius.circular(1)), p);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_WinPainter o) => false;
}

/// Montserrat's own line height (ascent 0.968 + descent 0.251). The app theme inherits Material's 1.4 body line height, the web uses
/// CSS `normal`; this scope puts the web's value back for everything below it (screens, strip, sheets).
class TnScope extends StatelessWidget {
  const TnScope({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => DefaultTextStyle.merge(style: const TextStyle(height: 1.219), child: child);
}

/// Round "i" (Solar info circle): drawn here because the core icon set has no info glyph
class TnInfoIcon extends StatelessWidget {
  const TnInfoIcon({super.key, this.size = 22, required this.color});
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _InfoPainter(color));
}

class _InfoPainter extends CustomPainter {
  _InfoPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final u = s.width / 24;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 * u
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(Offset(12 * u, 12 * u), 9.25 * u, p);
    canvas.drawLine(Offset(12 * u, 11 * u), Offset(12 * u, 16.5 * u), p);
    canvas.drawCircle(Offset(12 * u, 7.9 * u), 0.95 * u, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_InfoPainter o) => o.color != color;
}

/// A die (the web's start / draw glyph)
class TnDiceIcon extends StatelessWidget {
  const TnDiceIcon({super.key, this.size = 22, this.color = const Color(0xFFFFFFFF)});
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _DicePainter(color));
}

class _DicePainter extends CustomPainter {
  _DicePainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final u = s.width / 24;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(3 * u, 3 * u, 18 * u, 18 * u), Radius.circular(5 * u)),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8 * u,
    );
    final d = Paint()..color = color;
    for (final o in const [Offset(8.5, 8.5), Offset(15.5, 8.5), Offset(12, 12), Offset(8.5, 15.5), Offset(15.5, 15.5)]) {
      canvas.drawCircle(o * u, 1.4 * u, d);
    }
  }

  @override
  bool shouldRepaint(_DicePainter o) => o.color != color;
}

/// The bold white tick of a finished step (the core `check` glyph is a faded duotone)
class TnTick extends StatelessWidget {
  const TnTick({super.key, this.size = 18, this.color = const Color(0xFFFFFFFF)});
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _TickPainter(color));
}

class _TickPainter extends CustomPainter {
  _TickPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final u = s.width / 24;
    canvas.drawPath(
      Path()
        ..moveTo(5 * u, 12.5 * u)
        ..lineTo(10 * u, 17.5 * u)
        ..lineTo(19 * u, 7 * u),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6 * u
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TickPainter o) => o.color != color;
}

/// Gold crown over the winners (the web's 3D crown, flat): three points, a band with three jewels
class TnCrown extends StatelessWidget {
  const TnCrown({super.key, this.width = 54});
  final double width;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(width, width * 40 / 54), painter: _CrownPainter());
}

class _CrownPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final u = s.width / 54;
    Offset o(double x, double y) => Offset(x * u, y * u);
    final body = Path()
      ..moveTo(6 * u, 35 * u)
      ..lineTo(4 * u, 14 * u)
      ..lineTo(17 * u, 25 * u)
      ..lineTo(27 * u, 7 * u)
      ..lineTo(37 * u, 25 * u)
      ..lineTo(50 * u, 14 * u)
      ..lineTo(48 * u, 35 * u)
      ..close();
    canvas.drawShadow(body, const Color(0xFFE0A418), 4 * u, true);
    canvas.drawPath(body, Paint()..shader = ui.Gradient.linear(o(0, 4), o(0, 36), const [Color(0xFFFFE58A), Color(0xFFF5B316), Color(0xFFD08A0B)], const [0, .55, 1]));
    canvas.drawPath(body, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2 * u..color = const Color(0xFFB7790B));
    final band = RRect.fromRectAndRadius(Rect.fromLTWH(5 * u, 30 * u, 44 * u, 7 * u), Radius.circular(2 * u));
    canvas.drawRRect(band, Paint()..shader = ui.Gradient.linear(o(0, 30), o(0, 37), const [Color(0xFFF3A91B), Color(0xFFB7790B)]));
    final ball = Paint()..color = const Color(0xFFFFF3B8);
    for (final p in [o(4, 12), o(27, 5), o(50, 12)]) {
      canvas.drawCircle(p, 2.6 * u, ball);
    }
    const jewels = [Color(0xFFEF4444), Color(0xFF3B82F6), Color(0xFF22C55E)];
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(o(14.5 + i * 12.5, 33.5), 1.8 * u, Paint()..color = jewels[i]);
    }
  }

  @override
  bool shouldRepaint(_CrownPainter o) => false;
}

/// "↺" the web puts before Change player (Montserrat has no such glyph); drawn so it shows everywhere
class TnSwapIcon extends StatelessWidget {
  const TnSwapIcon({super.key, this.size = 14, required this.color});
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
    final u = s.width / 24;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3 * u
      ..strokeCap = StrokeCap.round;
    // open circle, gap at the top left, arrow head on its start
    canvas.drawArc(Rect.fromCircle(center: Offset(12 * u, 13 * u), radius: 8 * u), -math.pi * .35, math.pi * 1.75, false, p);
    canvas.drawPath(
      Path()
        ..moveTo(6 * u, 1.5 * u)
        ..lineTo(6 * u, 8.5 * u)
        ..lineTo(13 * u, 8.5 * u),
      p..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SwapPainter o) => o.color != color;
}
