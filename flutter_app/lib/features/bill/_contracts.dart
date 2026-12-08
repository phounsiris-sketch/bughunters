// TEMP until P0 core: seams the bill package needs from other packages or from the P0b widgets that have not landed.
// Integration swaps these for the real ones; nothing else in the package changes.
//
//  - Slots (the plan: "widget slots in P0"): SessionGamesTab (P3), TournamentPanel (P4), DinnerRestaurantField and
//    CourtPicker (P6). Each is a provider holding a builder. Until the owner package overrides it, a simple
//    stand-in is shown.
//  - TournamentPort: the tournament engine bits the player-edit gate needs (js tourPlayersChange / tourSwap).
//  - billText: strings that are new in Flutter (keys start with fl_), kept here because assets/i18n belongs to P0.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';

// ------------------------------------------------------------------ slots

/// P3 fills the Games tab body of a session. [sessionId] is the session on screen.
typedef SessionGamesTabBuilder = Widget Function(BuildContext context, String sessionId);
final sessionGamesTabBuilderProvider = Provider<SessionGamesTabBuilder?>((ref) => null);

/// P4: the tournament start / next-step button or panel of a session
typedef TournamentPanelBuilder = Widget Function(BuildContext context, String sessionId);
final tournamentPanelBuilderProvider = Provider<TournamentPanelBuilder?>((ref) => null);

/// P6: restaurant pick of the dinner form. [dinner] is the dinner map being edited (restaurantId, restaurantName);
/// [onChanged] gets the new id and name ("" to clear).
typedef DinnerRestaurantFieldBuilder = Widget Function(BuildContext context, Map<String, dynamic> dinner, void Function(String id, String name) onChanged);
final dinnerRestaurantFieldBuilderProvider = Provider<DinnerRestaurantFieldBuilder?>((ref) => null);

/// P6: court picker. Null = the plain dropdown of this package.
typedef CourtPickerBuilder = Widget Function(BuildContext context, List<CourtDoc> courts, String? selectedId, void Function(String id) onPick);
final courtPickerBuilderProvider = Provider<CourtPickerBuilder?>((ref) => null);

// ------------------------------------------------------------------ tournament seam

/// What the session player edit needs from the tournament engine (P4). The default knows nothing: a session that has a
/// tournament is treated as running, and a swap in it asks before it cancels the tournament.
abstract class TournamentPort {
  /// Is there a tournament that is not finished (js `tourOf(s)` and `!tourComplete`)?
  bool isRunning(Map<String, dynamic> session);

  /// The players of the tournament right now (js tourCurIds)
  List<String> currentIds(Map<String, dynamic> session);

  /// A copy of the tournament with [from] replaced by [to] in the games not played yet (js tourSwap), null when it cannot
  Map<String, dynamic>? swap(Map<String, dynamic> session, String from, String to);
}

class NoTournamentPort implements TournamentPort {
  const NoTournamentPort();
  @override
  bool isRunning(Map<String, dynamic> session) => session['tourney'] is Map;
  @override
  List<String> currentIds(Map<String, dynamic> session) {
    final t0 = session['tourney'];
    return t0 is Map && t0['ids'] is List ? [for (final x in t0['ids'] as List) '$x'] : asStrList(session['players']);
  }

  @override
  Map<String, dynamic>? swap(Map<String, dynamic> session, String from, String to) => null;
}

final tournamentPortProvider = Provider<TournamentPort>((ref) => const NoTournamentPort());

// ------------------------------------------------------------------ strings that are new in Flutter

const Map<String, String> _flEn = {
  'fl_bill_gamesSoon': 'Games of this session appear here.',
  'fl_bill_offline': 'Offline: showing saved data',
  'fl_bill_noGroup': 'Pick a group first.',
  'fl_bill_writesOff': 'This build is read only on the live data.',
  'fl_bill_retry': 'Try again',
  'fl_bill_copyText': 'Copy text',
  'fl_bill_close': 'Close',
  'fl_bill_tapToZoom': 'Tap to enlarge',
  'fl_bill_receiptSoon': 'Receipt photos can be added from the web app for now.',
  'fl_bill_cancelSession': 'Cancel session',
  'fl_bill_cancelSessionAsk': 'Cancel this session? Players keep the record, nobody is charged.',
  'fl_bill_sessionCancelled': 'Session cancelled',
  'fl_bill_discardAsk': 'Leave without saving? Your changes will be lost.',
  'fl_bill_discardYes': 'Leave',
  'fl_bill_keepEditing': 'Keep editing',
};

const Map<String, String> _flLa = {
  'fl_bill_gamesSoon': 'ເກມຂອງຕາຕະລາງນີ້ຈະຢູ່ບ່ອນນີ້.',
  'fl_bill_offline': 'ອອບໄລນ໌: ສະແດງຂໍ້ມູນທີ່ບັນທຶກໄວ້',
  'fl_bill_noGroup': 'ເລືອກກຸ່ມກ່ອນ.',
  'fl_bill_writesOff': 'ແອັບນີ້ອ່ານໄດ້ຢ່າງດຽວໃນຂໍ້ມູນຈິງ.',
  'fl_bill_retry': 'ລອງໃໝ່',
  'fl_bill_copyText': 'ສຳເນົາຂໍ້ຄວາມ',
  'fl_bill_close': 'ປິດ',
  'fl_bill_tapToZoom': 'ແຕະເພື່ອຂະຫຍາຍ',
  'fl_bill_receiptSoon': 'ຮູບໃບບິນເພີ່ມໄດ້ຈາກເວັບກ່ອນ.',
  'fl_bill_cancelSession': 'ຍົກເລີກຕາຕະລາງ',
  'fl_bill_cancelSessionAsk': 'ຍົກເລີກຕາຕະລາງນີ້? ຜູ້ຫຼິ້ນຍັງມີປະຫວັດ, ບໍ່ມີໃຜຖືກເກັບເງິນ.',
  'fl_bill_sessionCancelled': 'ຍົກເລີກຕາຕະລາງແລ້ວ',
  'fl_bill_discardAsk': 'ອອກໂດຍບໍ່ບັນທຶກ? ການປ່ຽນແປງຈະຫາຍໄປ.',
  'fl_bill_discardYes': 'ອອກ',
  'fl_bill_keepEditing': 'ແກ້ໄຂຕໍ່',
};

/// Text of a key: the package's own fl_bill_ strings first, then the web strings through core `t`.
String billText(String key, [Map<String, Object?>? args]) {
  final local = I18n.instance.isLao ? (_flLa[key] ?? _flEn[key]) : _flEn[key];
  if (local == null) return t(key, args);
  if (args == null || args.isEmpty) return local;
  var out = local;
  args.forEach((k, v) => out = out.replaceAll('{$k}', '${v ?? ''}'));
  return out;
}
