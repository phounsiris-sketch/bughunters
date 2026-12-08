import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../_contracts.dart';
import '../actions.dart';
import '../logic/home_logic.dart';
import '../logic/poll_util.dart';
import '../state/providers.dart';
import '../widgets/rh_widgets.dart';
import 'home_screen.dart';

/// js games.js: one list for votes and sessions. A vote that is still open and a session (playing, to pay, done) are the
/// same kind of card with a Plan, Play, Pay, Done bar. Filters: upcoming | past | all.
class GamesScreen extends ConsumerWidget {
  const GamesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final me = ref.watch(currentUidProvider) ?? '';
    final filter = ref.watch(gamesFilterProvider);
    final cur = ref.watch(currencyProvider);
    final nowMs = ref.read(nowFnProvider)();
    ref.watch(minuteTickProvider);
    final items = gameItems(ref.watch(currentPollsProvider), ref.watch(currentSessionsProvider), nowMs, roundTo: cur.roundTo);
    final shown = gamesShown(items, filter);
    final tabs = [('upcoming', 'gamesUpcoming'), ('past', 'gamesPast'), ('all', 'gamesAll')];
    return ListView(
      key: PageStorageKey('games-$filter'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(children: [GsIcon('sessions', color: k.text), const SizedBox(width: 8), Text(context.t('navGames'), style: TextStyle(color: k.text, fontSize: 22, fontWeight: FontWeight.w800))])),
        SegChips<String>(value: filter, options: [for (final x in tabs) (x.$1, context.t(x.$2))], onChanged: (f) => ref.read(gamesFilterProvider.notifier).set(f)),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: OutlinedButton.icon(key: const ValueKey('allVotes'), onPressed: () => context.go('/polls'), icon: GsIcon('vote', size: 16), label: Text(context.t('gamesAllVotes'), maxLines: 1, overflow: TextOverflow.ellipsis))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton.icon(key: const ValueKey('allSessions'), onPressed: () => context.go('/sessions'), icon: GsIcon('sessions', size: 16), label: Text(context.t('gamesAllSessions'), maxLines: 1, overflow: TextOverflow.ellipsis))),
        ]),
        const SizedBox(height: 12),
        if (shown.isEmpty)
          RhCard(
            key: const ValueKey('gamesNone'),
            child: EmptyBox(context.t('gamesNone'), icon: 'sessions', action: FilledButton.icon(onPressed: () => showCreateSheet(context, ref), icon: const Icon(Icons.add, size: 16), label: Text(context.t('homeCreate')))),
          )
        else
          for (final it in shown) GameCard(it: it, me: me, symbol: cur.symbol, roundTo: cur.roundTo),
      ],
    );
  }
}

class GameCard extends ConsumerWidget {
  const GameCard({super.key, required this.it, required this.me, required this.symbol, required this.roundTo});
  final GameItem it;
  final String me;
  final String symbol;
  final int roundTo;

  /// js _gameCanMore
  bool _canMore(WidgetRef ref) {
    bool can(String p) => ref.read(canProvider(p));
    final mine = (it.kind == 'poll' ? it.poll!.createdBy : it.session!.createdBy) == me;
    if (it.kind == 'poll') return can('createPoll') || mine;
    return can('editSession') || can('editBill') || mine;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final step = it.step;
    final pillColor = [k.stUpcoming, k.stSettled, k.stCosts, k.stSettled][step];
    final pillText = [context.t('homeVote'), context.t('pillPlaying'), context.t('pillToPay'), context.t('pillDone')][step];
    Widget stat(IconData ic, String v, {Color? c}) => Padding(padding: const EdgeInsets.only(right: 12), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(ic, size: 16, color: c ?? k.textMuted), const SizedBox(width: 4), Text(v, style: TextStyle(color: c ?? k.textSecondary, fontSize: 13))]));
    var stats = <Widget>[], people = <Widget>[];
    String cta;
    VoidCallback go;
    if (it.kind == 'poll') {
      final np = NormPoll.of(it.poll!);
      final inUids = np.uidsFor(0), all = np.responses.length;
      final need = it.poll!.raw['minPlayers'] is num ? (it.poll!.raw['minPlayers'] as num).toInt() : 0;
      final mine = np.responses.containsKey(me);
      stats = [stat(rhIcon('vote'), '${inUids.length}/${need > 0 ? need : '–'}'), stat(rhIcon('clock'), it.time.isEmpty ? '–' : it.time)];
      people = [VoteBar(inN: inUids.length, outN: (all - inUids.length).clamp(0, all), need: need), const SizedBox(height: 8), PeopleRow(inUids, size: 22)];
      cta = mine ? context.t('gcOpen') : context.t('homeVoteNow');
      go = () => context.go('/polls');
    } else {
      final pl = it.session!.players;
      final owe = step == 2 ? myOweOn(it.session!, me, roundTo: roundTo) : 0.0;
      stats = [stat(rhIcon('users'), '${pl.length}'), stat(rhIcon('clock'), it.time.isEmpty ? '–' : it.time), if (owe > 0) stat(rhIcon('wallet'), '${fmtShortNum(owe)} $symbol', c: k.orange)];
      people = [PeopleRow(pl, size: 22)];
      cta = step == 1 ? context.t('homeAddScore') : step == 2 && owe > 0 ? context.t('homePay') : context.t('gcOpen');
      go = () => context.go(Routes.sessionPath(it.id));
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Stack(children: [
        Material(
          color: k.card,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            key: ValueKey('gameCard-${it.id}'),
            borderRadius: BorderRadius.circular(16),
            onTap: go,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: k.border)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CalPage(it.date, width: 58),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(it.court.isEmpty ? '–' : it.court, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: k.text, fontSize: 16, fontWeight: FontWeight.w800)), const SizedBox(height: 6), Wrap(children: stats)])),
                  Padding(padding: const EdgeInsets.only(right: 28), child: Pill(pillText, color: pillColor)),
                ]),
                const SizedBox(height: 10),
                Row(key: ValueKey('gseg-${it.id}'), children: [for (var i = 0; i < 4; i++) Expanded(child: Container(height: 4, margin: const EdgeInsets.only(right: 4), decoration: BoxDecoration(color: i <= step ? k.accent : k.chipBg, borderRadius: BorderRadius.circular(2))))]),
                const SizedBox(height: 10),
                ...people,
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerRight, child: Text('$cta ›', style: TextStyle(color: k.accent, fontWeight: FontWeight.w700))),
              ]),
            ),
          ),
        ),
        if (_canMore(ref))
          Positioned(
            top: 4,
            right: 4,
            child: IconButton(
              key: ValueKey('gcMore-${it.id}'),
              tooltip: context.t('cmMore'),
              icon: const Icon(Icons.more_horiz),
              onPressed: () => openCardMenu(context, ref, it),
            ),
          ),
      ]),
    );
  }
}

/// js openCardMenu: Edit / Bill / Delete, only what the viewer may do
Future<void> openCardMenu(BuildContext context, WidgetRef ref, GameItem it) {
  final acts = ref.read(gameCardActionsProvider);
  final me = ref.read(currentUidProvider) ?? '';
  bool can(String p) => ref.read(canProvider(p));
  final entries = <({String key, String label, IconData icon, bool danger, VoidCallback run})>[];
  if (it.kind == 'poll') {
    final mine = it.poll!.createdBy == me;
    if (!(can('createPoll') || mine)) return Future.value();
    entries.add((key: 'editVote', label: context.t('cmEditVote'), icon: Icons.edit_outlined, danger: false, run: () => acts.editPoll(context, ref, it.id)));
    entries.add((key: 'deleteVote', label: context.t('cmDeleteVote'), icon: Icons.delete_outline, danger: true, run: () => acts.deletePoll(context, ref, it.id)));
  } else {
    final s = it.session!, mine = s.createdBy == me;
    if (can('editSession') || mine) entries.add((key: 'editDetails', label: context.t('cmEditDetails'), icon: Icons.edit_outlined, danger: false, run: () => acts.editDetails(context, ref, it.id)));
    if (can('editBill') || mine) entries.add((key: 'bill', label: context.t('cmBill'), icon: Icons.receipt_long_outlined, danger: false, run: () => acts.openBill(context, ref, it.id)));
    if (can('editSession') || mine) entries.add((key: 'deleteSession', label: context.t('cmDeleteSession'), icon: Icons.delete_outline, danger: true, run: () => acts.deleteSession(context, ref, it.id)));
  }
  if (entries.isEmpty) return Future.value();
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: AppTokens.of(context).surface,
    builder: (ctx) {
      final k = AppTokens.of(ctx);
      return SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final e in entries)
            ListTile(
              key: ValueKey('cm-${e.key}'),
              leading: Icon(e.icon, color: e.danger ? k.red : k.text),
              title: Text(e.label, style: TextStyle(color: e.danger ? k.red : k.text, fontWeight: FontWeight.w600)),
              onTap: () {
                Navigator.of(ctx).pop();
                e.run();
              },
            ),
        ]),
      );
    },
  );
}
