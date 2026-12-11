// TEMP until P0 core / P2 / P4: small pieces other packages will own. Swap the import when they land.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
  return gsFmtDate(iso, lang: lang);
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

// ---------------------------------------------------------------------------------------- providers other packages own

/// TEMP until P6 (push): "on" | "off" | "blocked" | "unsupported" (js pbState). The bell row and dot read it.
final pushStateProvider = Provider<String>((ref) => 'unsupported');

/// TEMP until P4: replaces [tourMergeMatchesTemp] with the real tourMergeMatches.
final tourMergeProvider = Provider<TourMerge>((ref) => tourMergeMatchesTemp);

/// TEMP until P4: builds the Hall of Fame tab body of the Stats page (hofHtml). Null = a "coming" placeholder.
final hofTabBuilderProvider = Provider<Widget Function(BuildContext context)?>((ref) => null);

/// Home Health swipe card data (web homeHealthCardHtml): this month in minutes, one bar per week. Null = Health card hidden.
/// The places_social package fills it (lib/app_wiring.dart).
class HomeHealth {
  const HomeHealth({required this.totalMin, required this.kcal, required this.hasKcal, required this.sessions, required this.weeks});
  final int totalMin;
  final int kcal;
  final bool hasKcal;
  final int sessions;
  final List<({int n, num min, bool now})> weeks;
}

final homeHealthProvider = Provider<HomeHealth?>((ref) => null);

/// TEMP until P1/P0: short name of a user for display (js getUserName). Falls back to the email name, then "?".
String userNameOf(Map<String, UserDoc> users, String uid) {
  final u = users[uid];
  if (u == null) return uid.isEmpty ? '' : t('unknownPlayer');
  if (u.displayName.isNotEmpty) return u.displayName;
  if (u.email.isNotEmpty) return u.email.split('@').first;
  return t('unknownPlayer');
}

/// What the "..." menu of a game card does (edit vote, edit session details, open the bill, delete with trash).
/// The Games list only decides who sees which item; lib/app_wiring.dart provides P2's real flows. Every callback gets
/// the [WidgetRef] of the list so a flow can read providers.
class GameCardActions {
  const GameCardActions({required this.editPoll, required this.editDetails, required this.openBill, required this.deletePoll, required this.deleteSession});
  final void Function(BuildContext context, WidgetRef ref, String pollId) editPoll;
  final void Function(BuildContext context, WidgetRef ref, String sessionId) editDetails;
  final void Function(BuildContext context, WidgetRef ref, String sessionId) openBill;
  final void Function(BuildContext context, WidgetRef ref, String pollId) deletePoll;
  final void Function(BuildContext context, WidgetRef ref, String sessionId) deleteSession;
}

final gameCardActionsProvider = Provider<GameCardActions>((ref) {
  void soon(BuildContext c, WidgetRef r, String id) => ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('P2')));
  return GameCardActions(
    editPoll: soon,
    editDetails: soon,
    openBill: (c, r, id) => GoRouter.of(c).push(Routes.sessionPath(id, tab: 'bill')),
    deletePoll: soon,
    deleteSession: soon,
  );
});

/// The group switcher sheet of the header. Null = this package's own simple sheet; lib/app_wiring.dart provides P1's full
/// flow (my groups, create, join with a link, find a group).
/// Opens the "share my card" sheet (web openShareCard) from the Rankings hero. lib/app_wiring.dart provides it; null hides the button.
final shareMyCardProvider = Provider<Future<void> Function(BuildContext context, WidgetRef ref)?>((ref) => null);

/// The group switcher sheet of the header (see above)
final groupSwitcherProvider = Provider<void Function(BuildContext context)?>((ref) => null);
