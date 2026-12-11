// What the live score asks the tournament for the "Change player" sheet of a tournament game (js tourLiveCands /
// tourLiveSub). The live package does not know the tournament; integration fills this port (app_wiring.dart).
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Who may come in for the player going out: user ids best first with the games they played, and the best one.
class TourCands {
  const TourCands(this.cands, this.best);
  final List<({String u, int k})> cands;
  final String? best;
}

abstract class LiveTourPort {
  /// js tourLiveCands: [tour] is the game's `tour` map, [a] / [b] the teams on court. Null = no tournament game to change.
  TourCands? candidates(Map<String, dynamic> tour, List<String> a, List<String> b, String outUid);

  /// js tourLiveSub (nobody free): the tournament's stand-in sheet and its yes / no. True when the game ended as a walkover.
  Future<bool> walkover(BuildContext context, Map<String, dynamic> tour, List<String> a, List<String> b);
}

final liveTourPortProvider = Provider<LiveTourPort?>((ref) => null);

/// Is a tournament running in this session (js `tourOf(s)` and `!tourComplete`)? Players cannot be added from the live score then.
/// The default is the safe reading: any tournament counts. Integration swaps in the engine's own test.
final liveTourRunningProvider = Provider<bool Function(Map<String, dynamic> session)>((ref) => (s) => s['tourney'] is Map);
