/// Health share cards (js sharecard-health.js): one finished workout and the week / month / year overview.
/// Plain data in, numbers come from health_engine (Workout, RangeSummary); this file only draws.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import 'my_card_parts.dart';
import 'my_cards_base.dart';

/// Stacked bar of minutes per heart-rate zone inside a panel (overview card)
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
    c.drawRect(Rect.fromLTWH(x, y + 52, w, 34), Paint()..color = zoneColors[i]);
    x += w;
  }
}

/// Heart-rate line, zone donut + calories, three tiles (js drawWorkoutCard); returns the y below them
double _workoutMiddle(Canvas c, CardKit k, double y0, WorkoutCard x) {
  final p = k.p, sq = k.square;
  const w = cardW;
  var y = y0;
  final hr = x.hr;
  if (hr != null && hr.pts.length > 1) {
    final ch = sq ? 250.0 : 340.0;
    k.panel(c, 70, y, w - 140, ch, r: 34);
    drawHrChart(c, k, 70, y, w - 140, ch, hr);
    y += ch + 24;
  }
  final ph = sq ? 270.0 : 340.0, half = (w - 140 - 24) / 2;
  final zm = x.zoneMin;
  if (zm != null) {
    k.panel(c, 70, y, half, ph, r: 34);
    drawZoneDonut(c, k, 70 + half / 2, y + ph / 2 - (sq ? 6 : 10), sq ? 86 : 108, zm, x.avg);
    final lx = 70 + 34.0, seg = (half - 68) / 5;
    for (var i = 0; i < 5; i++) {
      c.drawRect(Rect.fromLTWH(lx + i * seg, y + ph - 30, seg - 6, 8), Paint()..color = zoneColors[i]);
    }
  }
  final rx = 70 + half + 24;
  k.panel(c, rx, y, half, ph, r: 34);
  final kc = x.kcal;
  if (kc != null) {
    drawFlame(c, rx + half / 2, y + (sq ? 74 : 92), sq ? 100 : 130);
    k.text(c, '$kc', rx + half / 2, y + (sq ? 186 : 236), sq ? 78 : 96, w: FontWeight.w800);
    k.text(c, t('healthKcal'), rx + half / 2, y + (sq ? 222 : 276), 26, w: FontWeight.w600, color: p.dim);
    final slices = math.max(1, (kc / 285).round()), shown = math.min(slices, 8);
    k.text(c, '${'🍕' * shown}${slices > 8 ? '+${slices - 8}' : ''}', rx + half / 2, y + ph - (sq ? 16 : 22), sq ? 28 : 34, w: FontWeight.w400);
  } else {
    k.text(c, t('healthAddDetails'), rx + half / 2, y + ph / 2, 30, w: FontWeight.w600, color: p.dim, maxWidth: half - 40);
  }
  y += ph + 24;
  final th = sq ? 130.0 : 160.0;
  k.tiles(c, y, th, [('${x.peak ?? '–'}', t('healthPeakBpm')), ('${x.games}', t('gamesWord')), ('${x.wins}–${x.segs.isEmpty ? x.games - x.wins : x.segs.length - x.wins}', t('healthRecordTile'))]);
  return y + th + 22;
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
    this.hr,
    this.close = 0,
    this.segScores = const [],
  });
  final String date, time;
  final int totalMin, games, wins;
  final num onCourt;
  final int? kcal, avg, peak;
  final List<int>? zoneMin;

  /// per game: (won, close)
  final List<(bool, bool)> segs;

  /// heart-rate line data (null = no line) and the number of close games
  final HrSeries? hr;
  final int close;

  /// per game: (mine, their) points, same order as [segs]
  final List<(num, num)> segScores;

  List<CardBadge> get badges => workoutBadges(kcal: kcal, close: close, games: games, zoneMin: zoneMin, segCount: segs.length, won: wins);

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
    k.glowText(c, hm(totalMin), w / 2, y + (sq ? 150 : 200), sq ? 170 : 220);
    k.shuttle(c, 140, y + (sq ? 70 : 100), sq ? 100 : 130, -28, p.text, .96);
    k.shuttle(c, w - 140, y + (sq ? 60 : 90), sq ? 80 : 100, 24, p.accent, .96);
    k.text(c, '${t('healthOnCourtTile')} ${hm(onCourt)}  +  ${t('healthRestTile')} ${hm(math.max(0, totalMin - onCourt))}', w / 2, y + (sq ? 150 : 200) + 52, 28, w: FontWeight.w600, color: p.dim, maxWidth: w - 140);
    y += sq ? 210 : 270;
    y = _workoutMiddle(c, k, y, this);
    if (!sq && segs.isNotEmpty) {
      final n = segs.length, cw = math.min(100.0, (w - 140 - (n - 1) * 10) / n), sx = (w - (n * cw + (n - 1) * 10)) / 2;
      for (var i = 0; i < n; i++) {
        final x = sx + i * (cw + 10), g = segs[i];
        c.drawRRect(k.rr(x, y, cw, 84, 18), Paint()..color = g.$1 ? const Color(0xFF16A34A) : const Color(0xFFDC2626));
        if (g.$2) c.drawRRect(k.rr(x, y, cw, 84, 18), Paint()..color = const Color(0xFFFBBF24)..style = PaintingStyle.stroke..strokeWidth = 5);
        final sc = i < segScores.length ? '${segScores[i].$1}-${segScores[i].$2}' : '';
        if (sc.isNotEmpty) k.text(c, sc, x + cw / 2, y + 40, 26, w: FontWeight.w800, color: const Color(0xFFFFFFFF), maxWidth: cw - 8);
        k.text(c, '${g.$2 ? '🔥' : ''}${g.$1 ? t('winShort') : t('lossShort')}', x + cw / 2, y + (sc.isEmpty ? 54 : 70), sc.isEmpty ? 30 : 22, w: sc.isEmpty ? FontWeight.w800 : FontWeight.w600, color: const Color(0xFFFFFFFF), maxWidth: cw - 8);
      }
      y += 84 + 26;
    }
    drawBadges(c, k, y, badges);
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
    k.glowText(c, hm(totalMin), w / 2, y + (sq ? 120 : 170), sq ? 170 : 220);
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
    drawBadges(c, k, y + (sq ? 70 : 90), overviewBadges(kind: kind, kcal: kcal, sessions: sessions, games: games, zoneMin: zoneMin));
    k.foot(c);
  }
}
