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
      padding: const EdgeInsets.fromLTRB(Gs.s4, 0, Gs.s4, Gs.s5),
      children: [
        PageTitle(icon: 'sessions', text: context.t('navGames')),
        SegChips<String>(tabs: true, value: filter, options: [for (final x in tabs) (x.$1, context.t(x.$2))], onChanged: (f) => ref.read(gamesFilterProvider.notifier).set(f)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: GsButton(key: const ValueKey('allVotes'), kind: GsButtonKind.secondary, icon: 'vote', label: context.t('gamesAllVotes'), onPressed: () => context.go('/polls'))),
          const SizedBox(width: Gs.formGap),
          Expanded(child: GsButton(key: const ValueKey('allSessions'), kind: GsButtonKind.secondary, icon: 'sessions', label: context.t('gamesAllSessions'), onPressed: () => context.go('/sessions'))),
        ]),
        const SizedBox(height: Gs.s3),
        if (shown.isEmpty)
          RhCard(
            key: const ValueKey('gamesNone'),
            child: EmptyBox(context.t('gamesNone'), icon: 'sessions', action: GsButton(expand: false, icon: 'plus', label: context.t('homeCreate'), onPressed: () => showCreateSheet(context, ref))),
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
    final pillTone = [GsPillTone.blue, GsPillTone.green, GsPillTone.orange, GsPillTone.green][step];
    final pillText = [context.t('homeVote'), context.t('pillPlaying'), context.t('pillToPay'), context.t('pillDone')][step];
    final accent = k.accentText(Theme.of(context).brightness);
    Widget stat(String ic, String v, {Color? c}) => Padding(
          padding: const EdgeInsets.only(right: Gs.s3, bottom: 2),
          child: Row(mainAxisSize: MainAxisSize.min, children: [GsIcon.auto(ic, size: 18), const SizedBox(width: Gs.s2), Text(v, style: GsText.body.copyWith(color: c ?? accent, fontWeight: FontWeight.w600))]),
        );
    var stats = <Widget>[], people = <Widget>[];
    String cta;
    VoidCallback go;
    if (it.kind == 'poll') {
      final np = NormPoll.of(it.poll!);
      final inUids = np.uidsFor(0), all = np.responses.length;
      final need = it.poll!.raw['minPlayers'] is num ? (it.poll!.raw['minPlayers'] as num).toInt() : 0;
      final mine = np.responses.containsKey(me);
      stats = [stat('vote', '${inUids.length}/${need > 0 ? need : '–'}'), stat('clock', it.time.isEmpty ? '–' : it.time)];
      people = [VoteBar(inN: inUids.length, outN: (all - inUids.length).clamp(0, all), need: need), const SizedBox(height: Gs.s2), PeopleRow(inUids, size: 24)];
      cta = mine ? context.t('gcOpen') : context.t('homeVoteNow');
      go = () => context.go('/polls');
    } else {
      final pl = it.session!.players;
      final owe = step == 2 ? myOweOn(it.session!, me, roundTo: roundTo) : 0.0;
      stats = [stat('users', '${pl.length}'), stat('clock', it.time.isEmpty ? '–' : it.time), if (owe > 0) stat('wallet', '${fmtShortNum(owe)} $symbol', c: k.orange)];
      people = [PeopleRow(pl, size: 24)];
      cta = step == 1 ? context.t('homeAddScore') : step == 2 && owe > 0 ? context.t('homePay') : context.t('gcOpen');
      go = () => context.go(Routes.sessionPath(it.id));
    }
    return Stack(children: [
      GsCard(
        key: ValueKey('gameCard-${it.id}'),
        onTap: go,
        padding: const EdgeInsets.all(Gs.s3 + 2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CalPage(it.date),
            const SizedBox(width: Gs.s3),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(it.court.isEmpty ? '–' : it.court, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: k.text, fontSize: 20, fontWeight: FontWeight.w700)), const SizedBox(height: Gs.s2), Wrap(children: stats)])),
            Padding(padding: const EdgeInsets.only(right: 28), child: GsPill(pillText, tone: pillTone)),
          ]),
          const SizedBox(height: Gs.s3),
          Row(key: ValueKey('gseg-${it.id}'), children: [for (var i = 0; i < 4; i++) Expanded(child: Container(height: 5, margin: EdgeInsets.only(right: i < 3 ? 8 : 0), decoration: BoxDecoration(color: i <= step ? k.primary : k.border, borderRadius: BorderRadius.circular(3))))]),
          const SizedBox(height: Gs.s3),
          ...people,
          const SizedBox(height: Gs.s2),
          Align(alignment: Alignment.centerRight, child: Text('$cta ›', style: GsText.bodyMedium.copyWith(color: accent, fontWeight: FontWeight.w600))),
        ]),
      ),
      if (_canMore(ref))
        Positioned(
          top: 6,
          right: 8,
          child: GsPressable(
            key: ValueKey('gcMore-${it.id}'),
            semanticLabel: context.t('cmMore'),
            onTap: () => openCardMenu(context, ref, it),
            child: Padding(padding: const EdgeInsets.all(Gs.s2), child: Row(mainAxisSize: MainAxisSize.min, children: [for (var i = 0; i < 3; i++) Container(width: 5, height: 5, margin: const EdgeInsets.symmetric(horizontal: 1.5), decoration: BoxDecoration(shape: BoxShape.circle, color: k.textMuted))])),
          ),
        ),
    ]);
  }
}

/// js openCardMenu: Edit / Bill / Delete, only what the viewer may do
Future<void> openCardMenu(BuildContext context, WidgetRef ref, GameItem it) {
  final acts = ref.read(gameCardActionsProvider);
  final me = ref.read(currentUidProvider) ?? '';
  bool can(String p) => ref.read(canProvider(p));
  final entries = <({String key, String label, String icon, bool danger, VoidCallback run})>[];
  if (it.kind == 'poll') {
    final mine = it.poll!.createdBy == me;
    if (!(can('createPoll') || mine)) return Future.value();
    entries.add((key: 'editVote', label: context.t('cmEditVote'), icon: 'edit', danger: false, run: () => acts.editPoll(context, ref, it.id)));
    entries.add((key: 'deleteVote', label: context.t('cmDeleteVote'), icon: 'trash', danger: true, run: () => acts.deletePoll(context, ref, it.id)));
  } else {
    final s = it.session!, mine = s.createdBy == me;
    if (can('editSession') || mine) entries.add((key: 'editDetails', label: context.t('cmEditDetails'), icon: 'edit', danger: false, run: () => acts.editDetails(context, ref, it.id)));
    if (can('editBill') || mine) entries.add((key: 'bill', label: context.t('cmBill'), icon: 'bill', danger: false, run: () => acts.openBill(context, ref, it.id)));
    if (can('editSession') || mine) entries.add((key: 'deleteSession', label: context.t('cmDeleteSession'), icon: 'trash', danger: true, run: () => acts.deleteSession(context, ref, it.id)));
  }
  if (entries.isEmpty) return Future.value();
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: false,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x80000000),
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (ctx) {
      final k = AppTokens.of(ctx);
      return GsSheet(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final e in entries)
            GsListRow(
              key: ValueKey('cm-${e.key}'),
              plain: true,
              last: e == entries.last,
              leading: GsIcon.auto(e.icon, size: 20, color: e.danger ? k.red : null),
              title: e.label,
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
