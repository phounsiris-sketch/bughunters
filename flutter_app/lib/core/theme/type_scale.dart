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

  // radius beyond the scale (css: form-input 10, seg-btn 9, cs-menu 14, modal-card 20, sheet 22)
  static const double rSeg = 9;
  static const double rInput = 10;
  static const double rMenu = 14;
  static const double rModal = 20;
  static const double rSheet = 22;

  // spacing beyond the scale (css .form-row gap 10, .form-group margin 14)
  static const double formGap = 10;
  static const double groupGap = 14;

  // borders and states
  static const double bw = 1;
  static const double bwStrong = 2;
  static const double opDisabled = 0.5;
  static const double opEmptyIcon = 0.6;
  static const double pressScale = 0.97;

  // touch targets (css: min-height 46 buttons, 40 edit/delete)
  static const double btnH = 46;
  static const double btnHSm = 40;

  // more motion (css cs-in .12s, nav bounce .42s cubic-bezier(.34,1.56,.64,1))
  static const Duration durMenu = Duration(milliseconds: 120);
  static const Duration durNav = Duration(milliseconds: 420);
  static const Curve easeBack = Cubic(0.34, 1.56, 0.64, 1);

  // shadows (css --shadow-1, --shadow-2, .cs-menu)
  static const List<BoxShadow> shadow1 = [BoxShadow(color: Color(0x1F000000), offset: Offset(0, 2), blurRadius: 10)];
  static const List<BoxShadow> shadow2 = [BoxShadow(color: Color(0x47000000), offset: Offset(0, 8), blurRadius: 24)];
  static const List<BoxShadow> shadowMenu = [BoxShadow(color: Color(0x59000000), offset: Offset(0, 12), blurRadius: 32)];

  /// css body font-family: 'Montserrat', 'Noto Sans Lao', sans-serif. Both are bundled in assets/fonts (static TTFs, OFL).
  static const String fontFamily = 'Montserrat';
  static const List<String> fontFallback = ['Noto Sans Lao'];

  /// Text styles of the scale (colour comes from the theme)
  static const TextStyle xs = TextStyle(fontSize: tXs);
  static const TextStyle sm = TextStyle(fontSize: tSm);
  static const TextStyle md = TextStyle(fontSize: tMd);
  static const TextStyle lg = TextStyle(fontSize: tLg, fontWeight: FontWeight.w700);
  static const TextStyle xl = TextStyle(fontSize: tXl, fontWeight: FontWeight.w800);
}
