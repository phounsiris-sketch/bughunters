import 'package:material_ui/material_ui.dart';

import 'type_scale.dart';

/// Text roles of the web CSS (font size / weight / letter-spacing per class). Colour is NOT set here:
/// the widget picks it from AppTokens. Lao text must not get letter-spacing (css `:lang(lo)`), so use [lao].
class GsText {
  GsText._();

  static const TextStyle header = TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 0.5); // .header-title
  static const TextStyle headerSub = TextStyle(fontSize: 12); // .header-sub
  static const TextStyle cardTitle = TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1); // .card-title / .section-title (UPPERCASE)
  static const TextStyle formLabel = TextStyle(fontSize: 13, fontWeight: FontWeight.w600); // .form-label
  static const TextStyle input = TextStyle(fontSize: 14); // .form-input
  static const TextStyle chip = TextStyle(fontSize: 13, fontWeight: FontWeight.w500); // .chip
  static const TextStyle seg = TextStyle(fontSize: 13, fontWeight: FontWeight.w600); // .seg-btn
  static const TextStyle tab = TextStyle(fontSize: 13, fontWeight: FontWeight.w500); // .dash-tab
  static const TextStyle btn = TextStyle(fontSize: Gs.tMd, fontWeight: FontWeight.w700); // .btn-primary (design layer)
  static const TextStyle btnSm = TextStyle(fontSize: 13, fontWeight: FontWeight.w600); // .edit-btn
  static const TextStyle pill = TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.3); // .pill (UPPERCASE)
  static const TextStyle badge = TextStyle(fontSize: 12, fontWeight: FontWeight.w700); // .badge
  static const TextStyle modalTitle = TextStyle(fontSize: 18, fontWeight: FontWeight.w700); // .modal-title
  static const TextStyle sheetTitle = TextStyle(fontSize: 16, fontWeight: FontWeight.w700); // .sheet-title
  static const TextStyle sheetBig = TextStyle(fontSize: 34, fontWeight: FontWeight.w800); // .sheet-big
  static const TextStyle sheetBody = TextStyle(fontSize: 13); // .sheet-body
  static const TextStyle emptyTitle = TextStyle(fontSize: 16, fontWeight: FontWeight.w600); // .empty-title
  static const TextStyle emptyText = TextStyle(fontSize: 13); // .empty-text
  static const TextStyle body = TextStyle(fontSize: 14); // person-name, item-name base
  static const TextStyle bodyMedium = TextStyle(fontSize: 14, fontWeight: FontWeight.w500);
  static const TextStyle amount = TextStyle(fontSize: 14, fontWeight: FontWeight.w600); // .person-amount
  static const TextStyle small = TextStyle(fontSize: 12); // .nav-card-text small
  static const TextStyle toast = TextStyle(fontSize: 14, fontWeight: FontWeight.w600); // .toast
  static const TextStyle stepperNum = TextStyle(fontSize: 18, fontWeight: FontWeight.w700); // .stepper b

  /// Lao script: no letter-spacing (shaping breaks) and no uppercase.
  static TextStyle lao(TextStyle s) => s.copyWith(letterSpacing: 0);
}
