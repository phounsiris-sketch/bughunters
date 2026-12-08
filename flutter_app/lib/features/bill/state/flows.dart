/// User flows that mix a confirm sheet, a service call and a toast (delete session with Undo, mark paid, vote ...).
/// Kept out of the screens so each screen stays a layout.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import '../_contracts.dart';
import '../bill_service.dart';
import '../logic/format.dart';
import '../logic/session_logic.dart';
import '../widgets/common.dart';
import 'bill_providers.dart';

/// js deleteSessionById: asks first (what goes with it), moves everything to the trash, offers ONE Undo.
/// Returns true when the session was deleted.
Future<bool> deleteSessionFlow(BuildContext context, WidgetRef ref, SessionDoc s) async {
  final gid = s.groupId;
  final matches = ref.read(groupMatchesProvider(gid)).value ?? const <MatchDoc>[];
  final games = matches.where((m) => m.sessionId == s.id).length;
  final hof = (ref.read(hallOfFameProvider(gid)).value ?? const <HofDoc>[]).any((r) => r.id == s.id || r.sid == s.id);
  PollDoc? poll;
  if (s.pollId != null) {
    for (final p in ref.read(pollsProvider).value ?? const <PollDoc>[]) {
      if (p.id == s.pollId) poll = p;
    }
  }
  final linked = poll != null && poll.status == 'confirmed' && poll.sessionId == s.id;
  final info = sessionDeleteInfo(s, games: games, hof: hof, poll: linked);
  final ok = await showConfirmSheet(context, title: info.title, detail: info.detail, body: info.body, yes: info.yes, danger: true);
  if (!ok || !context.mounted) return false;
  final svc = ref.read(billServiceProvider);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final uid = ref.read(currentUidProvider) ?? '';
  try {
    final ids = await svc.deleteSessionCascade(s, uid: uid, linkedPoll: poll);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(
      content: Text(t('movedToTrash', {'name': trashLabelSession(s)})),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 8),
      action: SnackBarAction(
        label: t('undo'),
        onPressed: () async {
          try {
            await svc.undo(ids);
          } catch (e) {
            messenger.showSnackBar(SnackBar(content: Text(billErrorText(e))));
          }
        },
      ),
    ));
    return true;
  } catch (e) {
    if (context.mounted) billToast(context, billErrorText(e));
    return false;
  }
}

/// js markPaymentOne / setTransferSettled: confirm ONE payment as paid (or received). Unmarking asks too.
Future<void> settleFlow(
  BuildContext context,
  WidgetRef ref, {
  required SessionDoc session,
  required String key,
  required bool value,
  String? title,
  String? big,
  String? body,
  String? yes,
}) async {
  final svc = ref.read(billServiceProvider);
  final roundTo = ref.read(groupMoneyProvider).roundTo;
  if (title != null || !value) {
    final ok = await showConfirmSheet(
      context,
      title: title ?? t('confirmUnmark'),
      big: big,
      body: body,
      yes: yes ?? t('unpaid'),
      danger: !value,
    );
    if (!ok || !context.mounted) return;
  }
  try {
    await svc.settleTransfers(session.id, [key], value, roundTo: roundTo);
    if (context.mounted) billToast(context, value ? '${t('paid')} ✔' : t('unpaid'));
  } catch (e) {
    if (context.mounted) billToast(context, billErrorText(e));
  }
}

/// Short summary line of a session: "Court • 18:00 (2h) • 12 cocks"
String sessionWhereLine(SessionDoc s) {
  final cocks = sessionCocks(s);
  return [
    s.courtName,
    s.time + (s.duration > 0 ? ' (${fmtHours(s.duration)})' : ''),
    if (cocks > 0) '$cocks ${t('cocks')}',
  ].where((x) => x.isNotEmpty).join(' • ');
}

/// js sessionPlayersGate with the in-app sheet: what to save when the players of [s] become [newPlayers].
/// A running tournament and a count change asks: cancel the tournament, or keep the old player list.
/// Returns null when the user closed the sheet without choosing (nothing is saved).
Future<({List<String> players, PlayersEx? ex})?> resolvePlayers(BuildContext context, WidgetRef ref, SessionDoc s, List<String> newPlayers) async {
  final d = decidePlayers(s, newPlayers, ref.read(tournamentPortProvider));
  if (!d.ask) return (players: d.players, ex: d.ex);
  final cancel = await showConfirmSheet(context, title: t('tourPlayersTitle'), body: t('tourPlayersBody'), yes: t('tourCancelYes'), no: t('tourPlayersKeep'), danger: true);
  if (cancel) return (players: newPlayers, ex: const PlayersEx(cancelTournament: true));
  return (players: [...s.players], ex: null);
}
