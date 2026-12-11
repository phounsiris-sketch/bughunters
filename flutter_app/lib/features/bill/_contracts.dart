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

/// P6 fills the Health summary card and the latest-workout card at the top of the Dashboard Leaders tab (web dashboard.js).
final healthLeadersBuilderProvider = Provider<Widget Function(BuildContext context)?>((ref) => null);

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

/// P6: open the court form so an admin can pin the court on the map (js pinSessionCourt). Null = no pin button.
typedef CourtPinOpener = Future<void> Function(BuildContext context, CourtDoc court);
final courtPinOpenerProvider = Provider<CourtPinOpener?>((ref) => null);

final tournamentPortProvider = Provider<TournamentPort>((ref) => const NoTournamentPort());

// ------------------------------------------------------------------ receipt photos

/// Bill photos (js readReceiptImage + dbSaveImage + _dropOrphanImgs). The photo is compressed when it is picked and kept
/// as a data URL in the form; the references ("img:ID") are made when the bill is saved. Integration fills it with the
/// shared photo service (1080 px, JPEG ~75%, no EXIF/GPS, small).
abstract class ReceiptPort {
  /// Pick from the camera or the gallery; the compressed photo as a data URL, null when cancelled
  Future<String?> pick({required bool camera});

  /// Save a data URL as its own image document; returns the "img:ID" reference
  Future<String> store(String dataUrl);

  /// Delete photos the bill no longer uses (best effort)
  Future<void> discard(Iterable<String> refs);
}

final receiptPortProvider = Provider<ReceiptPort?>((ref) => null);

// ------------------------------------------------------------------ strings

/// Text of a key (fl_bill_* are in assets/i18n/fl_en.json and fl_la.json, the web strings in en.json / la.json).
String billText(String key, [Map<String, Object?>? args]) => t(key, args);
