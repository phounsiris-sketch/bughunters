/// Share "my card" base (js sharecard.js drawShareCard frame): backdrop, court, header, panels, text helpers, PNG render
/// and the share sheet. The player, workout and health overview cards draw on [MyCard]. Reuses the palettes and the
/// share mechanism of the tournament winner card (share_card.dart).
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'card_save.dart';
import 'share_card.dart' show SharePalette, sharePalettes, shareThemeIds;
import 'share_scene.dart';

const double cardW = 1080;

const Map<String, String> _themeKey = {
  'halloween': 'spHalloween', 'cny': 'spCny', 'orbs': 'spOrbs', 'pirate': 'spPirate', 'reaper': 'spReaper', 'doraemon': 'spDoraemon', 'valentine': 'spValentine', 'jujutsu': 'spJujutsu',
};

/// One card: knows its sheet title and how to draw itself on a 1080 x (1350 | 1920) canvas
abstract class MyCard {
  const MyCard();
  String get titleKey;
  void draw(Canvas c, CardKit k);
}

/// Drawing helpers shared by all cards (palette p, format square)
class CardKit {
  CardKit(this.p, this.square, [this.id = 'default']);
  final SharePalette p;
  final String id;
  final bool square;
  double get h => square ? 1350 : 1920;
  double get top => square ? 66 : 140;

  void text(Canvas c, String s, double x, double y, double px, {FontWeight w = FontWeight.w700, Color? color, TextAlign align = TextAlign.center, double? maxWidth, List<Shadow>? shadows}) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(color: color ?? p.text, fontSize: px, fontWeight: w, shadows: shadows, fontFamily: Gs.fontFamily, fontFamilyFallback: const [...Gs.fontFallback, 'Noto Sans'])),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth ?? double.infinity);
    final base = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final dx = align == TextAlign.center ? x - tp.width / 2 : (align == TextAlign.right ? x - tp.width : x);
    tp.paint(c, Offset(dx, y - base));
  }

  /// Big number with the accent glow of the web card
  void glowText(Canvas c, String s, double x, double y, double px) =>
      text(c, s, x, y, px, w: FontWeight.w800, shadows: [Shadow(color: p.accent, blurRadius: 36)]);

  RRect rr(double x, double y, double w, double hh, double r) => RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, hh), Radius.circular(r));

  /// Rounded panel: card colour with the theme edge (js _schPanel)
  void panel(Canvas c, double x, double y, double w, double hh, {double r = 36}) {
    c.drawRRect(rr(x, y, w, hh, r), Paint()..color = p.card);
    c.drawRRect(rr(x, y, w, hh, r), Paint()..color = p.edge..style = PaintingStyle.stroke..strokeWidth = 3);
  }

  void pill(Canvas c, double x, double y, double w, double hh, String s, {double px = 30}) {
    c.drawRRect(rr(x, y, w, hh, hh / 2), Paint()..color = p.pill);
    text(c, s, x + w / 2, y + hh * .7, px, w: FontWeight.w800, color: const Color(0xFFFFFFFF), maxWidth: w - 12);
  }

  void backdrop(Canvas c) {
    paintShareScene(c, cardW, h, id, p);
    final line = Paint()..color = const Color(0x1FFFFFFF)..style = PaintingStyle.stroke..strokeWidth = 7..strokeJoin = StrokeJoin.round;
    const x0 = 70.0, x1 = cardW - 70, y0 = 250.0;
    final y1 = h - 130, ww = x1 - x0, hh = y1 - y0, mid = y0 + hh / 2, side = ww * .075, sv = hh * .215, lg = hh * .058;
    c.drawRect(Rect.fromLTRB(x0, y0, x1, y1), line);
    c.drawLine(Offset(x0 + side, y0), Offset(x0 + side, y1), line);
    c.drawLine(Offset(x1 - side, y0), Offset(x1 - side, y1), line);
    for (final y in [mid - sv, mid + sv]) {
      c.drawLine(Offset(x0, y), Offset(x1, y), line);
    }
    for (final y in [y0 + lg, y1 - lg]) {
      c.drawLine(Offset(x0 + side, y), Offset(x1 - side, y), line);
    }
    c.drawLine(const Offset(cardW / 2, y0), Offset(cardW / 2, mid - sv), line);
    c.drawLine(Offset(cardW / 2, mid + sv), Offset(cardW / 2, y1), line);
    c.drawLine(Offset(x0 - 24, mid), Offset(x1 + 24, mid), line..strokeWidth = 3);
  }

  void shuttle(Canvas c, double x, double y, double s, double rot, Color fill, [double alpha = .95]) {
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

  /// Brand line + shuttles + title + sub line (js _schHead); [title] empty = brand only
  void head(Canvas c, String title, String sub) {
    text(c, 'GODSMASH  BADMINTON', cardW / 2, top, 36, w: FontWeight.w800, color: p.accent);
    shuttle(c, 150, top - 12, 46, -35, p.text);
    shuttle(c, cardW - 150, top - 12, 46, 35, p.text);
    if (title.isNotEmpty) text(c, title, cardW / 2, top + 62, 40, w: FontWeight.w800);
    text(c, sub, cardW / 2, top + (title.isEmpty ? 46 : 106), 28, w: FontWeight.w600, color: p.dim, maxWidth: cardW - 160);
  }

  void foot(Canvas c) => text(c, 'phounsiris-sketch.github.io/bughunters', cardW / 2, h - (square ? 36 : 64), 26, w: FontWeight.w600, color: p.dim);

  /// Three (or more) stat tiles in a row: value over label
  void tiles(Canvas c, double y, double th, List<(String, String)> items, {double gap = 24}) {
    final bw = (cardW - 140 - gap * (items.length - 1)) / items.length;
    for (var i = 0; i < items.length; i++) {
      final x = 70 + i * (bw + gap);
      panel(c, x, y, bw, th);
      text(c, items[i].$1, x + bw / 2, y + th * .6, square ? 56 : 66, w: FontWeight.w800, maxWidth: bw - 20);
      text(c, items[i].$2, x + bw / 2, y + th * .6 + 42, 24, w: FontWeight.w600, color: p.dim, maxWidth: bw - 20);
    }
  }
}

/// The card as PNG bytes
Future<Uint8List> renderMyCard(MyCard card, String paletteId, bool square) async {
  final k = CardKit(sharePalettes[paletteId] ?? sharePalettes['default']!, square, paletteId);
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  card.draw(c, k);
  final img = await rec.endRecording().toImage(cardW.toInt(), k.h.toInt());
  final bd = await img.toByteData(format: ui.ImageByteFormat.png);
  return bd!.buffer.asUint8List();
}

class _CardPainter extends CustomPainter {
  _CardPainter(this.card, this.id, this.square);
  final MyCard card;
  final String id;
  final bool square;
  @override
  void paint(Canvas canvas, Size size) {
    final k = CardKit(sharePalettes[id] ?? sharePalettes['default']!, square, id);
    canvas.save();
    canvas.scale(size.width / cardW, size.height / k.h);
    card.draw(canvas, k);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CardPainter o) => o.card != card || o.id != id || o.square != square;
}

/// js openShareCard: preview, theme chips, story / square, Share
/// [picks] = extra cards the sheet can switch to (label, card), e.g. one game day of the week; [card] is the "whole range" one
Future<void> showMyCardSheet(BuildContext context, WidgetRef ref, MyCard card, {List<(String, MyCard)> picks = const []}) {
  final special = ref.read(themeChoiceProvider).special;
  final auto = sharePalettes.containsKey(special) ? special : 'default';
  return showGsSheet<void>(context, builder: (ctx) => _MyCardSheet(card: card, autoTheme: auto, picks: picks));
}

class _MyCardSheet extends StatefulWidget {
  const _MyCardSheet({required this.card, required this.autoTheme, this.picks = const []});
  final MyCard card;
  final List<(String, MyCard)> picks;
  final String autoTheme;
  @override
  State<_MyCardSheet> createState() => _MyCardSheetState();
}

class _MyCardSheetState extends State<_MyCardSheet> {
  String theme = 'auto';
  bool square = false;
  bool busy = false;
  int pick = -1;
  MyCard get _card => pick < 0 ? widget.card : widget.picks[pick].$2;
  String get _id => theme == 'auto' ? widget.autoTheme : theme;

  Future<void> _out() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final bytes = await renderMyCard(_card, _id, square);
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, mimeType: 'image/png', name: 'godsmash-card.png')], fileNameOverrides: const ['godsmash-card.png'], title: 'Godsmash'));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('errGeneric'))));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _save() async {
    if (busy) return;
    setState(() => busy = true);
    final ok = await saveCardPng(await renderMyCard(_card, _id, square));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? t('savedImage') : t('errGeneric'))));
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hh = square ? 1350.0 : 1920.0;
    return GsSheet(
      title: t(widget.card.titleKey),
      child: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .45),
              child: AspectRatio(
                aspectRatio: cardW / hh,
                child: ClipRRect(borderRadius: BorderRadius.circular(Gs.rMd), child: CustomPaint(key: const ValueKey('myCardPreview'), painter: _CardPainter(_card, _id, square))),
              ),
            ),
          ),
          const SizedBox(height: Gs.s3),
          if (widget.picks.isNotEmpty)
            GsChips(margin: const EdgeInsets.only(bottom: Gs.s2), children: [
              GsChip(t('scPickAll'), selected: pick < 0, onTap: () => setState(() => pick = -1)),
              for (var i = 0; i < widget.picks.length; i++) GsChip(widget.picks[i].$1, selected: pick == i, onTap: () => setState(() => pick = i)),
            ]),
          GsChips(margin: const EdgeInsets.only(bottom: Gs.s2), children: [
            for (final id in shareThemeIds) GsChip(id == 'auto' ? t('scAuto') : (id == 'default' ? t('scDefault') : t(_themeKey[id]!)), selected: theme == id, onTap: () => setState(() => theme = id)),
          ]),
          GsChips(margin: const EdgeInsets.only(bottom: Gs.s3), children: [
            GsChip(t('scStory'), selected: !square, onTap: () => setState(() => square = false)),
            GsChip(t('scSquare'), selected: square, onTap: () => setState(() => square = true)),
          ]),
          GsButton(label: t('shareWord'), kind: GsButtonKind.share, icon: 'shareOut', onPressed: busy ? null : _out),
          const SizedBox(height: Gs.s2),
          GsButton(label: t('saveImage'), kind: GsButtonKind.secondary, key: const ValueKey('myCardSave'), onPressed: busy ? null : _save),
          const SizedBox(height: Gs.s2),
          GsButton(label: t('close'), kind: GsButtonKind.ghost, onPressed: () => Navigator.pop(context)),
        ]),
      ),
    );
  }
}
