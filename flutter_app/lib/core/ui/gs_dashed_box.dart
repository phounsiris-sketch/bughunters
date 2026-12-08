import 'package:material_ui/material_ui.dart';

/// Dashed outline (Flutter has none): used by Cancel tournament, locked step circles and the editor divider
class GsDashedBox extends StatelessWidget {
  const GsDashedBox({super.key, required this.color, this.radius = 0, this.width = 1, this.dash = 4, this.gap = 3, this.circle = false, this.fill, this.child});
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
