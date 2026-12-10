/// "Share my stats card" (js sharecard.js drawShareCard): avatar, name, level + rank, rating, three facts, best partner,
/// rating trend, last-5 form. All numbers arrive ready from the stats engine; nothing is recalculated here.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import 'my_cards_base.dart';

class PlayerCardPartner {
  const PlayerCardPartner({required this.name, required this.n, required this.ratePct});
  final String name;
  final int n;
  final int ratePct;
}

class PlayerCard extends MyCard {
  const PlayerCard({
    required this.name,
    this.level = '',
    this.rank = 0,
    this.rating,
    this.winRate,
    this.played = 0,
    this.streak = 0,
    this.partner,
    this.trend,
    this.form = const [],
    this.period = '',
    this.group = '',
    this.avatar,
  });
  final String name, level, period, group;
  final int rank;
  final String? rating;
  final int? winRate;
  final int played;

  /// > 0 win streak, < 0 loss streak
  final int streak;
  final PlayerCardPartner? partner;
  final List<double>? trend;

  /// newest first, true = won
  final List<bool> form;
  final ui.Image? avatar;

  @override
  String get titleKey => 'shareCardTitle';

  @override
  void draw(Canvas c, CardKit k) {
    final p = k.p, sq = k.square;
    const w = cardW;
    k.backdrop(c);
    k.head(c, '', group.isEmpty ? period : '$period  ·  $group');
    // avatar with accent ring
    final ay = k.top + (sq ? 190 : 270), ar = sq ? 110.0 : 140.0;
    c.drawCircle(Offset(w / 2, ay), ar + 8, Paint()..color = p.accent..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
    c.drawCircle(Offset(w / 2, ay), ar + 8, Paint()..color = p.accent);
    c.save();
    c.clipPath(Path()..addOval(Rect.fromCircle(center: Offset(w / 2, ay), radius: ar)));
    final im = avatar;
    if (im != null) {
      final s = math.min(im.width, im.height).toDouble();
      c.drawImageRect(im, Rect.fromLTWH((im.width - s) / 2, (im.height - s) / 2, s, s), Rect.fromCircle(center: Offset(w / 2, ay), radius: ar), Paint());
    } else {
      c.drawRect(Rect.fromCircle(center: Offset(w / 2, ay), radius: ar), Paint()..color = p.pill);
      k.text(c, (name.isEmpty ? '?' : name.characters.first).toUpperCase(), w / 2, ay + ar * .36, ar, w: FontWeight.w800, color: const Color(0xFFFFFFFF));
    }
    c.restore();
    // name, level, rank
    final ny = ay + ar + (sq ? 80 : 100);
    k.text(c, name, w / 2, ny, sq ? 60 : 68, w: FontWeight.w800, maxWidth: w - 160);
    final chips = [if (level.isNotEmpty) level, if (rank > 0) '#$rank'];
    var cx = w / 2 - (chips.length * 150 + (chips.length - 1) * 16) / 2;
    for (final s in chips) {
      k.pill(c, cx, ny + 26, 150, 56, s);
      cx += 166;
    }
    // rating
    final ry = ny + (sq ? 272 : 335);
    k.text(c, t('homeRating').toUpperCase(), w / 2, ry - (sq ? 150 : 210), 30, color: p.dim);
    k.glowText(c, rating ?? '–', w / 2, ry, sq ? 190 : 250);
    k.shuttle(c, 150, ry - (sq ? 80 : 120), sq ? 110 : 140, -28, p.text, .96);
    k.shuttle(c, w - 150, ry - (sq ? 100 : 150), sq ? 80 : 100, 24, p.accent, .96);
    // three facts
    final fy = ry + (sq ? 50 : 80);
    final st = streak > 0 ? '$streak${t('winShort')}' : (streak < 0 ? '${-streak}${t('lossShort')}' : '–');
    const bw = 300.0, gap = 30.0;
    final fx = (w - (bw * 3 + gap * 2)) / 2;
    final facts = [(winRate == null ? '–' : '$winRate%', t('winRate')), ('$played', t('gamesWord')), (st, t('streak'))];
    for (var i = 0; i < 3; i++) {
      final x = fx + i * (bw + gap);
      k.panel(c, x, fy, bw, 190);
      k.text(c, facts[i].$1, x + bw / 2, fy + 100, 76, w: FontWeight.w800, maxWidth: bw - 20);
      k.text(c, facts[i].$2, x + bw / 2, fy + 150, 26, w: FontWeight.w600, color: p.dim, maxWidth: bw - 20);
    }
    var y = fy + 190 + (sq ? 50 : 58);
    final bp = partner;
    if (bp != null) {
      k.panel(c, 90, y, w - 180, 130);
      k.text(c, t('bestPartner').toUpperCase(), 130, y + 48, 26, color: p.dim, align: TextAlign.left);
      k.text(c, bp.name, 130, y + 100, 44, w: FontWeight.w800, align: TextAlign.left, maxWidth: 560);
      k.text(c, '${bp.ratePct}%', w - 130, y + 90, 60, w: FontWeight.w800, color: p.accent, align: TextAlign.right);
      k.text(c, '${bp.n} ${t('gamesWord')}', w - 130, y + 118, 24, w: FontWeight.w600, color: p.dim, align: TextAlign.right);
      y += 130 + (sq ? 36 : 40);
    }
    final tr = trend;
    if (!sq && tr != null && tr.length > 1) {
      _trend(c, k, y, tr);
      y += 160 + 24;
    }
    if (form.isNotEmpty) _form(c, k, y);
    k.foot(c);
  }

  void _trend(Canvas c, CardKit k, double y, List<double> v) {
    final p = k.p;
    const w = cardW, px0 = 130.0, px1 = w - 130, ph = 160.0;
    final gy0 = y + 50, gh = ph - 90;
    k.panel(c, 90, y, w - 180, ph);
    k.text(c, t('homeRating').toUpperCase(), 130, y + 40, 24, color: p.dim, align: TextAlign.left);
    final lo = v.reduce(math.min), hi = v.reduce(math.max);
    double dx(int i) => px0 + (px1 - px0) * i / (v.length - 1);
    double dy(double x) => gy0 + gh - (hi == lo ? gh / 2 : (x - lo) / (hi - lo) * gh);
    final line = Path()..moveTo(dx(0), dy(v[0]));
    for (var i = 1; i < v.length; i++) {
      line.lineTo(dx(i), dy(v[i]));
    }
    final fill = Path.from(line)..lineTo(dx(v.length - 1), gy0 + gh + 20)..lineTo(dx(0), gy0 + gh + 20)..close();
    c.drawPath(fill, Paint()..shader = ui.Gradient.linear(Offset(0, gy0), Offset(0, gy0 + gh + 20), [p.accent.withValues(alpha: .28), const Color(0x00000000)]));
    c.drawPath(line, Paint()..shader = ui.Gradient.linear(const Offset(px0, 0), const Offset(px1, 0), [p.pill, p.accent])..style = PaintingStyle.stroke..strokeWidth = 8..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
    final last = Offset(dx(v.length - 1), dy(v.last));
    c.drawCircle(last, 11, Paint()..color = p.text);
    c.drawCircle(last, 11, Paint()..color = p.accent..style = PaintingStyle.stroke..strokeWidth = 5);
    k.text(c, '${v.last.round()}', w - 130, y + 40, 26, w: FontWeight.w800, align: TextAlign.right);
  }

  void _form(Canvas c, CardKit k, double y) {
    final p = k.p;
    const w = cardW, fw = 84.0, fg = 18.0, fh = 100.0;
    final n = form.length;
    final fpw = math.min(w - 180, n * fw + (n - 1) * fg + 80);
    k.panel(c, (w - fpw) / 2, y, fpw, fh);
    final fx = w / 2 - (n * fw + (n - 1) * fg) / 2;
    for (var i = 0; i < n; i++) {
      final bx = fx + i * (fw + fg), by = y + (fh - 64) / 2, won = form[i];
      if (won) {
        c.drawRRect(k.rr(bx, by, fw, 64, 20), Paint()..color = p.pill);
        c.drawRRect(k.rr(bx, by, fw, 64, 20), Paint()..color = p.accent..style = PaintingStyle.stroke..strokeWidth = 3);
      } else {
        c.drawRRect(k.rr(bx, by, fw, 64, 20), Paint()..color = p.dim..style = PaintingStyle.stroke..strokeWidth = 3);
      }
      k.text(c, won ? t('winShort') : t('lossShort'), bx + fw / 2, by + 44, 32, w: FontWeight.w800, color: won ? const Color(0xFFFFFFFF) : p.dim);
    }
  }
}
