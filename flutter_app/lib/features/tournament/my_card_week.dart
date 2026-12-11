/// One game day picked from a week / month / year (js drawWeekSessionCard): duration, calories, heart-rate line, three tiles
/// and the "my range" gimmick: the days as bars with this day lit, plus a level bar.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import 'my_card_health.dart';
import 'my_card_parts.dart';
import 'my_cards_base.dart';

/// One bar of the range: bucket key ("YYYY-MM-DD" or "YYYY-MM" for a year), label, minutes
typedef WeekBucket = (String, String, num);

class WeekSessionCard extends MyCard {
  const WeekSessionCard({
    required this.workout,
    required this.dateKey,
    required this.title,
    required this.kind,
    required this.totalMin,
    required this.buckets,
    required this.index,
    required this.count,
  });
  final WorkoutCard workout;

  /// "YYYY-MM-DD" of the picked workout
  final String dateKey;
  final String title, kind;

  /// minutes of the whole range (for the level)
  final int totalMin;
  final List<WeekBucket> buckets;
  final int index, count;

  @override
  String get titleKey => 'shareWorkoutTitle';

  @override
  void draw(Canvas c, CardKit k) {
    final p = k.p, sq = k.square, w = workout;
    const W = cardW;
    k.backdrop(c);
    k.head(c, t('healthBadminton'), w.time.isEmpty ? w.date : '${w.date}  ·  ${w.time}');
    var y = k.top + (sq ? 140 : 180);
    final half = (W - 140 - 24) / 2, ph = sq ? 230.0 : 310.0;
    // duration | calories
    k.panel(c, 70, y, half, ph, r: 34);
    k.text(c, t('healthDuration').toUpperCase(), 70 + half / 2, y + 52, 26, color: p.dim);
    k.glowText(c, hm(w.totalMin), 70 + half / 2, y + ph / 2 + (sq ? 38 : 44), sq ? 110 : 128);
    k.text(c, '${t('healthOnCourtTile')} ${hm(w.onCourt)}  +  ${t('healthRestTile')} ${hm(math.max(0, w.totalMin - w.onCourt))}', 70 + half / 2, y + ph - 28, 23, w: FontWeight.w600, color: p.dim, maxWidth: half - 30);
    final rx = 70 + half + 24;
    k.panel(c, rx, y, half, ph, r: 34);
    final kc = w.kcal;
    if (kc != null) {
      drawFlame(c, rx + half / 2, y + (sq ? 66 : 84), sq ? 86 : 110);
      k.text(c, '$kc', rx + half / 2, y + (sq ? 168 : 222), sq ? 76 : 92, w: FontWeight.w800);
      k.text(c, '${t('healthKcal')}${kc >= 285 ? '  ·  ${'🍕' * math.min(5, (kc / 285).round())}' : ''}', rx + half / 2, y + ph - 26, 26, w: FontWeight.w600, color: p.dim, maxWidth: half - 30);
    } else {
      k.text(c, t('healthAddDetails'), rx + half / 2, y + ph / 2, 28, w: FontWeight.w600, color: p.dim, maxWidth: half - 40);
    }
    y += ph + 24;
    // heart-rate line
    final ch = sq ? 260.0 : 360.0;
    k.panel(c, 70, y, W - 140, ch, r: 34);
    final hr = w.hr;
    if (hr != null && hr.pts.length > 1) {
      drawHrChart(c, k, 70, y, W - 140, ch, hr);
    } else {
      k.text(c, t('healthAddDetails'), W / 2, y + ch / 2, 30, w: FontWeight.w600, color: p.dim, maxWidth: W - 200);
    }
    y += ch + 24;
    // avg / peak / record
    final th = sq ? 110.0 : 140.0, bw = (W - 140 - 48) / 3;
    final record = '${w.wins}–${w.segs.isEmpty ? w.games - w.wins : w.segs.length - w.wins}';
    final tiles = [('${(w.avg ?? 0) > 0 ? w.avg : '–'}', t('healthAvgBpm')), ('${w.peak ?? '–'}', t('healthPeakBpm')), (record, '${t('healthRecordTile')} · ${w.games} ${t('gamesWord')}')];
    for (var i = 0; i < 3; i++) {
      final x = 70 + i * (bw + 24);
      k.panel(c, x, y, bw, th, r: 34);
      k.text(c, tiles[i].$1, x + bw / 2, y + (sq ? 66 : 82), sq ? 54 : 66, w: FontWeight.w800, maxWidth: bw - 20);
      k.text(c, tiles[i].$2, x + bw / 2, y + th - 20, 22, w: FontWeight.w600, color: p.dim, maxWidth: bw - 16);
    }
    y += th + 24;
    // my range gimmick
    final gh = sq ? 300.0 : 410.0, lvl = cardLevel(kind, totalMin);
    k.panel(c, 70, y, W - 140, gh, r: 34);
    k.text(c, '${t('scMyRange').toUpperCase()}  ·  $title', 104, y + 48, 28, w: FontWeight.w800, color: p.accent, align: TextAlign.left, maxWidth: W - 420);
    k.text(c, t('scSessionOf').replaceAll('{n}', '${index + 1}').replaceAll('{m}', '$count'), W - 104, y + 48, 26, color: p.dim, align: TextAlign.right, maxWidth: 300);
    final n = buckets.length;
    if (n > 0) {
      final px = 104.0, pw = W - 208, py = y + 78, bh0 = gh - (sq ? 190 : 230), slot = pw / n, bwid = math.min(46.0, slot * .62);
      final mx = buckets.fold<num>(60, (m, b) => math.max(m, b.$3)).toDouble();
      for (var i = 0; i < n; i++) {
        final b = buckets[i], x = px + i * slot + (slot - bwid) / 2;
        final lit = b.$1 == (b.$1.length == 7 && dateKey.length >= 7 ? dateKey.substring(0, 7) : dateKey);
        final bh = b.$3 > 0 ? math.max(10.0, bh0 * b.$3 / mx) : 0.0;
        if (b.$3 > 0) {
          final rect = k.rr(x, py + bh0 - bh, bwid, bh, math.min(12, bwid / 2));
          if (lit) c.drawRRect(rect, Paint()..color = p.accent..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
          c.drawRRect(rect, Paint()..shader = ui.Gradient.linear(Offset(0, py + bh0 - bh), Offset(0, py + bh0), [lit ? p.accent : const Color(0x80FFFFFF), lit ? p.pill : const Color(0x2EFFFFFF)]));
        } else {
          c.drawRect(Rect.fromLTWH(x, py + bh0 - 5, bwid, 5), Paint()..color = const Color(0x24FFFFFF));
        }
        if (b.$2.isNotEmpty) k.text(c, b.$2, x + bwid / 2, py + bh0 + 34, n > 12 ? 20 : 24, w: lit ? FontWeight.w800 : FontWeight.w600, color: lit ? p.text : p.dim);
        if (lit) k.text(c, '🏸', x + bwid / 2, py + bh0 - bh - 10, 34, w: FontWeight.w400);
      }
    }
    // level bar
    final ly = y + gh - (sq ? 66 : 82);
    c.drawRRect(k.rr(104, ly, W - 208, 24, 12), Paint()..color = const Color(0x24FFFFFF));
    c.drawRRect(k.rr(104, ly, math.max(24, (W - 208) * lvl.pct), 24, 12), Paint()..shader = ui.Gradient.linear(const Offset(104, 0), const Offset(W - 104, 0), [p.pill, p.accent]));
    k.text(c, '${lvl.emoji}  ${t('scLv${lvl.lv}')}', 104, ly + 58, 28, w: FontWeight.w800, align: TextAlign.left, maxWidth: 400);
    final nx = lvl.next;
    k.text(c, nx == null ? t('scMaxLevel') : t('scToNext').replaceAll('{min}', '${lvl.left}').replaceAll('{name}', t('scLv${lvl.lv + 1}')), W - 104, ly + 58, 24, w: FontWeight.w600, color: p.dim, align: TextAlign.right, maxWidth: 520);
    y += gh + 22;
    drawBadges(c, k, y, w.badges);
    k.foot(c);
  }
}
