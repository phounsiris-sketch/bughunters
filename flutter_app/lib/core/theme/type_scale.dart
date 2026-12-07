import 'package:material_ui/material_ui.dart';

/// The web design-system layer (css "Design system layer"): one scale for space, radius, type and motion.
class Gs {
  Gs._();

  // spacing --s1..--s5
  static const double s1 = 4;
  static const double s2 = 8;
  static const double s3 = 12;
  static const double s4 = 16;
  static const double s5 = 24;

  // radius --r-sm..--r-pill
  static const double rSm = 8;
  static const double rMd = 12;
  static const double rLg = 16;
  static const double rPill = 999;

  // type --t-xs..--t-xl (px = logical pixels)
  static const double tXs = 12;
  static const double tSm = 14;
  static const double tMd = 16;
  static const double tLg = 20;
  static const double tXl = 28;

  // motion --dur-fast, --dur, --ease-out
  static const Duration durFast = Duration(milliseconds: 150);
  static const Duration dur = Duration(milliseconds: 300);
  static const Curve easeOut = Cubic(0.22, 1, 0.36, 1);

  /// css body font-family: 'Montserrat', 'Noto Sans Lao', sans-serif. The font files are not bundled yet (P1 adds
  /// them with the theme picker); until then the platform font is used and Lao falls back to the system Lao font.
  static const String fontFamily = 'Montserrat';
  static const List<String> fontFallback = ['Noto Sans Lao'];

  /// Text styles of the scale (colour comes from the theme)
  static const TextStyle xs = TextStyle(fontSize: tXs);
  static const TextStyle sm = TextStyle(fontSize: tSm);
  static const TextStyle md = TextStyle(fontSize: tMd);
  static const TextStyle lg = TextStyle(fontSize: tLg, fontWeight: FontWeight.w700);
  static const TextStyle xl = TextStyle(fontSize: tXl, fontWeight: FontWeight.w800);
}
