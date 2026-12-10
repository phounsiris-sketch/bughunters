import 'dart:math' as math;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';

/// css `.f-gold.big::after` crown
const String kGsCrownSvg = "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 34 26'><path d='M2 22 L5 6 L12 14 L17 2 L22 14 L29 6 L32 22Z' fill='#fcd34d' stroke='#b45309' stroke-width='2' stroke-linejoin='round'/><circle cx='17' cy='17' r='2.4' fill='#ef4444'/></svg>";

/// js _FRAME_SHUTTLE
const String kGsShuttleSvg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><g transform="rotate(32 12 12)"><path d="M8.6 15.8 4.6 3.9Q12 1.6 19.4 3.9L15.4 15.8Z" fill="#f8fafc" stroke="#64748b" stroke-width="1" stroke-linejoin="round"/><path d="M5.6 6.9Q12 8.6 18.4 6.9" fill="none" stroke="#f97316" stroke-width="1.4" stroke-linecap="round"/><circle cx="12" cy="18.1" r="3.3" fill="#f59e0b" stroke="#b45309" stroke-width=".9"/></g></svg>';

enum GsAvatarFrame { none, gold, court, neon, dash }

GsAvatarFrame gsFrameFromName(String? n) => switch (n) {
      'gold' => GsAvatarFrame.gold,
      'court' => GsAvatarFrame.court,
      'neon' => GsAvatarFrame.neon,
      'dash' => GsAvatarFrame.dash,
      _ => GsAvatarFrame.none,
    };

const List<Color> kGsAvatarColors = [
  Color(0xFF4F46E5), Color(0xFF059669), Color(0xFFD97706), Color(0xFFDC2626),
  Color(0xFF7C3AED), Color(0xFF0891B2), Color(0xFFDB2777), Color(0xFF65A30D),
];

/// js colorFor: the same colour for the same person everywhere
Color gsAvatarColor(String? uid) {
  var h = 0;
  for (final c in (uid ?? '').codeUnits) {
    h = (h * 31 + c) & 0xFFFFFFFF;
  }
  return kGsAvatarColors[h % kGsAvatarColors.length];
}

/// css `.person-avatar`: round, initial in white 0.42 x size / 600 on the person colour, or the photo ([image]).
/// [frame] = css `.avf.f-*` ring (only from size 22; ring r = max(2, round(size x .075)); a thin --card gap sits between
/// photo and ring). gold = conic amber ring, court = blue ring with white dashes, neon = cyan-purple-pink ring,
/// dash = green ring with a white dashed line. The gold crown (gold) and the shuttle badge (court) of the big (>= 56) photo are drawn too (css `.f-gold.big::after`, `.f-court .sb`).
class GsAvatar extends StatelessWidget {
  const GsAvatar({super.key, this.name = '?', this.uid, this.image, this.size = 36, this.frame = GsAvatarFrame.none, this.color});

  final String name;

  /// seeds the colour (js colorFor)
  final String? uid;
  final ImageProvider? image;
  final double size;
  final GsAvatarFrame frame;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final face = _face();
    if (frame == GsAvatarFrame.none || size < 22) return face;
    final r = math.max(2.0, (size * 0.075).roundToDouble());
    final dim = size + r * 2;
    final gap = math.max(1.5, r * .35);
    final big = size >= 56;
    return SizedBox(
      width: dim,
      height: dim,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _FramePainter(frame, r),
            child: Padding(
              padding: EdgeInsets.all(r),
              child: DecoratedBox(
                decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: t.card, spreadRadius: gap)]),
                child: face,
              ),
            ),
          ),
        ),
        if (big && frame == GsAvatarFrame.gold)
          Positioned(left: (dim - size * .34) / 2, top: -r * 1.6, width: size * .34, height: size * .26, child: SvgPicture.string(kGsCrownSvg, key: const ValueKey('gs-crown'))),
        if (big && frame == GsAvatarFrame.court)
          Positioned(
            right: -size * .04,
            bottom: -size * .04,
            width: size * .34,
            height: size * .34,
            child: DecoratedBox(
              key: const ValueKey('gs-shuttle'),
              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x59000000), blurRadius: 3, offset: Offset(0, 1))]),
              child: Padding(padding: EdgeInsets.all(size * .34 * .14), child: SvgPicture.string(kGsShuttleSvg)),
            ),
          ),
      ]),
    );
  }

  Widget _face() {
    final n = name.trim();
    final letter = n.isEmpty ? '?' : String.fromCharCode(n.runes.first).toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: color ?? gsAvatarColor(uid ?? name), shape: BoxShape.circle, image: image == null ? null : DecorationImage(image: image!, fit: BoxFit.cover)),
      child: image == null ? Text(letter, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: (size * 0.42).roundToDouble(), height: 1)) : null,
    );
  }
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.frame, this.r);

  final GsAvatarFrame frame;
  final double r;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final c = rect.center;
    final R = size.width / 2;
    final p = Paint()..isAntiAlias = true;
    switch (frame) {
      case GsAvatarFrame.gold:
        p.shader = SweepGradient(
          transform: GradientRotation(210 * math.pi / 180),
          colors: const [Color(0xFFFDE68A), Color(0xFFF59E0B), Color(0xFFB45309), Color(0xFFFCD34D), Color(0xFFFDE68A), Color(0xFFD97706), Color(0xFFFDE68A)],
        ).createShader(rect);
        _glow(canvas, c, R, const Color(0x73F59E0B), size.width * .22);
      case GsAvatarFrame.court:
        p.shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3B82F6), Color(0xFF1D4ED8)]).createShader(rect);
        _glow(canvas, c, R, const Color(0x662563EB), size.width * .18);
      case GsAvatarFrame.neon:
        p.shader = const SweepGradient(colors: [Color(0xFF22D3EE), Color(0xFFA855F7), Color(0xFFEC4899), Color(0xFF22D3EE)]).createShader(rect);
        _glow(canvas, c, R, const Color(0x80A855F7), size.width * .25);
      case GsAvatarFrame.dash:
        p.shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF10B981), Color(0xFF047857)]).createShader(rect);
        _glow(canvas, c, R, const Color(0x6610B981), size.width * .18);
      case GsAvatarFrame.none:
        return;
    }
    canvas.drawCircle(c, R, p);
    final white = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xEBFFFFFF)
      ..isAntiAlias = true;
    if (frame == GsAvatarFrame.court) {
      // inner white ring + 4 white ticks on the outer edge (repeating-conic-gradient, 10deg every 90deg)
      white.strokeWidth = math.max(1, r * .17);
      canvas.drawCircle(c, R - r * .5, white);
      white.strokeWidth = r * .5;
      for (var i = 0; i < 4; i++) {
        final a0 = (-5 + i * 90) * math.pi / 180 - math.pi / 2;
        canvas.drawArc(Rect.fromCircle(center: c, radius: R - r * .25), a0, 10 * math.pi / 180, false, white);
      }
    } else if (frame == GsAvatarFrame.dash) {
      white.strokeWidth = math.max(1, r * .2);
      final rad = R - r * .5;
      final n = math.max(8, (2 * math.pi * rad / (white.strokeWidth * 3)).round());
      for (var i = 0; i < n; i++) {
        canvas.drawArc(Rect.fromCircle(center: c, radius: rad), i * 2 * math.pi / n, math.pi / n, false, white);
      }
    }
  }

  void _glow(Canvas canvas, Offset c, double R, Color color, double blur) {
    canvas.drawCircle(c, R, Paint()..color = color..maskFilter = MaskFilter.blur(BlurStyle.normal, blur / 2));
  }

  @override
  bool shouldRepaint(_FramePainter o) => o.frame != frame || o.r != r;
}
