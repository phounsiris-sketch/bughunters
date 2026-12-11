/// The tournament winner card (js drawTournamentCard, v257 podium) and the share sheet around it.
/// Drawn with a Canvas from simple shapes (no assets), 1080 x 1920 (story) or 1080 x 1350 (square), then shared or saved as PNG.
/// The palettes are the web SC_THEMES. Themed backdrop art lives in share_scene.dart;
/// every theme gets its gradient, court lines and shuttles.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '_contracts.dart';
import 'controller.dart';
import 'engine.dart' show J;
import 'hof.dart';
import 'card_save.dart';
import 'share_scene.dart';
import 'widgets.dart' show hofColor, hofMetal;

class SharePalette {
  const SharePalette({required this.bg, required this.card, required this.edge, required this.text, required this.dim, required this.accent, required this.pill});
  final List<Color> bg;
  final Color card, edge, text, dim, accent, pill;
}

Color _c(int v) => Color(0xFF000000 | v);

/// js SC_THEMES + the default look. Card panels are 90% see-through like the web (alpha .10).
final Map<String, SharePalette> sharePalettes = {
  'default': SharePalette(bg: [_c(0x052e22), _c(0x0b4f36), _c(0x15803d)], card: const Color(0x1A04241A), edge: _c(0x86efac), text: const Color(0xFFFFFFFF), dim: _c(0xd1fae5), accent: _c(0xfde047), pill: _c(0x15803d)),
  'halloween': SharePalette(bg: [_c(0x0f0826), _c(0x1b0f45), _c(0x33176e)], card: const Color(0x1A251650), edge: _c(0x7a4fd0), text: _c(0xf6f0ff), dim: _c(0xd3c5ee), accent: _c(0xfdba74), pill: _c(0xc2410c)),
  'cny': SharePalette(bg: [_c(0x1c0303), _c(0x4a0a0a), _c(0x7a1212)], card: const Color(0x1A4F1010), edge: _c(0xe0a43a), text: _c(0xfff7e6), dim: _c(0xf5d9b0), accent: _c(0xfcd34d), pill: _c(0xb91c1c)),
  'orbs': SharePalette(bg: [_c(0x0a3b3f), _c(0x137a6c), _c(0x25a07c)], card: const Color(0x1A104A98), edge: _c(0xfbbf24), text: const Color(0xFFFFFFFF), dim: _c(0xdbeafe), accent: _c(0xfbbf24), pill: _c(0xc2410c)),
  'pirate': SharePalette(bg: [_c(0x040d24), _c(0x0a2152), _c(0x12399a)], card: const Color(0x1A133573), edge: _c(0xfbbf24), text: _c(0xfff8e7), dim: _c(0xe7ddc2), accent: _c(0xfbbf24), pill: _c(0xdc2626)),
  'reaper': SharePalette(bg: [_c(0x050508), _c(0x0c0c14), _c(0x161620)], card: const Color(0x1A1B1B24), edge: _c(0xa1a1aa), text: _c(0xfafafa), dim: _c(0xd4d4d8), accent: _c(0xfb923c), pill: _c(0xc2410c)),
  'doraemon': SharePalette(bg: [_c(0x061c44), _c(0x0b4a9e), _c(0x1d7be0)], card: const Color(0x1A0F5BB5), edge: _c(0xfde047), text: const Color(0xFFFFFFFF), dim: _c(0xdbeafe), accent: _c(0xfde047), pill: _c(0xe11d48)),
  'valentine': SharePalette(bg: [_c(0x1f060d), _c(0x4a0f20), _c(0x7f1636)], card: const Color(0x1A5C1228), edge: _c(0xfda4af), text: _c(0xfff1f2), dim: _c(0xfecdd3), accent: _c(0xfda4af), pill: _c(0xe11d48)),
  'jujutsu': SharePalette(bg: [_c(0x04030a), _c(0x0f0b22), _c(0x241a52)], card: const Color(0x1A1A1436), edge: _c(0xa78bfa), text: _c(0xf5f3ff), dim: _c(0xddd6fe), accent: _c(0x38bdf8), pill: _c(0x6d28d9)),
};

const List<String> shareThemeIds = ['auto', 'default', 'halloween', 'cny', 'orbs', 'pirate', 'reaper', 'doraemon', 'valentine', 'jujutsu'];
const Map<String, String> _themeLabelKey = {
  'halloween': 'spHalloween', 'cny': 'spCny', 'orbs': 'spOrbs', 'pirate': 'spPirate', 'reaper': 'spReaper', 'doraemon': 'spDoraemon', 'valentine': 'spValentine', 'jujutsu': 'spJujutsu',
};

/// Everything the card shows (js shareTournamentNow): the record, the group name and the date text
class ShareTournamentData {
  const ShareTournamentData({required this.rec, required this.group, required this.date, required this.nameOf, this.avatars = const {}});
  final J rec;
  final String group;
  final String date;
  final String Function(String uid, String fallback) nameOf;
  final Map<String, ui.Image> avatars;
}

class TournamentCardPainter extends CustomPainter {
  TournamentCardPainter({required this.data, required this.paletteId, required this.square});
  final ShareTournamentData data;
  final String paletteId;
  final bool square;

  static const double w = 1080;
  double get h => square ? 1350 : 1920;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / w, size.height / h);
    _draw(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(TournamentCardPainter old) => old.data != data || old.paletteId != paletteId || old.square != square;

  // ---- helpers
  void _text(Canvas c, String s, double x, double y, double px, {FontWeight weight = FontWeight.w700, required Color color, TextAlign align = TextAlign.center, double? maxWidth, List<Shadow>? shadows}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(color: color, fontSize: px, fontWeight: weight, shadows: shadows, fontFamily: Gs.fontFamily, fontFamilyFallback: const [...Gs.fontFallback, 'Noto Sans'])),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth ?? double.infinity);
    final base = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final dx = align == TextAlign.center ? x - tp.width / 2 : (align == TextAlign.right ? x - tp.width : x);
    tp.paint(c, Offset(dx, y - base));
  }

  double _measure(String s, double px, FontWeight weight) {
    final tp = TextPainter(text: TextSpan(text: s, style: TextStyle(fontSize: px, fontWeight: weight, fontFamily: Gs.fontFamily, fontFamilyFallback: Gs.fontFallback)), textDirection: TextDirection.ltr)..layout();
    return tp.width;
  }

  String _fit(String s, double px, FontWeight wt, double max) {
    var t0 = s;
    while (_measure(t0, px, wt) > max && t0.length > 3) {
      t0 = t0.substring(0, t0.length - 2);
    }
    return t0;
  }

  RRect _rr(double x, double y, double ww, double hh, double r) => RRect.fromRectAndRadius(Rect.fromLTWH(x, y, ww, hh), Radius.circular(r));

  void _backdrop(Canvas c, SharePalette p) {
    paintShareScene(c, w, h, paletteId, p);
    // court seen from above (js _scCourt), faint
    final line = Paint()..color = const Color(0x1FFFFFFF)..style = PaintingStyle.stroke..strokeWidth = 7..strokeJoin = StrokeJoin.round;
    const x0 = 70.0, x1 = w - 70;
    const y0 = 250.0;
    final y1 = h - 130, ww = x1 - x0, hh = y1 - y0, mid = y0 + hh / 2;
    c.drawRect(Rect.fromLTRB(x0, y0, x1, y1), line);
    final side = ww * 0.075, sv = hh * 0.215, lg = hh * 0.058;
    c.drawLine(Offset(x0 + side, y0), Offset(x0 + side, y1), line);
    c.drawLine(Offset(x1 - side, y0), Offset(x1 - side, y1), line);
    for (final y in [mid - sv, mid + sv]) {
      c.drawLine(Offset(x0, y), Offset(x1, y), line);
    }
    for (final y in [y0 + lg, y1 - lg]) {
      c.drawLine(Offset(x0 + side, y), Offset(x1 - side, y), line);
    }
    c.drawLine(const Offset(w / 2, y0), Offset(w / 2, mid - sv), line);
    c.drawLine(Offset(w / 2, mid + sv), Offset(w / 2, y1), line);
    c.drawLine(Offset(x0 - 24, mid), Offset(x1 + 24, mid), line..strokeWidth = 3);
  }

  void _shuttle(Canvas c, double x, double y, double s, double rot, Color fill, double alpha) {
    c.save();
    c.translate(x, y);
    c.rotate(rot * math.pi / 180);
    final path = Path()
      ..moveTo(-s * .2, s * .12)
      ..lineTo(-s * .62, -s * .78)
      ..quadraticBezierTo(0, -s * 1.02, s * .62, -s * .78)
      ..lineTo(s * .2, s * .12)
      ..close();
    c.drawPath(path, Paint()..color = fill.withValues(alpha: alpha));
    c.drawPath(path, Paint()..color = const Color(0x47000000)..style = PaintingStyle.stroke..strokeWidth = math.max(2, s / 40));
    c.drawCircle(Offset(0, s * .24), s * .24, Paint()..color = const Color(0xFFF5DEB3));
    c.restore();
  }

  void _avatar(Canvas c, String uid, double x, double y, double r, Color ring, String nm) {
    c.drawCircle(Offset(x, y), r + math.max(5, r * .06), Paint()..color = ring..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
    c.drawCircle(Offset(x, y), r + math.max(5, r * .06), Paint()..color = ring);
    final im = data.avatars[uid];
    c.save();
    c.clipPath(Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r)));
    if (im != null) {
      final s = math.min(im.width, im.height).toDouble();
      c.drawImageRect(im, Rect.fromLTWH((im.width - s) / 2, (im.height - s) / 2, s, s), Rect.fromCircle(center: Offset(x, y), radius: r), Paint());
    } else {
      c.drawRect(Rect.fromCircle(center: Offset(x, y), radius: r), Paint()..color = hofColor(uid));
      _text(c, (nm.isEmpty ? '?' : nm.characters.first).toUpperCase(), x, y + r * .38, (r * 1.05).roundToDouble(), weight: FontWeight.w800, color: const Color(0xFFFFFFFF));
    }
    c.restore();
  }

  void _crown(Canvas c, double x, double y, double s) {
    c.save();
    c.translate(x, y);
    final body = Path()
      ..moveTo(-s / 2, 0)
      ..lineTo(-s / 2, -s * .56)
      ..lineTo(-s * .26, -s * .24)
      ..lineTo(0, -s * .74)
      ..lineTo(s * .26, -s * .24)
      ..lineTo(s / 2, -s * .56)
      ..lineTo(s / 2, 0)
      ..close();
    c.drawPath(body, Paint()..color = const Color(0x99FFC83C)..maskFilter = MaskFilter.blur(BlurStyle.normal, s * .15));
    c.drawPath(body, Paint()..shader = ui.Gradient.linear(Offset(0, -s * .78), Offset.zero, const [Color(0xFFFFF3B0), Color(0xFFF6C431), Color(0xFFB97A0B)], const [0, .45, 1]));
    c.drawPath(body, Paint()..color = const Color(0xFF8F5A05)..style = PaintingStyle.stroke..strokeWidth = math.max(2, s * .022)..strokeJoin = StrokeJoin.round);
    final band = _rr(-s / 2, -s * .18, s, s * .18, s * .04);
    c.drawRRect(band, Paint()..shader = ui.Gradient.linear(Offset(0, -s * .17), Offset.zero, const [Color(0xFFF0B323), Color(0xFFA56A06)]));
    c.drawRRect(band, Paint()..color = const Color(0xFF8F5A05)..style = PaintingStyle.stroke..strokeWidth = math.max(2, s * .022));
    for (final j in [(-s * .3, const Color(0xFFEF4444)), (0.0, const Color(0xFF38BDF8)), (s * .3, const Color(0xFF22C55E))]) {
      c.drawCircle(Offset(j.$1, -s * .09), s * .042, Paint()..color = j.$2);
    }
    for (final b in [(-s / 2, -s * .58), (0.0, -s * .77), (s / 2, -s * .58)]) {
      c.drawCircle(Offset(b.$1, b.$2), s * .055, Paint()..color = const Color(0xFFFFF3B0));
    }
    c.restore();
  }

  void _confetti(Canvas c, double y0, double y1, int n, List<Color> cols) {
    double rnd(int i) {
      final x = math.sin(i * 91.7 + 13.3) * 43758.5453;
      return x - x.floorToDouble();
    }

    for (var i = 0; i < n; i++) {
      final x = 30 + rnd(i) * (w - 60), y = y0 + rnd(i + 200) * (y1 - y0), r = rnd(i + 400) * 6.28;
      final p = Paint()..color = cols[i % cols.length].withValues(alpha: .35 + rnd(i + 600) * .4);
      if (i % 3 == 0) {
        c.drawCircle(Offset(x, y), 5 + rnd(i + 800) * 4, p);
      } else {
        c.save();
        c.translate(x, y);
        c.rotate(r);
        c.drawRect(const Rect.fromLTWH(-9, -4, 18, 8), p);
        c.restore();
      }
    }
  }

  void _step(Canvas c, SharePalette p, double x, double topY, double ww, double hh, int k, List<String> names, double sc) {
    final m = hofMetal[k];
    final r = _rr(x, topY, ww, hh, 18);
    c.drawRRect(r.shift(const Offset(0, 6)), Paint()..color = const Color(0x59000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
    c.drawRRect(r, Paint()..shader = ui.Gradient.linear(Offset(0, topY), Offset(0, topY + hh), [m[1], m[2]]));
    c.drawRRect(r, Paint()..shader = ui.Gradient.linear(Offset(x, 0), Offset(x + ww, 0), const [Color(0x47FFFFFF), Color(0x00FFFFFF), Color(0x29000000)], const [0, .5, 1]));
    c.drawRRect(_rr(x, topY, ww, 26 * sc, 14), Paint()..color = m[0]);
    c.drawRRect(r, Paint()..color = const Color(0x8CFFFFFF)..style = PaintingStyle.stroke..strokeWidth = 3);
    final cx = x + ww / 2, ns = math.min(ww * .4, hh * .36).roundToDouble(), ny = topY + 26 * sc + ns * .95;
    _text(c, '${k + 1}', cx, ny + 3, ns, weight: FontWeight.w800, color: const Color(0x99FFFFFF));
    _text(c, '${k + 1}', cx, ny, ns, weight: FontWeight.w800, color: const Color(0x8C502800));
    final fs = ((k == 0 ? 40 : 31) * sc).roundToDouble(), lh = (fs * 1.5).roundToDouble();
    final py = ny + 22 * sc;
    for (var i = 0; i < names.length; i++) {
      final tx = _fit(names[i], fs, FontWeight.w800, ww - 56), tw = math.min(ww - 24, _measure(tx, fs, FontWeight.w800) + 36), yy = py + i * (lh + 8);
      c.drawRRect(_rr(cx - tw / 2, yy, tw, lh, lh / 2), Paint()..color = const Color(0x57000000));
      _text(c, tx, cx, yy + lh * .72, fs, weight: FontWeight.w800, color: const Color(0xFFFFFFFF));
    }
  }

  void _draw(Canvas c) {
    final r = data.rec, p = sharePalettes[paletteId] ?? sharePalettes['default']!;
    _backdrop(c, p);
    final sq = square, sc = sq ? .8 : 1.0, top = sq ? 70.0 : 150.0, ay = sq ? 470.0 : 760.0, r1 = sq ? 80.0 : 100.0, h1 = sq ? 330.0 : 470.0, r2 = (r1 * .64).roundToDouble();
    // spotlight, rays, confetti
    c.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..shader = ui.Gradient.radial(Offset(w / 2, ay - 40), sq ? 620 : 760, const [Color(0x80FFECA0), Color(0x29FFDC78), Color(0x00FFDC78)], const [0, .45, 1]));
    for (var ri = -4; ri <= 4; ri++) {
      c.drawPath(Path()..moveTo(w / 2, ay - 120)..lineTo(w / 2 + ri * 260 - 70, ay + 900)..lineTo(w / 2 + ri * 260 + 70, ay + 900)..close(), Paint()..color = const Color(0x12FFF0BE));
    }
    _confetti(c, top + 80, ay + r1 + 260, sq ? 44 : 64, [_c(0xfde047), const Color(0xFFFFFFFF), p.accent, _c(0xf87171), _c(0x60a5fa), _c(0x34d399)]);
    // brand, tournament, date, group
    _text(c, 'GODSMASH  BADMINTON', w / 2, top, 36, weight: FontWeight.w800, color: p.accent);
    _shuttle(c, 150, top - 12, 46, -35, p.text, .95);
    _shuttle(c, w - 150, top - 12, 46, 35, p.text, .95);
    _text(c, '${t('tourTitle')}  ·  ${data.date}', w / 2, top + 46, 28, weight: FontWeight.w600, color: p.dim);
    if (data.group.isNotEmpty) {
      final px = sq ? 28.0 : 32.0, gt = _fit(data.group, px, FontWeight.w800, 640), gw = _measure(gt, px, FontWeight.w800) + 64, gy = top + (sq ? 70 : 100), gh = sq ? 48.0 : 56.0;
      c.drawRRect(_rr(w / 2 - gw / 2, gy, gw, gh, gh / 2), Paint()..color = p.card);
      c.drawRRect(_rr(w / 2 - gw / 2, gy, gw, gh, gh / 2), Paint()..color = p.edge..style = PaintingStyle.stroke..strokeWidth = 3);
      _text(c, gt, w / 2, gy + gh * .68, px, weight: FontWeight.w800, color: p.text);
    }
    _text(c, t('hofChampions').toUpperCase(), w / 2, sq ? 262 : 440, (60 * sc).roundToDouble(), weight: FontWeight.w800, color: p.text, shadows: const [Shadow(color: Color(0x99FFC83C), blurRadius: 24)]);
    _crown(c, w / 2, ay - r1 - 14, sq ? 140 : 190);
    // podium: steps abut, 2nd left, 1st middle, 3rd right
    final base = ay + r1 + 14 + h1;
    const w1 = 400.0, w2 = 300.0;
    final runner = r['runnerUp'] as Map?, third = r['third'] as Map?, has3 = third != null && runner != null;
    final slots = <({int k, Map tm, double w, double h, double r})>[
      if (runner != null) (k: 1, tm: runner, w: w2, h: (h1 * .72).roundToDouble(), r: r2),
      (k: 0, tm: r['champion'] as Map, w: w1, h: h1, r: r1),
      if (has3) (k: 2, tm: third, w: w2, h: (h1 * .57).roundToDouble(), r: r2),
    ];
    final tot = slots.fold<double>(0, (a, s) => a + s.w);
    var sx = (w - tot) / 2;
    for (final sl in slots) {
      final topY = base - sl.h, cx = sx + sl.w / 2;
      final uids = (sl.tm['uids'] as List).cast<String>(), fall = (sl.tm['names'] as List).cast<String>();
      final nms = [for (var i = 0; i < uids.length; i++) data.nameOf(uids[i], i < fall.length ? fall[i] : '')];
      final off = sl.r + (sl.k == 0 ? 8 : 6);
      _step(c, p, sx, topY, sl.w, sl.h, sl.k, nms, sc);
      for (var i = 0; i < uids.length; i++) {
        if (uids[i].isNotEmpty) _avatar(c, uids[i], cx + (i > 0 ? 1 : -1) * off, topY - 14 - sl.r, sl.r, hofMetal[sl.k][1], nms[i]);
      }
      sx += sl.w;
    }
    c.drawRRect(_rr((w - tot) / 2 - 20, base + 6, tot + 40, 8, 4), Paint()..color = const Color(0x38FFFFFF));
    // final score, one pill per game
    var y = base + (sq ? 44 : 56);
    final games = (r['finalGames'] as List).cast<String>();
    if ((r['finalScore'] as String).isNotEmpty) {
      final ph = sq ? 215.0 : 285.0, pw = w - 180;
      c.drawRRect(_rr(90, y, pw, ph, 36), Paint()..color = p.card);
      c.drawRRect(_rr(90, y, pw, ph, 36), Paint()..color = p.edge..style = PaintingStyle.stroke..strokeWidth = 3);
      _text(c, t(hofHasFinal(r['n'] as int) ? 'hofFinalLine' : 'hofRoundRobin').toUpperCase(), w / 2, y + 44, 26, color: p.dim);
      _text(c, r['finalScore'] as String, w / 2, y + (sq ? 124 : 158), sq ? 96 : 130, weight: FontWeight.w800, color: p.text, shadows: [Shadow(color: p.accent, blurRadius: 26)]);
      if (games.isNotEmpty) {
        final gw2 = sq ? 170.0 : 200.0, gh2 = sq ? 46.0 : 56.0, gap = 18.0, gx = w / 2 - (games.length * gw2 + (games.length - 1) * gap) / 2, pillY = y + ph - gh2 - (sq ? 14 : 20);
        for (var i = 0; i < games.length; i++) {
          final bx = gx + i * (gw2 + gap);
          c.drawRRect(_rr(bx, pillY, gw2, gh2, gh2 / 2), Paint()..color = p.pill);
          c.drawRRect(_rr(bx, pillY, gw2, gh2, gh2 / 2), Paint()..color = p.accent..style = PaintingStyle.stroke..strokeWidth = 3);
          _text(c, games[i], bx + gw2 / 2, pillY + gh2 * .7, sq ? 28 : 34, weight: FontWeight.w800, color: const Color(0xFFFFFFFF));
        }
      }
      y += ph + 34;
    }
    final outs = (r['outs'] as List).cast<Map>();
    if (outs.isNotEmpty) {
      final line = outs.map((o) => '${(o['uids'] as List).map((u) => data.nameOf('$u', '')).join(' + ')} · ${t('tourOutTag', {'why': t(hofOutWhyKey('${o['why']}'))})}').join('   ');
      _text(c, line, w / 2, y + 10, 24, weight: FontWeight.w600, color: p.dim, maxWidth: w - 160);
    }
    _text(c, 'phounsiris-sketch.github.io/bughunters', w / 2, h - (sq ? 40 : 70), 26, weight: FontWeight.w600, color: p.dim);
  }
}

/// The card as PNG bytes
Future<Uint8List> renderTournamentCard(TournamentCardPainter p) async {
  final rec = ui.PictureRecorder();
  final size = Size(TournamentCardPainter.w, p.h);
  p.paint(Canvas(rec), size);
  final img = await rec.endRecording().toImage(size.width.toInt(), size.height.toInt());
  final bd = await img.toByteData(format: ui.ImageByteFormat.png);
  return bd!.buffer.asUint8List();
}

Future<ui.Image?> _resolve(ImageProvider p) {
  final done = Completer<ui.Image?>();
  final stream = p.resolve(ImageConfiguration.empty);
  late ImageStreamListener l;
  l = ImageStreamListener((info, _) {
    if (!done.isCompleted) done.complete(info.image.clone());
    stream.removeListener(l);
  }, onError: (_, _) {
    if (!done.isCompleted) done.complete(null);
    stream.removeListener(l);
  });
  stream.addListener(l);
  return done.future.timeout(const Duration(seconds: 6), onTimeout: () => null);
}

/// The share sheet of the winner card of a running session (js openShareCard mode "tournament")
Future<void> showTournamentShare(BuildContext context, WidgetRef ref, TnController c, {J? record}) {
  final rec = record ?? c.winnerRecord();
  if (rec == null) return Future.value();
  return showRecordShare(context, ref, rec: rec, users: c.users, groupName: c.groupName, nameOf: c.nameOf);
}

/// Loads the photos of the champions, then opens the share sheet for any Hall of Fame record
Future<void> showRecordShare(BuildContext context, WidgetRef ref, {required J rec, required Map<String, UserDoc> users, required String groupName, required String Function(String uid) nameOf}) async {
  final special = ref.read(themeChoiceProvider).special;
  final avatars = <String, ui.Image>{};
  final uids = <String>{for (final k in ['champion', 'runnerUp', 'third']) if (rec[k] is Map) ...(rec[k]['uids'] as List).cast<String>()};
  for (final u in uids) {
    final url = users[u]?.avatarUrl;
    if (url == null) continue;
    final prov = await ref.read(tnImageProvider(url).future);
    if (prov == null) continue;
    final im = await _resolve(prov);
    if (im != null) avatars[u] = im;
  }
  if (!context.mounted) return;
  final data = ShareTournamentData(
    rec: rec,
    group: groupName,
    date: '${rec['date']}',
    nameOf: (u, fb) => users.containsKey(u) ? nameOf(u) : (fb.isEmpty ? '?' : fb),
    avatars: avatars,
  );
  await showShareCardSheet(context, data: data, autoTheme: special.isEmpty || !sharePalettes.containsKey(special) ? 'default' : special);
}

Future<void> showShareCardSheet(BuildContext context, {required ShareTournamentData data, String autoTheme = 'default'}) {
  return showGsSheet<void>(context, builder: (ctx) => _ShareSheet(data: data, autoTheme: autoTheme));
}

class _ShareSheet extends StatefulWidget {
  const _ShareSheet({required this.data, required this.autoTheme});
  final ShareTournamentData data;
  final String autoTheme;
  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  String theme = 'auto';
  bool square = false;
  bool busy = false;

  String get _id => theme == 'auto' ? widget.autoTheme : theme;

  Future<void> _out() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final bytes = await renderTournamentCard(TournamentCardPainter(data: widget.data, paletteId: _id, square: square));
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, mimeType: 'image/png', name: 'godsmash-card.png')], fileNameOverrides: const ['godsmash-card.png'], title: 'Godsmash'));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('errGeneric'))));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _save() async {
    if (busy) return;
    setState(() => busy = true);
    final ok = await saveCardPng(await renderTournamentCard(TournamentCardPainter(data: widget.data, paletteId: _id, square: square)));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? t('savedImage') : t('errGeneric'))));
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final painter = TournamentCardPainter(data: widget.data, paletteId: _id, square: square);
    return GsSheet(
      title: t('hofShareTitle'),
      child: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .45),
              child: AspectRatio(
                aspectRatio: TournamentCardPainter.w / painter.h,
                child: ClipRRect(borderRadius: BorderRadius.circular(Gs.rMd), child: CustomPaint(painter: painter)),
              ),
            ),
          ),
          const SizedBox(height: Gs.s3),
          GsChips(margin: const EdgeInsets.only(bottom: Gs.s2), children: [
            for (final id in shareThemeIds) GsChip(id == 'auto' ? t('scAuto') : (id == 'default' ? t('scDefault') : t(_themeLabelKey[id]!)), selected: theme == id, onTap: () => setState(() => theme = id)),
          ]),
          GsChips(margin: const EdgeInsets.only(bottom: Gs.s3), children: [
            GsChip(t('scStory'), selected: !square, onTap: () => setState(() => square = false)),
            GsChip(t('scSquare'), selected: square, onTap: () => setState(() => square = true)),
          ]),
          GsButton(label: t('shareWord'), kind: GsButtonKind.share, icon: 'shareOut', onPressed: busy ? null : _out),
          const SizedBox(height: Gs.s2),
          GsButton(label: t('saveImage'), kind: GsButtonKind.secondary, key: const ValueKey('cardSave'), onPressed: busy ? null : _save),
          const SizedBox(height: Gs.s2),
          GsButton(label: t('close'), kind: GsButtonKind.ghost, onPressed: () => Navigator.pop(context)),
        ]),
      ),
    );
  }
}
