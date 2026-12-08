// Icon packs of js/icons.js drawn with flutter_svg: 3D objects, clay, sticker, plates (box / neu / glass / tiles) and the
// "follow Settings > Icon style" widgets. Data is generated (gs_icon_packs.dart, tool/gen_icon_packs.py).
// Web mapping (ICON_LOOKS): classic = classic/classic, 3d = box plate + 3D pack (real), clay = neu plate + clay pack,
// sticker = tiles + sticker pack, glass = glass plate + 3D pack (glossy). System icons (GsIcon.auto) follow the plate
// style; Menu icons (GsMenuIcon: bottom bar, page titles, Home tiles) follow the pack.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/theme_choice.dart';
import 'gs_icon.dart';
import 'gs_icon_data.dart';
import 'gs_icon_packs.dart';

/// The five looks of Settings > Icon style (js ICON_LOOKS ids).
const List<String> kGsIconLooks = ['classic', '3d', 'clay', 'sticker', 'glass'];

/// Normalised look id of a saved `iconStyle` value. The web default is "3d"; unknown / unset values (the old 'solar' default)
/// give "3d" too.
String gsIconLook(String? saved) => kGsIconLooks.contains(saved) ? saved! : '3d';

/// The user's icon look, read from the account package's `themeChoiceProvider.iconStyle` (pref key 'iconStyle').
final iconStyleProvider = Provider<String>((ref) {
  try {
    return gsIconLook(ref.watch(themeChoiceProvider.select((c) => c.iconStyle)));
  } on UnimplementedError {
    // a ProviderScope without the prefs override (widget tests): the web default look
    return gsIconLook(null);
  } catch (_) {
    return gsIconLook(null);
  }
});

enum GsIcon3DVariant { real, clay, glossy }

enum GsPlateStyle { box, neu, glass, tiles }

/// Plate style of a look (js ICON_LOOKS iconTheme); null = classic (no plate).
GsPlateStyle? gsPlateOfLook(String look) => switch (look) {
      '3d' => GsPlateStyle.box,
      'clay' => GsPlateStyle.neu,
      'sticker' => GsPlateStyle.tiles,
      'glass' => GsPlateStyle.glass,
      _ => null,
    };

// ---- svg assembly ---------------------------------------------------------------------------------------------------------
final RegExp _refRe = RegExp(r'(?:url\(#|href="#)([\w-]+)');
final Map<String, String> _svgCache = {};

/// Wraps an inner body into a self-contained svg: adds only the gradient defs the body references (transitively).
String gsComposeSvg(String body, {double vb = 24, String? cg, String? sg}) {
  final b = body.replaceAll('__CG__', cg ?? 'clayG0').replaceAll('__SG__', sg ?? 'stkG0');
  return _svgCache.putIfAbsent('$vb|$b', () {
    final need = <String>{};
    void scan(String s) {
      for (final m in _refRe.allMatches(s)) {
        final id = m.group(1)!;
        if (need.add(id) && kGsSvgDefs[id] != null) scan(kGsSvgDefs[id]!);
      }
    }

    scan(b);
    final defs = need.map((i) => kGsSvgDefs[i]).whereType<String>().join();
    return '<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 $vb $vb">${defs.isEmpty ? '' : '<defs>$defs</defs>'}$b</svg>';
  });
}

String _hex(Color c) {
  String h(double v) => (v * 255).round().toRadixString(16).padLeft(2, '0');
  return '#${h(c.r)}${h(c.g)}${h(c.b)}';
}

/// js _iconHash
int gsIconHash(String name) {
  var h = 0;
  for (final u in name.codeUnits) {
    h = (h * 31 + u) & 0xFFFFFFFF;
  }
  return h % 8;
}

int gsIconTone(String name) => kGsIconBox[name] ?? gsIconHash(name);

Widget _svg(String svg, double size) => SvgPicture.string(svg, width: size, height: size);

/// A glyph of a 24 viewBox (Solar) or 256 viewBox (Phosphor) in one colour.
Widget _glyph(String inner, Color c, double size, {double vb = 24}) {
  final svg = vb == 24
      ? '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">${inner.replaceAll('currentColor', _hex(c))}</svg>'
      : '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $vb $vb" fill="${_hex(c)}">$inner</svg>';
  final w = SvgPicture.string(svg, width: size, height: size);
  return c.a < 1 ? Opacity(opacity: c.a, child: w) : w;
}

/// The Solar glyph a plate draws (js: PLATE_GLYPH, else Solar Bold unless ICON_FIXED, else the classic glyph).
String? _plateInner(String name) {
  final pg = kGsPlateGlyph[name];
  if (pg != null) return kGsIcons[pg];
  if (!kGsIconFixed.contains(name) && kGsSolarBold[name] != null) return kGsSolarBold[name];
  return kGsIcons[name];
}

// ---- 3D objects -----------------------------------------------------------------------------------------------------------
/// One 3D object (`_svg3d`): the 64 x 64 original drawings with their g3d gradients. [name] is a drawing key (court, friends,
/// market, poll, game, score, live, stats, calendar, clock, training, trophy, health, share, wallet) or any icon name
/// (js ICON_3D_MAP). [size] is the final pixel size (the web draws size x 1.35 for System icons). Friends and Live come in
/// [GsIcon3DVariant] real (default), clay, glossy. Names without a drawing draw nothing (use [GsMenuIcon] for the fallback).
class GsIcon3D extends StatelessWidget {
  const GsIcon3D(this.name, {super.key, this.size = 32, this.variant = GsIcon3DVariant.real});

  final String name;
  final double size;
  final GsIcon3DVariant variant;

  static String? keyOf(String name) {
    if (kGs3dBodies.containsKey(name) || kGs3dBodies.containsKey('$name:real')) return name;
    return kGsIcon3dMap[name];
  }

  static bool has(String name) => keyOf(name) != null;

  @override
  Widget build(BuildContext context) {
    final k = keyOf(name);
    final body = k == null ? null : (kGs3dBodies['$k:${variant.name}'] ?? kGs3dBodies[k]);
    if (body == null) return SizedBox(width: size, height: size);
    return _svg(gsComposeSvg(body, vb: 64), size);
  }
}

// ---- clay and sticker -----------------------------------------------------------------------------------------------------
/// js `_claySvg`: Solar Bold glyph with a light-to-dark gradient per colour and a puffy light. The web light is an SVG filter
/// that flutter_svg lacks: highlight / shade overlay paths are drawn instead, the drop shadow is a Flutter blur.
class GsClayIcon extends StatelessWidget {
  const GsClayIcon(this.name, {super.key, this.size = 20, this.tone});

  final String name;
  final double size;
  final int? tone;

  @override
  Widget build(BuildContext context) {
    final body = kGsClayBodies[name];
    if (body == null) return SizedBox(width: size, height: size);
    final px = (size * 1.35).roundToDouble();
    final art = _svg(gsComposeSvg(body, cg: 'clayG${tone ?? gsIconTone(name)}'), px);
    final s = px / 24;
    return SizedBox(width: px, height: px, child: Stack(clipBehavior: Clip.none, children: [
      Transform.translate(
        offset: Offset(0, 1.1 * s),
        child: ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: .8 * s, sigmaY: .8 * s),
          child: ColorFiltered(colorFilter: const ColorFilter.mode(Color(0x61000000), BlendMode.srcIn), child: art),
        ),
      ),
      art,
    ]));
  }
}

/// js `_stickerSvg`: little illustration with gradients, a white die-cut outline and a soft shadow (SVG filter on the web,
/// here the outline is 8 white copies at .85 / 24 of the size and the shadow a blurred black copy).
class GsStickerIcon extends StatelessWidget {
  const GsStickerIcon(this.name, {super.key, this.size = 20, this.tone});

  final String name;
  final double size;
  final int? tone;

  @override
  Widget build(BuildContext context) {
    final body = kGsStickerBodies[name];
    if (body == null) return SizedBox(width: size, height: size);
    final px = (size * 1.4).roundToDouble();
    final art = _svg(gsComposeSvg(body, sg: 'stkG${tone ?? gsIconTone(name)}'), px);
    final s = px / 24, r = .85 * s;
    Widget tint(Color c, Widget w) => ColorFiltered(colorFilter: ColorFilter.mode(c, BlendMode.srcIn), child: w);
    return SizedBox(width: px, height: px, child: Stack(clipBehavior: Clip.none, children: [
      Transform.translate(
        offset: Offset(0, 1 * s),
        child: ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: .7 * s, sigmaY: .7 * s),
          child: tint(const Color(0x66000000), Stack(clipBehavior: Clip.none, children: [for (final a in _ring) Transform.translate(offset: Offset(r * a.dx, r * a.dy), child: art)])),
        ),
      ),
      for (final a in _ring) Transform.translate(offset: Offset(r * a.dx, r * a.dy), child: tint(const Color(0xFFFFFFFF), art)),
      art,
    ]));
  }

  static final List<Offset> _ring = [for (var i = 0; i < 8; i++) Offset(math.cos(i * math.pi / 4), math.sin(i * math.pi / 4))];
}

// ---- plates ---------------------------------------------------------------------------------------------------------------
class _BoxC {
  const _BoxC(this.top, this.bottom, this.edge);
  final Color top, bottom, edge;
}

const List<_BoxC> _box = [
  _BoxC(Color(0xFF6FCF6F), Color(0xFF58B258), Color(0xFF3D8A3D)),
  _BoxC(Color(0xFFE56A62), Color(0xFFD24F48), Color(0xFFA23A35)),
  _BoxC(Color(0xFF52B4A4), Color(0xFF3F9D8E), Color(0xFF2B786C)),
  _BoxC(Color(0xFF5B8DEF), Color(0xFF3F74DC), Color(0xFF2C55A8)),
  _BoxC(Color(0xFFF59A4A), Color(0xFFE8832D), Color(0xFFB85F1A)),
  _BoxC(Color(0xFFA78BFA), Color(0xFF8B6CF0), Color(0xFF6247B8)),
  _BoxC(Color(0xFFFCD34D), Color(0xFFF2B81F), Color(0xFFB8860B)),
  _BoxC(Color(0xFFF27CB4), Color(0xFFE45A9C), Color(0xFFAE3E76)),
];
const List<Color> _neu = [Color(0xFF6FCF6F), Color(0xFFF27A72), Color(0xFF52C4B2), Color(0xFF6B9BF5), Color(0xFFF7A458), Color(0xFFB49CFB), Color(0xFFFCD34D), Color(0xFFF58CC0)];
// glass: rgb, light glyph (dark mode), dark glyph (light mode)
const List<List<Color>> _glass = [
  [Color(0xFF4ADE80), Color(0xFFBBF7D0), Color(0xFF15803D)],
  [Color(0xFFF87171), Color(0xFFFECACA), Color(0xFFB91C1C)],
  [Color(0xFF2DD4BF), Color(0xFF99F6E4), Color(0xFF0F766E)],
  [Color(0xFF60A5FA), Color(0xFFBFDBFE), Color(0xFF1D4ED8)],
  [Color(0xFFFB923C), Color(0xFFFED7AA), Color(0xFFC2410C)],
  [Color(0xFFA78BFA), Color(0xFFDDD6FE), Color(0xFF6D28D9)],
  [Color(0xFFFACC15), Color(0xFFFEF08A), Color(0xFFA16207)],
  [Color(0xFFF472B6), Color(0xFFFBCFE8), Color(0xFFBE185D)],
];
const List<List<Color>> _tile = [
  [Color(0xFF0D9488), Color(0xFF14B8A6)],
  [Color(0xFF2563EB), Color(0xFF60A5FA)],
  [Color(0xFF7C3AED), Color(0xFFA78BFA)],
  [Color(0xFFDB2777), Color(0xFFF472B6)],
  [Color(0xFFEA580C), Color(0xFFFB923C)],
  [Color(0xFF16A34A), Color(0xFF4ADE80)],
  [Color(0xFFDC2626), Color(0xFFF87171)],
  [Color(0xFFB45309), Color(0xFFFBBF24)],
];

/// The small tinted plate behind a row / chip icon (css .ico-bx, .ico-neu, .ico-gl, .ico-tile). [size] is the glyph size, the
/// plate is 1.7 x (tiles 1.65 x) bigger. [tone] 0..7 overrides the colour (web class bx0..bx7); default = colour by meaning.
/// Controls (ICON_PLAIN names) and glyphs under 14 px stay plain, like the web.
class GsPlateIcon extends StatelessWidget {
  const GsPlateIcon(this.name, {super.key, this.size = 20, this.tone, this.style = GsPlateStyle.box, this.color});

  final String name;
  final double size;
  final int? tone;
  final GsPlateStyle style;

  /// Plain-glyph colour only (controls / tiny sizes).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (!GsIcon.has(name)) return SizedBox(width: size, height: size);
    if (kGsIconPlain.contains(name) || size < 14) return GsIcon(name, size: size, color: color);
    final ci = tone ?? gsIconTone(name);
    final dark = Theme.of(context).brightness == Brightness.dark;
    switch (style) {
      case GsPlateStyle.box:
        final inner = _plateInner(name)!;
        final p = (size * 1.7).roundToDouble(), c = _box[ci];
        return _plate(p, BoxDecoration(
          borderRadius: BorderRadius.circular(p * .3),
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.top, c.bottom]),
          boxShadow: [BoxShadow(color: c.edge, offset: const Offset(0, 3)), const BoxShadow(color: Color(0x47000000), offset: Offset(0, 6), blurRadius: 9)],
        ), Stack(alignment: Alignment.center, children: [
          Positioned(left: p * .12, right: p * .12, top: p * .05, height: p * .26, child: DecoratedBox(decoration: BoxDecoration(
            borderRadius: BorderRadius.vertical(top: Radius.elliptical(p * .76 * .4, p * .26 * .4), bottom: Radius.elliptical(p * .76 * .6, p * .26 * .6)),
            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x66FFFFFF), Color(0x00FFFFFF)])))),
          Transform.translate(offset: const Offset(0, 1), child: _glyph(inner, const Color(0x2E000000), size)),
          _glyph(inner, const Color(0xFFFFFFFF), size),
        ]));
      case GsPlateStyle.neu:
        final inner = _plateInner(name)!;
        final p = (size * 1.7).roundToDouble(), t = AppTokens.of(context);
        return _plate(p, BoxDecoration(
          borderRadius: BorderRadius.circular(p * .32),
          color: dark ? t.card : const Color(0xFFE9EEF6),
          boxShadow: dark
              ? const [BoxShadow(color: Color(0x80000000), offset: Offset(5, 5), blurRadius: 11), BoxShadow(color: Color(0x12FFFFFF), offset: Offset(-4, -4), blurRadius: 10)]
              : const [BoxShadow(color: Color(0xBFA3B1C6), offset: Offset(5, 5), blurRadius: 11), BoxShadow(color: Color(0xF2FFFFFF), offset: Offset(-5, -5), blurRadius: 11)],
        ), _glyph(inner, _neu[ci], size));
      case GsPlateStyle.glass:
        final inner = _plateInner(name)!;
        final p = (size * 1.7).roundToDouble(), g = _glass[ci];
        return _plate(p, BoxDecoration(
          borderRadius: BorderRadius.circular(p * .32),
          color: g[0].withValues(alpha: .2),
          border: Border.all(color: g[0].withValues(alpha: .55)),
          boxShadow: const [BoxShadow(color: Color(0x2E000000), offset: Offset(0, 4), blurRadius: 10)],
        ), _glyph(inner, dark ? g[1] : g[2], size));
      case GsPlateStyle.tiles:
        final hi = gsIconHash(name), p = (size * 1.65).roundToDouble(), t = _tile[hi];
        final ph = kGsPhFill[name];
        if (ph == null && !kGsIconFixed.contains(name)) return GsIcon(name, size: size, color: color); // js: no Phosphor glyph -> classic
        return _plate(p, BoxDecoration(
          borderRadius: BorderRadius.circular(p * .32),
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: t),
          boxShadow: const [BoxShadow(color: Color(0x4D000000), offset: Offset(0, 3), blurRadius: 8)],
        ), Stack(alignment: Alignment.center, children: [
          Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(p * .32),
            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment(0, .1), colors: [Color(0x47FFFFFF), Color(0x00FFFFFF)])))),
          kGsIconFixed.contains(name) ? _glyph(kGsIcons[name]!, const Color(0xFFFFFFFF), size) : _glyph(ph!, const Color(0xFFFFFFFF), size, vb: 256),
        ]));
    }
  }

  Widget _plate(double p, BoxDecoration d, Widget child) => Padding(
        padding: const EdgeInsets.only(right: 6, bottom: 3),
        child: SizedBox(width: p, height: p, child: DecoratedBox(decoration: d, child: Center(child: child))),
      );
}

// ---- follow the Settings look ---------------------------------------------------------------------------------------------
Widget _withLook(BuildContext context, Widget Function(String look) build) {
  // Widget tests without a ProviderScope draw the classic look instead of throwing.
  try {
    ProviderScope.containerOf(context, listen: false);
  } catch (_) {
    return build('classic');
  }
  return Consumer(builder: (c, ref, _) => build(ref.watch(iconStyleProvider)));
}

/// System icon that follows Settings > Icon style (js `icon(name, size)`): classic = plain Solar duotone; 3d / clay / sticker /
/// glass = the glyph on a box / neu / tiles / glass plate. Created with `GsIcon.auto('name', size: 20)`.
class GsAutoIcon extends GsIcon {
  const GsAutoIcon(super.name, {super.key, super.size, super.color, super.semanticLabel, this.tone});

  final int? tone;

  @override
  Widget build(BuildContext context) => _withLook(context, (look) {
        final ps = gsPlateOfLook(look);
        if (ps == null) return GsIcon(name, size: size, color: color, semanticLabel: semanticLabel);
        return Semantics(label: semanticLabel, image: true, excludeSemantics: semanticLabel != null, child: GsPlateIcon(name, size: size, tone: tone, style: ps, color: color));
      });
}

/// js MENU_3D: names the 3D pack draws with another drawing
const Map<String, String> _menu3d = {'ranking': 'trophy'};

/// js NAV_FIT: how much bigger than its glyph size each pack draws
const Map<String, double> kGsNavFit = {'clay': 1.35, 'sticker': 1.4, '3d': 1.35, 'classic': 1};

/// Menu icon (bottom bar, page titles, Home tiles; js `menuIcon` / `menuIconFit`): follows the pack of the look. [visual] = the
/// pixel width it should take whatever the pack (nav bar 26, page title 30); or give [size] = glyph size. [look] forces a
/// look (Settings previews). Home tiles: pass the 3D drawing as [name] (court, friends, market, poll, game, score, live).
class GsMenuIcon extends StatelessWidget {
  const GsMenuIcon(this.name, {super.key, this.visual, this.size = 24, this.look, this.color});

  static const double navVisual = 26;
  static const double titleVisual = 30;

  final String name;
  final double? visual;
  final double size;
  final String? look;
  final Color? color;

  @override
  Widget build(BuildContext context) => look != null ? _draw(look!) : _withLook(context, _draw);

  Widget _draw(String lk) {
    final pack = lk == 'glass' ? '3d' : lk;
    final fit = kGsNavFit[pack] ?? 1;
    final sz = visual != null ? math.max(14, (visual! / fit).round()).toDouble() : size;
    final variant = lk == 'glass' ? GsIcon3DVariant.glossy : GsIcon3DVariant.real;
    final glyph = kGsClassicTile[name] ?? (GsIcon.has(name) ? name : 'dashboard');
    if (pack == 'classic') return GsIcon(glyph, size: sz, color: color);
    if (pack == '3d') {
      final m = _menu3d[name];
      if (m != null) return GsIcon3D(m, size: (sz * 1.35).roundToDouble(), variant: variant);
      final k = kGsIconPlain.contains(name) || sz < 14 ? null : GsIcon3D.keyOf(name);
      if (k != null) return GsIcon3D(k, size: (sz * 1.35).roundToDouble(), variant: variant);
    }
    if (kGsIconPlain.contains(glyph) || sz < 14 || kGsIconFixed.contains(glyph)) return GsIcon(glyph, size: sz, color: color);
    return pack == 'sticker' ? GsStickerIcon(glyph, size: sz) : GsClayIcon(glyph, size: sz);
  }
}
