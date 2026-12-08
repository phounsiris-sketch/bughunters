/// Port of the money and date helpers of js/app.js used by the bill package (fmtLAK, fmtShort, parseMoney,
/// fmtDate, monthShort, weekdayShort, fmtHours) and of js/public.js `_addDays`. Same rounding as the web.
library;

import 'package:godsmash/core/core.dart';

/// "206,000 ₭". [symbol] is the group's currency symbol (js curSymbol()).
String fmtLak(num? n, String symbol) {
  var v = jsRound(n ?? 0);
  if (v == 0) v = 0; // never "-0"
  return '${groupThousands(v)} $symbol';
}

String _trimZeros(String s) => s.replaceFirst(RegExp(r'\.?0+$'), '');

/// js fmtShort: 930000 -> "930K ₭", 1250000 -> "1.25M ₭", never "1000K".
String fmtShort(num? n, String symbol) {
  var v = jsRound(n ?? 0);
  if (v == 0) v = 0;
  final a = v.abs();
  String out;
  if (a >= 1e9 - 5e6) {
    out = '${_trimZeros((v / 1e9).toStringAsFixed(2))}B';
  } else if (a >= 1e6 - 5e2 && jsRound(a / 1e3) >= 1000) {
    out = '${_trimZeros((v / 1e6).toStringAsFixed(2))}M';
  } else if (a >= 1e6) {
    out = '${_trimZeros((v / 1e6).toStringAsFixed(2))}M';
  } else if (a >= 1e3) {
    out = '${(v / 1e3).toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')}K';
  } else {
    out = v.toStringAsFixed(0);
  }
  return '$out $symbol';
}

/// js parseMoney: "1,234,567" and "1.234.567" are 1234567, "12.5" is 12.5, junk is 0, never negative.
double parseMoney(String? str) {
  var x = (str ?? '').replaceAll(RegExp(r'[^0-9.]'), '');
  if ('.'.allMatches(x).length > 1 || RegExp(r'^\d{1,3}\.\d{3}$').hasMatch(x)) x = x.replaceAll('.', '');
  final n = double.tryParse(x);
  return n == null || n.isNaN ? 0 : n;
}

/// "2" for 2.0, "1.5" for 1.5 (the way JavaScript prints a number)
String numStr(num n) => n == n.truncate() ? n.truncate().toString() : n.toString();

const _monthsEn = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const _monthsLa = ['ມັງກອນ', 'ກຸມພາ', 'ມີນາ', 'ເມສາ', 'ພຶດສະພາ', 'ມິຖຸນາ', 'ກໍລະກົດ', 'ສິງຫາ', 'ກັນຍາ', 'ຕຸລາ', 'ພະຈິກ', 'ທັນວາ'];
const _weekdaysEn = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const _weekdaysLa = ['ອາທິດ', 'ຈັນ', 'ອັງຄານ', 'ພຸດ', 'ພະຫັດ', 'ສຸກ', 'ເສົາ'];

bool get _la => I18n.instance.isLao;

/// m is 0..11. "Oct" / "ຕຸລາ"
String monthShort(int m) => _la ? _monthsLa[m] : _monthsEn[m].substring(0, 3);

/// "October 2026" / "ຕຸລາ 2026"
String monthYear(int y, int m) => '${_la ? _monthsLa[m] : _monthsEn[m]} $y';

/// wd is 0..6, Sunday first (js Date.getDay)
String weekdayShort(int wd) => _la ? _weekdaysLa[wd] : _weekdaysEn[wd];

/// "2h" / "2 ຊມ" (the unit comes from the i18n key hShort)
String fmtHours(num n) => numStr(n) + t('hShort');

/// "2026-10-01" -> "1 Oct 2026"
String fmtDate(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  final d = DateTime.tryParse('${iso}T00:00:00');
  if (d == null) return iso;
  return '${d.day} ${monthShort(d.month - 1)} ${d.year}';
}

/// Local calendar date of [now] as yyyy-mm-dd (js _todayIso)
String todayIso([DateTime? now]) {
  final d = now ?? DateTime.now();
  return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// js _addDays: calendar arithmetic on a yyyy-mm-dd string
String addDays(String iso, int n) {
  final p = iso.split('-').map(int.parse).toList();
  final d = DateTime.utc(p[0], p[1], p[2] + n);
  return d.toIso8601String().substring(0, 10);
}

/// Same colour for the same person everywhere (js colorFor, COLORS)
const avatarColors = [0xFF4F46E5, 0xFF059669, 0xFFD97706, 0xFFDC2626, 0xFF7C3AED, 0xFF0891B2, 0xFFDB2777, 0xFF65A30D];

int colorFor(String? uid) {
  var h = 0;
  for (final c in (uid ?? '').codeUnits) {
    h = (h * 31 + c) & 0xFFFFFFFF;
  }
  return avatarColors[h % avatarColors.length];
}

/// "Fri 10 Oct, 00:00" of an epoch ms in Bangkok time (js fmtCloseTime)
String fmtCloseTime(int ms) {
  final l = DateTime.fromMillisecondsSinceEpoch(ms + bkkMs, isUtc: true);
  return '${weekdayShort(l.weekday % 7)} ${l.day} ${monthShort(l.month - 1)}, '
      '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
}

/// Bangkok = UTC+7
const int bkkMs = 7 * 3600000;

/// js fmtTimeLeft
String fmtTimeLeft(int ms) {
  final m = (ms / 60000).round() < 1 ? 1 : (ms / 60000).round();
  if (m < 60) return '$m ${t('minShort')}';
  final h = m ~/ 60;
  if (h < 48) return '$h${t('hShort')}${h < 6 && m % 60 != 0 ? ' ${m % 60} ${t('minShort')}' : ''}';
  return '${(h / 24).round()} ${t('daysWord')}';
}
