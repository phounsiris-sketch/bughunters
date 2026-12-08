import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'gs_icon_data.dart';
import 'gs_icon_packs.dart' show kGsSolarBold;
import 'gs_icon_packs_widgets.dart';

/// One glyph of the web icon set (js/icons.js `icon(name, size)`): Solar Duotone, 24 px viewBox, follows the text colour.
/// Classic pack + the fixed `shuttle` / `scoreboard` glyphs. The other packs: GsIcon3D, GsClayIcon, GsStickerIcon, GsPlateIcon,
/// GsMenuIcon and `GsIcon.auto` (gs_icon_packs_widgets.dart). Unknown names draw nothing (the web returns an empty string too).
class GsIcon extends StatelessWidget {
  const GsIcon(this.name, {super.key, this.size = 20, this.color, this.semanticLabel, this.bold = false});

  /// the Solar Bold glyph (js SOLAR_BOLD, the filled look the plates draw) when there is one; else the classic glyph
  final bool bold;

  /// System icon that follows Settings > Icon style (js `icon(name, size)`): plain Solar in classic, else the glyph on a plate.
  /// Implemented by GsAutoIcon (gs_icon_packs_widgets.dart).
  factory GsIcon.auto(String name, {Key? key, double size = 20, Color? color, String? semanticLabel, int? tone}) =>
      GsAutoIcon(name, key: key, size: size, color: color, semanticLabel: semanticLabel, tone: tone);

  final String name;
  final double size;

  /// Defaults to the surrounding IconTheme / DefaultTextStyle colour (like `currentColor`).
  final Color? color;
  final String? semanticLabel;

  static bool has(String name) => kGsIcons.containsKey(name);
  static Iterable<String> get names => kGsIcons.keys;

  static String _hex(Color c) {
    String h(double v) => (v * 255).round().toRadixString(16).padLeft(2, '0');
    return '#${h(c.r)}${h(c.g)}${h(c.b)}';
  }

  @override
  Widget build(BuildContext context) {
    final inner = (bold ? kGsSolarBold[name] : null) ?? kGsIcons[name];
    if (inner == null) return SizedBox(width: size, height: size);
    final c = color ?? IconTheme.of(context).color ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF000000);
    final svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">${inner.replaceAll('currentColor', _hex(c))}</svg>';
    Widget w = SvgPicture.string(svg, width: size, height: size);
    if (c.a < 1) w = Opacity(opacity: c.a, child: w);
    return Semantics(label: semanticLabel, image: true, excludeSemantics: semanticLabel != null, child: w);
  }
}
