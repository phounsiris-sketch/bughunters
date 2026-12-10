// The tournament side of the live score "Change player" sheet (js tourLiveCands / tourLiveSub). Pure candidate ranking,
// and the walkover path that opens the stand-in sheet. The live package reaches these through its LiveTourPort.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';

import 'controller.dart';
import 'engine.dart';
import 'sheets.dart';
import 'tournament_screen.dart' show buildTnControllerOf;

/// js tourLiveCands: who may step in for [outUid] in the live game of [tour] ([a] / [b] = the teams on court now),
/// best first (fewest games, then name), with games played; [best] = the first. Null = nothing to change.
({List<({String u, int k})> cands, String? best})? tnLiveCands(Map<String, dynamic> session, Map<String, dynamic> tour, List<String> a, List<String> b, String outUid, String Function(String uid) nameOf) {
  final t = tourOf(session);
  if (t == null) return null;
  final gi = tourResolveGi(t, (tour['gi'] as num?)?.toInt() ?? 0, tour['lab'] as String?);
  final all = tourAll(t);
  if (gi < 0 || gi >= all.length) return null;
  final lg = all[gi];
  if (tourDone(lg) || lg['wo'] == true || lg['v'] == true) return null;
  int pos(String u) => tourPosOf(t, u, lg);
  final on = [for (final u in [...a, ...b]) pos(u)].where((i) => i >= 0).toList();
  final from = pos(outUid);
  if (from < 0) return null;
  final rank = tourRankEligible(t, lg, from, (i) => nameOf(tourUid(t, i, lg)), on);
  return (cands: [for (final i in rank) (u: tourUid(t, i, lg), k: tourPlayed(t, i))], best: rank.isEmpty ? null : tourUid(t, rank.first, lg));
}

/// A controller that tells whether the stand-in sheet ended in a walkover
class _WalkoverController extends TnController {
  _WalkoverController({required super.sid, required super.store, required super.hof});
  bool asked = false;
  final done = <bool>[];

  @override
  Future<void> askSub(int gi, {required int from, required int to, required String why, required String note, required bool all}) async {
    asked = true;
    if (to >= 0) {
      // a substitute is free for that player: the live Change player sheet is the place for it
      done.add(false);
      return;
    }
    await super.askSub(gi, from: from, to: to, why: why, note: note, all: all);
    final g = T == null ? null : tourAll(T!)[gi];
    done.add(g != null && g['wo'] == true);
  }
}

/// js tourLiveSub, nobody free: the stand-in sheet and its yes / no; true when the game now ended as a walkover.
Future<bool> tnLiveWalkover(BuildContext context, ProviderContainer ref, Map<String, dynamic> session, Map<String, dynamic> tour, List<String> a, List<String> b) async {
  final base = buildTnControllerOf(ref, '${session['id'] ?? tour['sid']}');
  final c = _WalkoverController(sid: base.sid, store: base.store, hof: base.hof);
  c.setUsers(ref.read(usersByIdProvider), notify: false);
  c.onSession(session, canRun: true, notify: false);
  c.ask = (x) => showTnAsk(context, x);
  final t = c.T;
  if (t == null) return false;
  final gi = tourResolveGi(t, (tour['gi'] as num?)?.toInt() ?? 0, tour['lab'] as String?);
  final lg = tourAll(t)[gi];
  final on = [for (final u in [...a, ...b]) tourPosOf(t, u, lg)].where((i) => i >= 0).toList();
  await showTnSub(context, c, gi, on: on);
  if (!c.asked) return false;
  while (c.done.isEmpty) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  return c.done.first;
}
