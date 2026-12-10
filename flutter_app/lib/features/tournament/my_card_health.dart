/// Health share cards (js sharecard-health.js): one finished workout and the week / month / year overview.
/// Plain data in, numbers come from health_engine (Workout, RangeSummary); this file only draws.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import 'my_cards_base.dart';

const List<Color> _zoneColors = [Color(0xFF38BDF8), Color(0xFF4ADE80), Color(0xFFFACC15), Color(0xFFFB923C), Color(0xFFEF4444)];

String _hm(num min) => '${(min / 60).floor()}:${(min % 60).round().toString().padLeft(2, '0')}';

/// Stacked bar of minutes per heart-rate zone inside a panel
void _zoneBar(Canvas c, CardKit k, double y, double ph, List<int> zm) {
  final sum = zm.fold<int>(0, (a, b) => a + b);
  if (sum <= 0) return;
  k.panel(c, 70, y, cardW - 140, ph);
  k.text(c, t('healthZonesTitle'), 100, y + 36, 24, w: FontWeight.w600, color: k.p.dim, align: TextAlign.left);
  var x = 100.0;
  final tw = cardW - 140 - 60;
  for (var i = 0; i < zm.length; i++) {
    final w = tw * zm[i] / sum;
    if (w < 1) continue;
    c.drawRect(Rect.fromLTWH(x, y + 52, w, 34), Paint()..color = _zoneColors[i]);
    x += w;
  }
}

class WorkoutCard extends MyCard {
  const WorkoutCard({
    required this.date,
    required this.time,
    required this.totalMin,
    required this.onCourt,
    required this.games,
    required this.wins,
    this.kcal,
    this.avg,
    this.peak,
    this.zoneMin,
    this.segs = const [],
  });
  final String date, time;
  final int totalMin, games, wins;
  final num onCourt;
  final int? kcal, avg, peak;
  final List<int>? zoneMin;

  /// per game: (won, close)
  final List<(bool, bool)> segs;

  @override
  String get titleKey => 'shareWorkoutTitle';

  @override
  void draw(Canvas c, CardKit k) {
    final p = k.p, sq = k.square;
    const w = cardW;
    k.backdrop(c);
    k.head(c, t('healthBadminton'), time.isEmpty ? date : '$date  ·  $time');
    var y = k.top + (sq ? 150 : 190);
    k.text(c, t('healthDuration').toUpperCase(), w / 2, y, 28, color: p.dim);
    k.glowText(c, _hm(totalMin), w / 2, y + (sq ? 150 : 200), sq ? 170 : 220);
    k.shuttle(c, 140, y + (sq ? 70 : 100), sq ? 100 : 130, -28, p.text, .96);
    k.shuttle(c, w - 140, y + (sq ? 60 : 90), sq ? 80 : 100, 24, p.accent, .96);
    k.text(c, '${t('healthOnCourtTile')} ${_hm(onCourt)}  +  ${t('healthRestTile')} ${_hm(math.max(0, totalMin - onCourt))}', w / 2, y + (sq ? 150 : 200) + 52, 28, w: FontWeight.w600, color: p.dim, maxWidth: w - 140);
    y += sq ? 230 : 290;
    // calories panel
    final ph = sq ? 200.0 : 260.0;
    k.panel(c, 70, y, w - 140, ph);
    if (kcal != null) {
      k.text(c, '$kcal', w / 2, y + ph * .56, sq ? 96 : 120, w: FontWeight.w800);
      k.text(c, '${t('healthKcal')}  ·  ${math.max(1, (kcal! / 285).round())} 🍕', w / 2, y + ph - 34, 28, w: FontWeight.w600, color: p.dim, maxWidth: w - 200);
    } else {
      k.text(c, t('healthAddDetails'), w / 2, y + ph / 2, 30, w: FontWeight.w600, color: p.dim, maxWidth: w - 200);
    }
    y += ph + 24;
    final zm = zoneMin;
    if (zm != null) {
      final zh = sq ? 120.0 : 150.0;
      _zoneBar(c, k, y, zh, zm);
      y += zh + 24;
    }
    k.tiles(c, y, sq ? 130 : 160, [('${peak ?? '–'}', t('healthPeakBpm')), ('$games', t('gamesWord')), ('$wins–${segs.isEmpty ? games - wins : segs.length - wins}', t('healthRecordTile'))]);
    y += (sq ? 130 : 160) + 24;
    if (!sq && segs.isNotEmpty) {
      final n = segs.length, cw = math.min(100.0, (w - 140 - (n - 1) * 10) / n), sx = (w - (n * cw + (n - 1) * 10)) / 2;
      for (var i = 0; i < n; i++) {
        final x = sx + i * (cw + 10), g = segs[i];
        c.drawRRect(k.rr(x, y, cw, 84, 18), Paint()..color = g.$1 ? const Color(0xFF16A34A) : const Color(0xFFDC2626));
        if (g.$2) c.drawRRect(k.rr(x, y, cw, 84, 18), Paint()..color = const Color(0xFFFBBF24)..style = PaintingStyle.stroke..strokeWidth = 5);
        k.text(c, g.$1 ? t('winShort') : t('lossShort'), x + cw / 2, y + 54, 30, w: FontWeight.w800, color: const Color(0xFFFFFFFF));
      }
    }
    k.foot(c);
  }
}

class OverviewCard extends MyCard {
  const OverviewCard({
    required this.title,
    required this.kind,
    required this.totalMin,
    required this.sessions,
    required this.games,
    required this.buckets,
    required this.avgBucket,
    this.kcal,
    this.avg,
    this.zoneMin,
    this.active = 0,
  });
  final String title, kind;
  final int totalMin, sessions, games, active, avgBucket;
  final int? kcal, avg;
  final List<int>? zoneMin;

  /// (label, minutes) per bar
  final List<(String, num)> buckets;

  @override
  String get titleKey => 'shareOverviewTitle';

  @override
  void draw(Canvas c, CardKit k) {
    final p = k.p, sq = k.square;
    const w = cardW;
    k.backdrop(c);
    k.head(c, t('healthTitle'), title);
    var y = k.top + (sq ? 150 : 190);
    k.glowText(c, _hm(totalMin), w / 2, y + (sq ? 120 : 170), sq ? 170 : 220);
    k.shuttle(c, 140, y + (sq ? 40 : 70), sq ? 100 : 130, -28, p.text, .96);
    k.shuttle(c, w - 140, y + (sq ? 30 : 60), sq ? 80 : 100, 24, p.accent, .96);
    y += sq ? 170 : 230;
    // bars, best one crowned, dashed average line
    final ch = sq ? 300.0 : 430.0;
    k.panel(c, 70, y, w - 140, ch);
    final n = buckets.length;
    if (n > 0) {
      const px = 100.0, pw = w - 200;
      final py = y + 70, ph = ch - 130, slot = pw / n, bw = math.min(54.0, slot * .62);
      final mx = buckets.fold<num>(60, (m, b) => math.max(m, b.$2)).toDouble();
      var best = -1;
      num bestMin = 0;
      for (var i = 0; i < n; i++) {
        if (buckets[i].$2 > bestMin) {
          bestMin = buckets[i].$2;
          best = i;
        }
      }
      for (var i = 0; i < n; i++) {
        final b = buckets[i], x = px + i * slot + (slot - bw) / 2;
        final bh = b.$2 > 0 ? math.max(10.0, ph * b.$2 / mx) : 0.0;
        if (b.$2 > 0) {
          c.drawRRect(k.rr(x, py + ph - bh, bw, bh, math.min(14, bw / 2)), Paint()..shader = ui.Gradient.linear(Offset(0, py + ph - bh), Offset(0, py + ph), [p.accent, p.pill]));
        } else {
          c.drawRect(Rect.fromLTWH(x, py + ph - 6, bw, 6), Paint()..color = const Color(0x24FFFFFF));
        }
        if (b.$1.isNotEmpty) k.text(c, b.$1, x + bw / 2, py + ph + 40, n > 12 ? 22 : 26, w: FontWeight.w600, color: p.dim);
        if (i == best) k.text(c, '👑', x + bw / 2, py + ph - bh - 12, 40, w: FontWeight.w400);
      }
      if (avgBucket > 0) {
        final ay = py + ph - ph * avgBucket / mx;
        for (var x = px; x < px + pw; x += 22) {
          c.drawLine(Offset(x, ay), Offset(math.min(x + 10, px + pw), ay), Paint()..color = const Color(0x8CFFFFFF)..strokeWidth = 3);
        }
      }
    }
    y += ch + 24;
    final th = sq ? 130.0 : 160.0;
    k.tiles(c, y, th, [('$sessions', t('healthSessions')), ('$games', t('gamesWord')), (kcal == null ? '–' : '$kcal', t('healthKcal')), (avg == null || avg == 0 ? '–' : '$avg', t('healthAvgBpm'))], gap: 18);
    y += th + 24;
    final zm = zoneMin;
    if (zm != null && zm.fold<int>(0, (a, b) => a + b) > 0) {
      final zh = sq ? 120.0 : 150.0;
      _zoneBar(c, k, y, zh, zm);
      y += zh + 22;
    }
    k.text(c, '🔥 $active ${t(kind == 'year' ? 'scActiveMonths' : 'scActiveDays')}', w / 2, y + 40, sq ? 44 : 54, w: FontWeight.w800, maxWidth: w - 140);
    k.foot(c);
  }
}
