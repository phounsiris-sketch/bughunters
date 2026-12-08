import '../../../core/core.dart';

/// Names from js/app.js (_MONTHS, _WEEKDAYS). Weekday 0 = Sunday like Date.getDay().
const List<String> _monthsEn = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const List<String> _monthsLa = ['ມັງກອນ', 'ກຸມພາ', 'ມີນາ', 'ເມສາ', 'ພຶດສະພາ', 'ມິຖຸນາ', 'ກໍລະກົດ', 'ສິງຫາ', 'ກັນຍາ', 'ຕຸລາ', 'ພະຈິກ', 'ທັນວາ'];
const List<String> _wdEn = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const List<String> _wdLa = ['ອາທິດ', 'ຈັນ', 'ອັງຄານ', 'ພຸດ', 'ພະຫັດ', 'ສຸກ', 'ເສົາ'];
const List<String> _wdNarrowEn = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
const List<String> _wdNarrowLa = ['ອາ', 'ຈ', 'ອ', 'ພ', 'ພຫ', 'ສຸ', 'ສ'];

bool get _la => I18n.instance.lang == 'la';

String weekdayShort(int wd) => (_la ? _wdLa : _wdEn)[wd % 7];
String weekdayNarrow(int wd) => (_la ? _wdNarrowLa : _wdNarrowEn)[wd % 7];
String monthName(int m0) => (_la ? _monthsLa : _monthsEn)[m0];
String monthShort(int m0) => _la ? _monthsLa[m0] : _monthsEn[m0].substring(0, 3);

/// "2026-10-01" -> "1 Oct 2026" (js fmtDate)
String fmtDate(String iso) {
  if (iso.length < 10) return iso;
  final p = iso.split('-').map(int.parse).toList();
  return '${p[2]} ${monthShort(p[1] - 1)} ${p[0]}';
}

/// "18:00 – 20:00"
String fmtTimeRangeText(String from, String to) => from.isEmpty ? '' : (to.isEmpty ? from : '$from – $to');

String fmtHours(num n) => '${n == n.roundToDouble() ? n.toInt() : n}${t('hShort')}';
