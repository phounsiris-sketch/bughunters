/// Themed scene behind every share card (js sharecard.js _scBackdrop): gradient, then the theme art (halloween moon + house,
/// cny stars + lanterns, the anime / pirate / valentine scenes of fx.js). Shared by the my-cards and the tournament winner /
/// Hall of Fame card. PARITY GAP: the cny dragon and lion are not drawn (lanterns + sparks only).
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:godsmash/features/account/fx/special_fx.dart' show SpecialFxPainter, frnd;

import 'share_card.dart' show SharePalette;

const Map<String, String> _sceneEffect = {
  'halloween': 'bats', 'cny': 'lanterns', 'orbs': 'orbs', 'pirate': 'waves', 'reaper': 'butterflies', 'doraemon': 'sky', 'valentine': 'hearts', 'jujutsu': 'curse',
};

void _glow(Canvas c, double x, double y, double r, Color col) {
  c.drawCircle(Offset(x, y), r, Paint()..shader = ui.Gradient.radial(Offset(x, y), r, [col, const Color(0x00000000)]));
}

void _stars(Canvas c, double w, double y0, double span, int n, Color Function(double a) col, {double rmin = 1, double rmax = 3.2}) {
  for (var i = 0; i < n; i++) {
    c.drawCircle(Offset(frnd(i + 1) * w, y0 + frnd(i + 2) * span), rmin + frnd(i + 3) * (rmax - rmin), Paint()..color = col(.3 + frnd(i) * .6));
  }
}

/// Background gradient + theme scene of palette [id] on a [w] x [h] card
void paintShareScene(Canvas c, double w, double h, String id, SharePalette p) {
  c.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), p.bg, const [0, .55, 1]));
  switch (id) {
    case 'halloween':
      _halloween(c, w, h);
    case 'cny':
      _cny(c, w, h);
    case 'orbs' || 'pirate' || 'reaper' || 'doraemon' || 'valentine' || 'jujutsu':
      final k = w / 430;
      c.save();
      c.scale(k);
      SpecialFxPainter(effect: _sceneEffect[id]!, t: 3.4).paint(c, Size(430, h / k));
      c.restore();
    default:
      _glow(c, w / 2, 300, 620, const Color(0x14FFFFFF));
      _glow(c, w - 100, h - 100, 520, p.accent.withValues(alpha: .2));
  }
}

void _halloween(Canvas c, double w, double h) {
  _stars(c, w, 0, h * .6, 70, (a) => Color.fromRGBO(255, 255, 255, a), rmax: 3.2);
  _glow(c, w - 190, 210, 330, const Color(0x59FDBA74));
  c.drawCircle(Offset(w - 190, 210), 120, Paint()..shader = ui.Gradient.radial(Offset(w - 210, 190), 120, const [Color(0xFFFFE9B8), Color(0xFFF9C06B), Color(0xFFE8893A)], const [0, .7, 1]));
  final crater = Paint()..color = const Color(0x66B05C1E);
  for (final k in const [[-30.0, -30.0, 18.0], [30.0, 20.0, 14.0], [-10.0, 50.0, 11.0], [45.0, -40.0, 9.0]]) {
    c.drawCircle(Offset(w - 190 + k[0], 210 + k[1]), k[2], crater);
  }
  final web = Paint()..color = const Color(0x80E9D5FF)..style = PaintingStyle.stroke..strokeWidth = 2;
  for (var i = 1; i <= 6; i++) {
    c.drawLine(Offset.zero, Offset(i * 55.0, 330), web);
  }
  for (var i = 1; i <= 5; i++) {
    c.drawArc(Rect.fromCircle(center: Offset.zero, radius: i * 62.0), 0, math.pi / 2, false, web);
  }
  final dark = Paint()..color = const Color(0xFF0A0420);
  final hill = Path()
    ..moveTo(0, h)
    ..lineTo(0, h - 150)
    ..quadraticBezierTo(300, h - 190, 560, h - 130)
    ..quadraticBezierTo(820, h - 170, w, h - 140)
    ..lineTo(w, h)
    ..close();
  c.drawPath(hill, dark);
  c.drawRect(Rect.fromLTWH(w - 330, h - 330, 250, 200), dark);
  c.drawRect(Rect.fromLTWH(w - 270, h - 410, 60, 90), dark);
  c.drawPath(Path()..moveTo(w - 280, h - 410)..lineTo(w - 240, h - 470)..lineTo(w - 200, h - 410)..close(), dark);
  final win = Paint()..color = const Color(0xFFFDBA74);
  for (final k in [[w - 300, h - 290], [w - 240, h - 290], [w - 180, h - 250], [w - 250, h - 380]]) {
    c.drawRect(Rect.fromLTWH(k[0], k[1], 24, 32), win);
  }
  for (var i = 0; i < 4; i++) {
    final bx = 120.0 + i * 210, by = 460.0 + (i % 2) * 90;
    c.drawPath(Path()..moveTo(bx, by)..quadraticBezierTo(bx + 30, by - 36, bx + 66, by)..quadraticBezierTo(bx + 33, by - 10, bx, by)..close(), dark);
  }
}

void _cny(Canvas c, double w, double h) {
  for (var i = 0; i < 40; i++) {
    c.drawCircle(Offset(frnd(i + 1) * w, 200 + frnd(i + 2) * (h - 500)), 1.5 + frnd(i + 3) * 3, Paint()..color = Color.fromRGBO(252, 211, 77, .25 + frnd(i) * .6));
  }
  final k = w / 430;
  c.save();
  c.scale(k);
  SpecialFxPainter(effect: 'lanterns', t: 3.4).paint(c, Size(430, h / k));
  c.restore();
}
