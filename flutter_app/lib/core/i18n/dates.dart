import 'i18n.dart';

const _monthsEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _monthsLa = ['ມັງກອນ', 'ກຸມພາ', 'ມີນາ', 'ເມສາ', 'ພຶດສະພາ', 'ມິຖຸນາ', 'ກໍລະກົດ', 'ສິງຫາ', 'ກັນຍາ', 'ຕຸລາ', 'ພະຈິກ', 'ທັນວາ'];

/// The one date formatter (js fmtDate): "2026-12-10" -> "10 Dec 2026" (EN) or "10 ທັນວາ 2026" (LA).
/// [lang] defaults to the app language. Empty / null -> ''; text that is not a yyyy-mm-dd date is returned as it is.
String gsFmtDate(String? iso, {String? lang}) {
  if (iso == null || iso.isEmpty) return '';
  final d = DateTime.tryParse(iso.length >= 10 ? iso.substring(0, 10) : iso);
  if (d == null) return iso;
  final la = (lang ?? I18n.instance.lang) == 'la';
  return '${d.day} ${(la ? _monthsLa : _monthsEn)[d.month - 1]} ${d.year}';
}
