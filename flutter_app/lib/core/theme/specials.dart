import 'package:material_ui/material_ui.dart';

/// One of the 8 special (gimmick) themes (js/app.js SPECIALS). Names and colours only; the canvas effects
/// (bats, lanterns, orbs, waves, butterflies, sky, hearts, curse) are painted by P1.
@immutable
class SpecialTheme {
  const SpecialTheme({
    required this.id,
    required this.nameKey,
    required this.swatches,
    required this.header,
    required this.effect,
    required this.effectCount,
    this.windowFrom,
    this.windowTo,
  });

  /// halloween, cny, orbs, pirate, reaper, doraemon, valentine, jujutsu
  final String id;

  /// i18n key of the name (spHalloween ...)
  final String nameKey;

  /// bg, card, primary, accent of the picker swatch
  final List<Color> swatches;

  /// Header (app bar / status bar) colour
  final Color header;

  /// Effect name: bats, lanterns, orbs, waves, butterflies, sky, hearts, curse
  final String effect;

  /// How many effect sprites
  final int effectCount;

  /// Date window "MM-DD" in which the theme is offered / suggested; null = always
  final String? windowFrom;
  final String? windowTo;

  /// Is [day] inside the window? Windows can wrap the new year ("12-20" to "01-05").
  bool inWindow(DateTime day) {
    final f = windowFrom, t = windowTo;
    if (f == null || t == null) return true;
    final d = '${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    return f.compareTo(t) <= 0 ? (d.compareTo(f) >= 0 && d.compareTo(t) <= 0) : (d.compareTo(f) >= 0 || d.compareTo(t) <= 0);
  }
}

/// js/app.js SPECIALS, same order
class Specials {
  Specials._();

  static const List<SpecialTheme> all = [
    SpecialTheme(
      id: 'halloween',
      nameKey: 'spHalloween',
      swatches: [Color(0xFF120A2E), Color(0xFF251650), Color(0xFFC2410C), Color(0xFFFDBA74)],
      header: Color(0xFF1B0F45),
      effect: 'bats',
      effectCount: 3,
      windowFrom: '10-20',
      windowTo: '11-02',
    ),
    SpecialTheme(
      id: 'cny',
      nameKey: 'spCny',
      swatches: [Color(0xFF2A0606), Color(0xFF4F1010), Color(0xFFB91C1C), Color(0xFFFCD34D)],
      header: Color(0xFF4A0A0A),
      effect: 'lanterns',
      effectCount: 10,
      windowFrom: '01-20',
      windowTo: '02-25',
    ),
    SpecialTheme(
      id: 'orbs',
      nameKey: 'spOrbs',
      swatches: [Color(0xFF06224D), Color(0xFF104A98), Color(0xFFC2410C), Color(0xFFFBBF24)],
      header: Color(0xFF0D3F8F),
      effect: 'orbs',
      effectCount: 7,
    ),
    SpecialTheme(
      id: 'pirate',
      nameKey: 'spPirate',
      swatches: [Color(0xFF071634), Color(0xFF133573), Color(0xFFDC2626), Color(0xFFFBBF24)],
      header: Color(0xFF0D2552),
      effect: 'waves',
      effectCount: 3,
    ),
    SpecialTheme(
      id: 'reaper',
      nameKey: 'spReaper',
      swatches: [Color(0xFF08080C), Color(0xFF1B1B24), Color(0xFFC2410C), Color(0xFFFAFAFA)],
      header: Color(0xFF121218),
      effect: 'butterflies',
      effectCount: 5,
    ),
    SpecialTheme(
      id: 'doraemon',
      nameKey: 'spDoraemon',
      swatches: [Color(0xFF082A5C), Color(0xFF0F5BB5), Color(0xFFE11D48), Color(0xFFFDE047)],
      header: Color(0xFF0B4A9E),
      effect: 'sky',
      effectCount: 6,
    ),
    SpecialTheme(
      id: 'valentine',
      nameKey: 'spValentine',
      swatches: [Color(0xFF2B0A14), Color(0xFF5C1228), Color(0xFFE11D48), Color(0xFFFECDD3)],
      header: Color(0xFF4A0F20),
      effect: 'hearts',
      effectCount: 14,
      windowFrom: '02-07',
      windowTo: '02-15',
    ),
    SpecialTheme(
      id: 'jujutsu',
      nameKey: 'spJujutsu',
      swatches: [Color(0xFF07060F), Color(0xFF1A1436), Color(0xFF7C3AED), Color(0xFF38BDF8)],
      header: Color(0xFF0F0B22),
      effect: 'curse',
      effectCount: 6,
    ),
  ];

  static SpecialTheme? byId(String? id) {
    for (final s in all) {
      if (s.id == id) return s;
    }
    return null;
  }
}
