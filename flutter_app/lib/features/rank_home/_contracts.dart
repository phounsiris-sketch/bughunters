// TEMP until P0 core / P2 / P4: small pieces other packages will own. Swap the import when they land.
library;

import '../../core/core.dart';
import 'logic/stat_match.dart';

/// TEMP until P4: js tournament.js tourMergeMatches(real matches, sessions, gid). Returns the saved matches plus the
/// real games of every session tournament (walkovers left out), oldest first. P4 replaces this body; until then
/// tournament games are NOT merged (parity gap: ratings miss tournament games).
typedef TourMerge = List<StatMatch> Function(List<StatMatch> real, List<SessionDoc> sessions, String gid);

List<StatMatch> tourMergeMatchesTemp(List<StatMatch> real, List<SessionDoc> sessions, String gid) => real;

/// TEMP until P0: js app.js date helpers (the I18n language decides Lao or English names).
const _monthsEn = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const _monthsLa = ['ມັງກອນ', 'ກຸມພາ', 'ມີນາ', 'ເມສາ', 'ພຶດສະພາ', 'ມິຖຸນາ', 'ກໍລະກົດ', 'ສິງຫາ', 'ກັນຍາ', 'ຕຸລາ', 'ພະຈິກ', 'ທັນວາ'];
const _wdEn = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const _wdLa = ['ອາທິດ', 'ຈັນ', 'ອັງຄານ', 'ພຸດ', 'ພະຫັດ', 'ສຸກ', 'ເສົາ'];

bool _la(String? lang) => (lang ?? I18n.instance.lang) == 'la';

/// js monthShort(m) m = 0..11
String monthShortOf(int m, {String? lang}) => _la(lang) ? _monthsLa[m] : _monthsEn[m].substring(0, 3);

/// js monthYear
String monthYearOf(int y, int m, {String? lang}) => '${_la(lang) ? _monthsLa[m] : _monthsEn[m]} $y';

/// js weekdayShort(wd) wd = 0 (Sunday)..6
String weekdayShortOf(int wd, {String? lang}) => _la(lang) ? _wdLa[wd] : _wdEn[wd];

/// js fmtDate: "2026-10-01" -> "1 Oct 2026"
String fmtDateIso(String iso, {String? lang}) {
  if (iso.isEmpty) return '';
  final d = DateTime.tryParse('${iso}T00:00:00');
  if (d == null) return iso;
  return '${d.day} ${monthShortOf(d.month - 1, lang: lang)} ${d.year}';
}

/// js fmtShort: 930000 -> "930K", 1250000 -> "1.25M" (symbol added by the caller)
String fmtShortNum(num n) {
  final v = jsRound(n);
  final a = v.abs();
  String trim(String s) => s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
  if (a >= 1e9 - 5e6) return '${trim((v / 1e9).toStringAsFixed(2))}B';
  if (a >= 1e6 - 5e2 && jsRound(a / 1e3) >= 1000) return '${trim((v / 1e6).toStringAsFixed(2))}M';
  if (a >= 1e6) return '${trim((v / 1e6).toStringAsFixed(2))}M';
  if (a >= 1e3) return '${(v / 1e3).toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')}K';
  return v.toStringAsFixed(0);
}

/// js fmtLAK without the symbol: 206000 -> "206,000"
String fmtMoneyNum(num n) => groupThousands(n);
