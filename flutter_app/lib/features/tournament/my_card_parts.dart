/// Drawing pieces of the health cards (js sharecard-health.js): heart, flame, heart-rate line, zone donut, badges, level.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import 'my_cards_base.dart';

const List<Color> zoneColors = [Color(0xFF38BDF8), Color(0xFF4ADE80), Color(0xFFFACC15), Color(0xFFFB923C), Color(0xFFEF4444)];

String hm(num min) => '${(min / 60).floor()}:${(min % 60).round().toString().padLeft(2, '0')}';

/// Heart-rate series of one workout: points (minute, bpm), lower bound of each zone, games as (start, end, close)
class HrSeries {
  const HrSeries({required this.pts, required this.zoneLo, required this.spans, required this.timeMin, required this.peak});
  final List<List<double>> pts;
  final List<int> zoneLo;
  final List<(double, double, bool)> spans;
  final int timeMin;
  final int peak;
}

/// An achievement badge: emoji + i18n key
typedef CardBadge = (String, String);

List<CardBadge> workoutBadges({required int? kcal, required int close, required int games, required List<int>? zoneMin, required int segCount, required int won}) {
  final out = <CardBadge>[];
  final hard = zoneMin == null || zoneMin.length < 5 ? 0 : zoneMin[2] + zoneMin[3] + zoneMin[4];
  if ((kcal ?? 0) >= 800) out.add(('🔥', 'wbBurner'));
  if (close >= 3) out.add(('💪', 'wbClutch'));
  if (games >= 8) out.add(('🏸', 'wbMarathon'));
  if (hard >= 30) out.add(('❤️', 'wbCardio'));
  if (segCount >= 3 && won == segCount) out.add(('👑', 'wbUnbeaten'));
  if (out.isEmpty) out.add(('✨', 'wbFresh'));
  return out.take(3).toList();
}

List<CardBadge> overviewBadges({required String kind, required int? kcal, required int sessions, required int games, required List<int>? zoneMin}) {
  final out = <CardBadge>[];
  if ((kcal ?? 0) >= 2000) out.add(('🔥', 'wbBurner'));
  if ((kind == 'week' && sessions >= 3) || (kind == 'month' && sessions >= 8) || (kind == 'year' && sessions >= 60)) out.add(('📅', 'wbConsistent'));
  if (games >= (kind == 'week' ? 20 : (kind == 'month' ? 60 : 500))) out.add(('🏸', 'wbMarathon'));
  final hard = zoneMin == null || zoneMin.length < 5 ? 0 : zoneMin[2] + zoneMin[3] + zoneMin[4];
  if (hard >= (kind == 'week' ? 60 : (kind == 'month' ? 200 : 1500))) out.add(('❤️', 'wbCardio'));
  if (out.isEmpty) out.add(('✨', 'wbFresh'));
  return out.take(3).toList();
}

void drawHeart(Canvas c, double x, double y, double s, Color col) {
  c.save();
  c.translate(x, y);
  c.scale(s / 24);
  final path = Path()
    ..moveTo(0, 9)
    ..cubicTo(-18, -4, -9, -16, 0, -6)
    ..cubicTo(9, -16, 18, -4, 0, 9)
    ..close();
  c.drawPath(path, Paint()..color = col..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
  c.drawPath(path, Paint()..color = col);
  c.restore();
}

void drawFlame(Canvas c, double x, double y, double s) {
  c.save();
  c.translate(x, y);
  c.scale(s / 100);
  final path = Path()
    ..moveTo(0, -60)
    ..cubicTo(10, -34, 40, -20, 38, 14)
    ..cubicTo(36, 40, 16, 52, 0, 52)
    ..cubicTo(-16, 52, -38, 40, -38, 12)
    ..cubicTo(-38, -4, -26, -14, -22, -30)
    ..cubicTo(-12, -22, -6, -14, -6, 0)
    ..cubicTo(10, -14, -4, -40, 0, -60)
    ..close();
  c.drawPath(path, Paint()..color = const Color(0xFFFB923C)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
  c.drawPath(path, Paint()..shader = ui.Gradient.linear(const Offset(0, -60), const Offset(0, 50), const [Color(0xFFFDE047), Color(0xFFFB923C), Color(0xFFDC2626)], const [0, .5, 1]));
  final inner = Path()
    ..moveTo(0, 6)
    ..cubicTo(14, 18, 14, 36, 0, 42)
    ..cubicTo(-14, 36, -14, 18, 0, 6);
  c.drawPath(inner, Paint()..color = const Color(0xE6FFF7C8));
  c.restore();
}

/// Heart rate line coloured by zone, games shaded behind it, a heart on the peak (js _schChart)
void drawHrChart(Canvas c, CardKit k, double x, double y, double w, double h, HrSeries s) {
  final pts = s.pts;
  if (pts.length < 2) return;
  final total = math.max(1, s.timeMin).toDouble();
  final vals = pts.map((p) => p[1]);
  final lo = ((vals.reduce(math.min) - 4) / 10).floor() * 10.0, hi = ((s.peak + 8) / 10).ceil() * 10.0;
  final px = x + 34, pw = w - 68, py = y + 56, ph = h - 96;
  double xx(double m) => px + pw * m / total;
  double yy(double v) => py + ph * (1 - (v - lo) / (hi - lo));
  for (final g in s.spans) {
    c.drawRect(Rect.fromLTWH(xx(g.$1), py, math.max(2, xx(g.$2) - xx(g.$1)), ph), Paint()..color = g.$3 ? const Color(0x33F59E0B) : const Color(0x12FFFFFF));
  }
  final grid = Paint()..color = const Color(0x1FFFFFFF)..strokeWidth = 2;
  for (var i = 0; i < 3; i++) {
    c.drawLine(Offset(px, py + ph * i / 2), Offset(px + pw, py + ph * i / 2), grid);
  }
  Color colour(double v) {
    var col = const Color(0xFF9CA3AF);
    for (var i = 0; i < s.zoneLo.length && i < 5; i++) {
      if (v >= s.zoneLo[i]) col = zoneColors[i];
    }
    return col;
  }
  final line = Paint()..strokeWidth = 7..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
  for (var i = 1; i < pts.length; i++) {
    line.color = colour((pts[i][1] + pts[i - 1][1]) / 2);
    c.drawLine(Offset(xx(pts[i - 1][0]), yy(pts[i - 1][1])), Offset(xx(pts[i][0]), yy(pts[i][1])), line);
  }
  final pk = pts.reduce((a, b) => b[1] > a[1] ? b : a);
  drawHeart(c, xx(pk[0]), yy(pk[1]) - 6, 46, const Color(0xFFEF4444));
  k.text(c, '${pk[1].round()}', math.min(px + pw - 30, math.max(px + 30, xx(pk[0]))), yy(pk[1]) - 40, 30, w: FontWeight.w800);
  k.text(c, '${lo.round()}', x + 18, py + ph + 4, 24, w: FontWeight.w600, color: k.p.dim, align: TextAlign.left);
  k.text(c, '${hi.round()}', x + 18, py + 10, 24, w: FontWeight.w600, color: k.p.dim, align: TextAlign.left);
  k.text(c, 'bpm', x + w - 18, y + 38, 24, w: FontWeight.w600, color: k.p.dim, align: TextAlign.right);
  k.text(c, '0:00', px + 10, y + h - 14, 24, w: FontWeight.w600, color: k.p.dim);
  k.text(c, hm(total), px + pw - 10, y + h - 14, 24, w: FontWeight.w600, color: k.p.dim);
}

/// Donut: minutes in each zone, average bpm in the middle (js _schDonut)
void drawZoneDonut(Canvas c, CardKit k, double cx, double cy, double r, List<int> zm, int? avg) {
  final sum = math.max(1, zm.fold<int>(0, (a, b) => a + b));
  final rect = Rect.fromCircle(center: Offset(cx, cy), radius: r);
  final p = Paint()..style = PaintingStyle.stroke..strokeWidth = 44;
  c.drawCircle(Offset(cx, cy), r, p..color = const Color(0x1AFFFFFF));
  var a0 = -math.pi / 2;
  for (var i = 0; i < zm.length && i < 5; i++) {
    if (zm[i] <= 0) continue;
    final a1 = a0 + zm[i] / sum * math.pi * 2;
    final from = a0 + .02, to = math.max(a0 + .03, a1 - .02);
    c.drawArc(rect, from, to - from, false, p..color = zoneColors[i]);
    a0 = a1;
  }
  k.text(c, (avg ?? 0) > 0 ? '$avg' : '–', cx, cy + 14, 70, w: FontWeight.w800);
  k.text(c, t('healthAvgBpm'), cx, cy + 52, 26, w: FontWeight.w600, color: k.p.dim);
}

/// Row of up to three achievement pills, centred (js _schBadges)
void drawBadges(Canvas c, CardKit k, double y, List<CardBadge> list) {
  final ws = <double>[];
  for (final b in list) {
    final tp = TextPainter(text: TextSpan(text: '${b.$1}  ${t(b.$2)}', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, fontFamily: Gs.fontFamily)), textDirection: TextDirection.ltr)..layout();
    ws.add(math.min(cardW - 140.0, tp.width + 64));
  }
  final total = ws.fold<double>(0, (a, b) => a + b) + (list.length - 1) * 16;
  var x = (cardW - total) / 2;
  for (var i = 0; i < list.length; i++) {
    c.drawRRect(k.rr(x, y, ws[i], 68, 34), Paint()..color = k.p.pill);
    k.text(c, '${list[i].$1}  ${t(list[i].$2)}', x + ws[i] / 2, y + 46, 32, w: FontWeight.w800, color: const Color(0xFFFFFFFF), maxWidth: ws[i] - 20);
    x += ws[i] + 16;
  }
}

/// Level of a range by minutes played (week: 1 h Rally, 3 h Smasher, 6 h Legend; month x4, year x48)
class CardLevel {
  CardLevel(this.lv, this.next, this.left, this.pct);
  final int lv;
  final int? next;
  final int left;
  final double pct;
  String get emoji => const ['🌱', '🏸', '💥', '👑'][lv];
}

CardLevel cardLevel(String kind, int totalMin) {
  final k = kind == 'year' ? 48 : (kind == 'month' ? 4 : 1);
  final steps = [0, 60 * k, 180 * k, 360 * k];
  var lv = 0;
  for (var i = 0; i < steps.length; i++) {
    if (totalMin >= steps[i]) lv = i;
  }
  final next = lv < 3 ? steps[lv + 1] : null;
  return CardLevel(lv, next, next == null ? 0 : next - totalMin, next == null ? 1 : (totalMin - steps[lv]) / (next - steps[lv]));
}
