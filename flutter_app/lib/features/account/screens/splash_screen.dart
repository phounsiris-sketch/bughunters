import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';

/// js splash.js PALS: glow (hot), lines (hot2) and background (deep) per theme id, as r,g,b
const Map<String, ({List<int> hot, List<int> hot2, List<int> deep})> splashPalettes = {
  'navy': (hot: [20, 184, 166], hot2: [187, 247, 208], deep: [3, 8, 16]),
  'violet': (hot: [124, 77, 255], hot2: [214, 200, 255], deep: [8, 6, 14]),
  'court': (hot: [59, 130, 246], hot2: [186, 222, 255], deep: [4, 8, 16]),
  'clean': (hot: [59, 116, 217], hot2: [196, 225, 255], deep: [8, 8, 8]),
  'midnight': (hot: [91, 77, 255], hot2: [200, 196, 255], deep: [5, 6, 14]),
  'mint': (hot: [13, 148, 136], hot2: [187, 247, 208], deep: [4, 12, 14]),
  'lilac': (hot: [109, 74, 255], hot2: [221, 214, 254], deep: [8, 6, 16]),
  'sky': (hot: [29, 95, 209], hot2: [186, 222, 255], deep: [4, 8, 18]),
  'paper': (hot: [47, 111, 214], hot2: [200, 225, 255], deep: [10, 10, 12]),
  'sunrise': (hot: [234, 88, 12], hot2: [254, 215, 170], deep: [14, 7, 4]),
  'halloween': (hot: [251, 146, 60], hot2: [253, 224, 171], deep: [8, 4, 24]),
  'cny': (hot: [220, 38, 38], hot2: [252, 211, 77], deep: [22, 3, 3]),
  'orbs': (hot: [251, 191, 36], hot2: [190, 242, 255], deep: [4, 28, 32]),
  'pirate': (hot: [220, 38, 38], hot2: [253, 224, 120], deep: [3, 10, 28]),
  'reaper': (hot: [251, 146, 60], hot2: [245, 245, 245], deep: [4, 4, 8]),
  'doraemon': (hot: [253, 224, 71], hot2: [191, 219, 254], deep: [6, 34, 84]),
  'valentine': (hot: [251, 113, 133], hot2: [254, 205, 211], deep: [34, 6, 14]),
  'jujutsu': (hot: [167, 139, 250], hot2: [125, 211, 252], deep: [5, 4, 12]),
};

/// js pickPal: the colours of the chosen theme (a special only in dark mode)
({List<int> hot, List<int> hot2, List<int> deep}) splashPaletteFor(ThemeChoice c) {
  if (c.dark && c.special.isNotEmpty && splashPalettes.containsKey(c.special)) return splashPalettes[c.special]!;
  return splashPalettes[c.dark ? c.palette : c.paletteLight] ?? splashPalettes[c.dark ? 'navy' : 'mint']!;
}

Color _rgb(List<int> c, [double a = 1]) => Color.fromRGBO(c[0], c[1], c[2], a);

/// The opening scene (js splash.js, v210): a soft glow, the badminton court drawn as thin lines, the logo
/// easing in, the name opening up. Plays fully, a tap skips it, then [onDone] runs.
class OpeningSplash extends ConsumerStatefulWidget {
  const OpeningSplash({super.key, required this.onDone, this.duration = const Duration(milliseconds: 2600)});
  final VoidCallback onDone;
  final Duration duration;
  @override
  ConsumerState<OpeningSplash> createState() => _OpeningSplashState();
}

class _OpeningSplashState extends ConsumerState<OpeningSplash> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration);
  bool _done = false;

  void _finish() {
    if (_done) return;
    _done = true;
    widget.onDone();
  }

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed) _finish();
    });
    _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = splashPaletteFor(ref.watch(themeChoiceProvider));
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduce) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _finish());
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _finish,
      child: Container(
        color: _rgb(pal.deep),
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) => CustomPaint(
            painter: SplashPainter(progress: reduce ? 1 : _c.value, hot: pal.hot, hot2: pal.hot2),
            child: Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Opacity(
                  opacity: Curves.easeOut.transform((_c.value * 2).clamp(0, 1)),
                  child: Container(width: 84, height: 84, decoration: BoxDecoration(color: _rgb(pal.hot), borderRadius: BorderRadius.circular(22)), child: const Icon(Icons.sports_tennis, color: Colors.white, size: 46)),
                ),
                const SizedBox(height: 18),
                ClipRect(
                  child: Align(
                    alignment: Alignment.center,
                    widthFactor: Curves.easeOut.transform(((_c.value - .35) * 2).clamp(0, 1)),
                    child: Text('Godsmash', style: TextStyle(color: _rgb(pal.hot2), fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 2)),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Glow + the court as lines drawn over [progress] (0..1)
class SplashPainter extends CustomPainter {
  SplashPainter({required this.progress, required this.hot, required this.hot2});
  final double progress;
  final List<int> hot;
  final List<int> hot2;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final glow = Curves.easeOut.transform(progress.clamp(0, 1));
    canvas.drawCircle(c, math.min(size.width, size.height) * .55, Paint()..shader = RadialGradient(colors: [_rgb(hot, .35 * glow), _rgb(hot, 0)]).createShader(Rect.fromCircle(center: c, radius: math.min(size.width, size.height) * .55)));
    // the court: outer box, singles sidelines, net, service lines (drawn progressively)
    final w = math.min(size.width * .78, 340.0), h = w * 1.9;
    final r = Rect.fromCenter(center: c, width: w, height: math.min(h, size.height * .8));
    final lines = <(Offset, Offset)>[
      (r.topLeft, r.topRight),
      (r.topRight, r.bottomRight),
      (r.bottomRight, r.bottomLeft),
      (r.bottomLeft, r.topLeft),
      (Offset(r.left + r.width * .08, r.top), Offset(r.left + r.width * .08, r.bottom)),
      (Offset(r.right - r.width * .08, r.top), Offset(r.right - r.width * .08, r.bottom)),
      (Offset(r.left, r.center.dy), Offset(r.right, r.center.dy)),
      (Offset(r.left, r.top + r.height * .3), Offset(r.right, r.top + r.height * .3)),
      (Offset(r.left, r.bottom - r.height * .3), Offset(r.right, r.bottom - r.height * .3)),
      (Offset(r.center.dx, r.top + r.height * .3), Offset(r.center.dx, r.bottom - r.height * .3)),
    ];
    final p = Paint()
      ..color = _rgb(hot2, .5)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    final n = lines.length;
    for (var i = 0; i < n; i++) {
      final seg = ((progress * 1.4 * n - i) / 2).clamp(0.0, 1.0);
      if (seg <= 0) continue;
      canvas.drawLine(lines[i].$1, Offset.lerp(lines[i].$1, lines[i].$2, seg)!, p);
    }
  }

  @override
  bool shouldRepaint(covariant SplashPainter old) => old.progress != progress;
}
