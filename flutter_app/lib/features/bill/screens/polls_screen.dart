// Polls list (web page-polls, js renderPolls / _renderPollCard): vote, confirm to a session, edit, cancel, delete.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

import '../_contracts.dart';
import '../logic/format.dart';
import '../logic/poll_logic.dart';
import '../logic/session_logic.dart';
import '../state/bill_providers.dart';
import '../state/poll_flows.dart';
import '../widgets/common.dart';

class PollsScreen extends ConsumerStatefulWidget {
  const PollsScreen({super.key});
  @override
  ConsumerState<PollsScreen> createState() => _State();
}

class _State extends ConsumerState<PollsScreen> {
  /// active | history
  String view = 'active';
  String status = '';
  String month = '';

  @override
  Widget build(BuildContext context) {
    final gid = ref.watch(currentGroupIdProvider);
    final async = ref.watch(pollsProvider);
    // The + button is drawn by the app shell (P5); PollAutoConfirmer wraps the shell once (lib/app_wiring.dart).
    return Scaffold(
      body: gid == null
          ? StateMessage(icon: 'users', text: billText('fl_bill_noGroup'))
          : asyncBody<List<PollDoc>>(async, (all) => _list(context, all), onRetry: () => ref.invalidate(groupPollsProvider(gid))),
    );
  }

  Widget _list(BuildContext context, List<PollDoc> polls) {
    final today = todayIso();
    final archived = [for (final p in polls) if (isPollArchived(p, today)) p];
    final active = [for (final p in polls) if (!isPollArchived(p, today)) p];
    final inView = view == 'history' ? archived : active;
    final months = monthsOf<PollDoc>(inView, (p) => normalizePoll(p).date);
    final monthSel = months.contains(month) ? month : '';
    final showing = [
      for (final p in inView)
        if ((status.isEmpty || pollStatusKey(p) == status) && (monthSel.isEmpty || normalizePoll(p).date.startsWith(monthSel))) p,
    ]..sort(byLatestPolls);
    return ListView(padding: const EdgeInsets.fromLTRB(Gs.s4, Gs.s3, Gs.s4, 96), children: [
      BillCrumb([(t('navGames'), () => context.go(Routes.gamesPath()))], t('navPolls')),
      SessionTabs<String>(
        options: [('active', '${t('activePolls')} (${active.length})', 'check'), ('history', '${t('history')} (${archived.length})', 'history')],
        value: view,
        onChanged: (v) => setState(() {
          view = v;
          month = '';
        }),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: Gs.s3),
        child: Row(children: [
          Expanded(
            child: PillSelect(
              fieldKey: ValueKey('pollStatus_$status'),
              value: status,
              items: {'': t('allStatuses'), 'draft': t('pollDraft'), 'confirmed': t('confirmed'), 'cancelled': t('cancelled')},
              onChanged: (v) => setState(() => status = v),
            ),
          ),
          const SizedBox(width: Gs.s2),
          Expanded(
            child: PillSelect(
              fieldKey: ValueKey('pollMonth_$monthSel'),
              value: monthSel,
              items: {'': t('allDates'), for (final m in months) m: monthYear(int.parse(m.substring(0, 4)), int.parse(m.substring(5, 7)) - 1)},
              onChanged: (v) => setState(() => month = v),
            ),
          ),
        ]),
      ),
      if (showing.isEmpty)
        StateMessage(
          icon: 'vote',
          text: inView.isNotEmpty ? t('noMatch') : (view == 'history' ? t('noHistory') : '${t('noPolls')}\n${t('createFirstPoll')}'),
          action: view == 'active' && inView.isEmpty ? GsButton(label: '+ ${t('createPoll')}', expand: false, onPressed: () => context.push('/poll-create')) : null,
        )
      else
        for (final p in showing) PollCard(key: ValueKey('poll_${p.id}'), poll: p),
    ]);
  }
}

/// Confirms due polls on the organiser's device, now and every minute while the app is open (js _autoConfirmPolls).
/// Wrap the app shell (or any screen that lists polls) with it. Foreground only: no background work.
class PollAutoConfirmer extends ConsumerStatefulWidget {
  const PollAutoConfirmer({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<PollAutoConfirmer> createState() => _AutoState();
}

class _AutoState extends ConsumerState<PollAutoConfirmer> {
  Timer? _timer;
  final Set<String> _tried = {};

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _tick());
    WidgetsBinding.instance.addPostFrameCallback((_) => _tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _tick() async {
    if (!mounted) return;
    final polls = ref.read(pollsProvider).value;
    final actor = ref.read(actorProvider);
    if (polls == null || actor.uid == null) return;
    final due = pollsDueForAutoConfirm(
      polls,
      nowMs: DateTime.now().millisecondsSinceEpoch,
      today: todayIso(),
      groupMin: minPlayersOf(ref.read(currentGroupProvider)),
      canManage: actor.canManagePoll,
      tried: _tried,
    );
    for (final p in due) {
      _tried.add(p.id);
      try {
        await confirmPollNow(ref, p.id);
      } catch (_) {
        _tried.remove(p.id); // a failed try is retried on the next tick
      }
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// One poll card (js _renderPollCard)
class PollCard extends ConsumerWidget {
  const PollCard({super.key, required this.poll});
  final PollDoc poll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final p = poll;
    final np = normalizePoll(p);
    final actor = ref.watch(actorProvider);
    final group = ref.watch(currentGroupProvider);
    final me = ref.watch(currentUidProvider);
    final isOpen = isPollOpenStatus(p);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final isVotable = isOpen && pollVotingOpen(p, nowMs);
    final closesAt = pollClosesAt(p);
    final isCreator = actor.canManagePoll(p);
    final minPlayers = pollMinPlayers(p, minPlayersOf(group));
    final myAnswer = me != null && np.responses.containsKey(me) ? np.responses[me]! : -1;
    final joined = np.uidsFor(0);
    final enough = joined.length >= minPlayers;
    final inN = joined.length;
    final outN = (np.responses.length - inN).clamp(0, 1 << 30);
    final kind = p.status == 'confirmed' ? (bg: k.stSettled, fg: k.stSettledText) : (p.status == 'cancelled' ? (bg: k.stUnpaid, fg: k.stUnpaidText) : (bg: k.stUpcoming, fg: k.stUpcomingText));
    final statusLabel = p.status == 'confirmed' ? t('confirmed') : (p.status == 'cancelled' ? t('cancelled') : t('pollDraft'));
    final flows = PollFlows(context, ref);
    final users = ref.watch(usersByIdProvider);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: Gs.s3),
      padding: const EdgeInsets.all(Gs.s4),
      decoration: BoxDecoration(gradient: k.pollCardBg, borderRadius: BorderRadius.circular(Gs.rLg), border: Border.all(color: k.pollCardBorder, width: Gs.bw), boxShadow: k.cardShadow),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(fmtDate(np.date), style: TextStyle(fontSize: Gs.tMd, fontWeight: FontWeight.w700, color: k.text)),
              if (np.courtName.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(np.courtName, style: TextStyle(fontSize: Gs.tSm, color: k.textMuted))),
              const SizedBox(height: Gs.s2),
              Row(children: [
                IconPlate('clock', size: 30, color: k.red),
                const SizedBox(width: 8),
                Flexible(child: Text('${np.time}${np.duration > 0 ? ' (${fmtHours(np.duration)})' : ''}', style: TextStyle(fontSize: Gs.tMd, fontWeight: FontWeight.w600, color: k.accentText(Theme.of(context).brightness)))),
                const SizedBox(width: Gs.s4),
                const IconPlate('users', size: 30),
                const SizedBox(width: 8),
                Text('$inN/$minPlayers', style: TextStyle(fontSize: Gs.tMd, fontWeight: FontWeight.w600, color: k.accentText(Theme.of(context).brightness))),
              ]),
            ]),
          ),
          const SizedBox(width: Gs.s2),
          StatusPill(statusLabel, kind.bg, textColor: kind.fg, soft: true),
        ]),
        const SizedBox(height: Gs.s3),
        Row(children: [
          Expanded(child: Row(children: [Text('${t('createdBy')} ', style: TextStyle(color: k.textMuted, fontSize: Gs.tMd - 1)), Flexible(child: PersonChip(p.createdBy, size: 24))])),
          if (isCreator) ...[
            KeyedSubtree(key: ValueKey('editPoll_${p.id}'), child: RoundIconButton(icon: 'pen', tooltip: t('editPoll'), onTap: () => flows.edit(p))),
            const SizedBox(width: Gs.s2),
            KeyedSubtree(key: ValueKey('deletePoll_${p.id}'), child: RoundIconButton(icon: 'trash', danger: true, tooltip: t('deletePoll'), onTap: () => flows.delete(p, unconfirm: false))),
          ],
        ]),
        if (p.raw['mode'] != null || (p.note ?? '').isNotEmpty) ...[
          if (p.raw['mode'] != null)
            Padding(padding: const EdgeInsets.only(top: Gs.s2), child: Wrap(spacing: 6, children: [_Tag(t('mode_${p.mode.wire}')), if (p.raw['gameType'] != null) _Tag(t('gameType_${p.gameType.wire}'))])),
          if ((p.note ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(p.note!, style: TextStyle(color: k.text, fontSize: Gs.tSm))),
        ],
        const SizedBox(height: Gs.s3),
        _VoteBar(inN: inN, outN: outN, need: enough ? 0 : minPlayers),
        if (isOpen && closesAt != 0)
          Padding(
            padding: const EdgeInsets.only(top: Gs.s2),
            child: Row(children: [
              GsIcon(isVotable ? 'clock' : 'lock', size: 14, color: isVotable && closesAt - nowMs < 3 * 3600000 ? k.orange : k.textMuted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  key: ValueKey('deadline_${p.id}'),
                  isVotable
                      ? t('votingClosesIn', {'left': fmtTimeLeft(closesAt - nowMs), 'when': fmtCloseTime(closesAt)})
                      : (isCreator ? t('votingClosedCreator') : t('votingClosedWait', {'name': plainUserName(users[p.createdBy])})),
                  style: TextStyle(fontSize: Gs.tXs, color: k.textMuted),
                ),
              ),
            ]),
          ),
        // ---- answers
        if (isVotable) ...[
          if (myAnswer < 0) Padding(padding: const EdgeInsets.only(top: Gs.s2), child: Text(t('voteTapHint'), style: TextStyle(fontSize: Gs.tSm, color: k.accentText(Theme.of(context).brightness)))),
          const SizedBox(height: Gs.s2),
          Row(children: [
            for (var i = 0; i < np.answers.length; i++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: i < np.answers.length - 1 ? Gs.s2 : 0),
                  child: _AnswerButton(
                    key: ValueKey('answer_${p.id}_$i'),
                    label: answerLabel(np.answers[i]),
                    count: '${np.uidsFor(i).length}${i == 0 ? '/$minPlayers' : ''}',
                    on: myAnswer == i,
                    first: i == 0,
                    onTap: () => flows.vote(p, i),
                  ),
                ),
              ),
          ]),
          Theme(data: Theme.of(context).copyWith(dividerColor: Colors.transparent), child: ExpansionTile(tilePadding: EdgeInsets.zero, trailing: Transform.rotate(angle: 1.5708, child: GsIcon('chevron', size: 16, color: k.textMuted)), title: Text(t('pollWho'), style: TextStyle(fontSize: Gs.tSm, color: k.textSecondary)), children: [_WhoList(np: np, minPlayers: minPlayers)])),
        ] else
          Padding(padding: const EdgeInsets.only(top: Gs.s2), child: _WhoList(np: np, minPlayers: minPlayers)),
        // ---- confirm
        if (isOpen && isCreator && enough)
          Padding(
            padding: const EdgeInsets.only(top: Gs.s3),
            child: KeyedSubtree(key: ValueKey('confirmPlan_${p.id}'), child: GsButton(icon: 'check', label: '${t('confirmPlan')} (${joined.length} ${t('playersWord')})', onPressed: () => flows.askConfirm(p))),
          )
        else if (isOpen && isCreator)
          Padding(padding: const EdgeInsets.only(top: Gs.s2), child: Text(t('needMinPlayers', {'n': minPlayers}), style: TextStyle(fontSize: Gs.tMd - 1, color: k.textMuted))),
        if (p.status == 'confirmed' && (p.sessionId ?? '').isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: Gs.s3), child: KeyedSubtree(key: ValueKey('openSession_${p.id}'), child: GsButton(kind: GsButtonKind.secondary, label: '${t('openSession')} →', onPressed: () => context.push(Routes.sessionPath(p.sessionId!))))),
        // ---- manage
        if (isCreator && (isOpen || p.status == 'confirmed'))
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: ValueKey('manage_${p.id}'),
              tilePadding: const EdgeInsets.symmetric(horizontal: 8),
              childrenPadding: EdgeInsets.zero,
              trailing: Transform.rotate(angle: 1.5708, child: GsIcon('chevron', size: 16, color: k.textMuted)),
              title: Row(children: [GsIcon('settings', size: 18, color: k.textSecondary), const SizedBox(width: 10), Text(t('pollManage'), style: TextStyle(fontSize: Gs.tMd, fontWeight: FontWeight.w600, color: k.textSecondary))]),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(spacing: Gs.s2, runSpacing: Gs.s2, children: [
                    if (isOpen) KeyedSubtree(key: ValueKey('voteOthers_${p.id}'), child: GsButton(kind: GsButtonKind.secondary, expand: false, label: '+ ${t('addVotesForOthers')}', onPressed: () => flows.voteForOthers(p))),
                    if (p.status == 'confirmed') KeyedSubtree(key: ValueKey('unconfirm_${p.id}'), child: GsButton(kind: GsButtonKind.secondary, expand: false, label: t('unconfirmPoll'), onPressed: () => flows.delete(p, unconfirm: true))),
                    if (isOpen) KeyedSubtree(key: ValueKey('cancelPoll_${p.id}'), child: GsButton(kind: GsButtonKind.danger, expand: false, label: t('cancelPoll'), onPressed: () => flows.cancel(p))),
                  ]),
                ),
              ],
            ),
          ),
      ]),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rPill), border: Border.all(color: k.border, width: Gs.bw)), child: Text(text, style: TextStyle(fontSize: Gs.tSm, color: k.textSecondary)));
  }
}

/// In (green), out (red), still needed (grey): one 12 px bar (js voteBarHtml, css `.vote-bar`)
class _VoteBar extends StatelessWidget {
  const _VoteBar({required this.inN, required this.outN, required this.need});
  final int inN;
  final int outN;
  final int need;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final b = Theme.of(context).brightness;
    final total = inN + outN;
    return Column(children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(Gs.rPill),
        child: SizedBox(
          height: 12,
          child: Row(children: [
            if (inN > 0) Expanded(flex: inN, child: Container(color: k.stSettled)),
            if (outN > 0) Expanded(flex: outN, child: Container(color: k.stUnpaid)),
            if (total == 0) Expanded(child: Container(color: k.chipBg)),
          ]),
        ),
      ),
      const SizedBox(height: Gs.s2),
      Row(children: [
        IconPlate('check', size: 28, color: k.stSettled),
        const SizedBox(width: 10),
        Text('$inN', style: TextStyle(color: k.stSettledText, fontWeight: FontWeight.w700, fontSize: Gs.tMd)),
        if (outN > 0) ...[const SizedBox(width: Gs.s4), IconPlate('close', size: 28, color: k.stUnpaid), const SizedBox(width: 10), Text('$outN', style: TextStyle(color: k.dangerText(b), fontWeight: FontWeight.w700, fontSize: Gs.tMd))],
        const Spacer(),
        if (need > 0) Text(t('pollNeed', {'n': need}), style: TextStyle(fontSize: Gs.tMd - 1, color: k.textMuted)),
      ]),
    ]);
  }
}

class _AnswerButton extends StatelessWidget {
  const _AnswerButton({super.key, required this.label, required this.count, required this.on, required this.first, required this.onTap});
  final String label;
  final String count;
  final bool on;
  final bool first;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final color = first ? k.stSettled : k.stUnpaid;
    return GsPressable(
      onTap: onTap,
      child: Semantics(
        selected: on,
        button: true,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(color: on ? color : k.pollOptionBg, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: on ? color : k.border, width: Gs.bwStrong)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (on) const GsIcon('check', size: 16, color: Colors.white),
            if (on) const SizedBox(width: 4),
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: on ? Colors.white : k.text))),
            const SizedBox(width: 6),
            Text(count, style: TextStyle(fontSize: Gs.tSm, color: on ? Colors.white70 : k.textMuted)),
          ]),
        ),
      ),
    );
  }
}

/// Who answered what, with the "for X" note (js poll-who-row, _pollForNotes)
class _WhoList extends ConsumerWidget {
  const _WhoList({required this.np, required this.minPlayers});
  final NormPoll np;
  final int minPlayers;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final users = ref.watch(usersByIdProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < np.answers.length; i++)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: Gs.s3),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: k.border, width: Gs.bw))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(answerLabel(np.answers[i]), style: TextStyle(fontSize: Gs.tMd + 1, fontWeight: FontWeight.w700, color: k.text)),
            Text('${np.uidsFor(i).length}${i == 0 ? '/$minPlayers' : ''}', style: TextStyle(fontSize: Gs.tMd, color: k.textMuted)),
            if (np.uidsFor(i).isNotEmpty) ...[
              const SizedBox(height: Gs.s2),
              Wrap(spacing: Gs.s3, runSpacing: Gs.s2, children: [for (final u in np.uidsFor(i)) PersonChip(u, size: 24)]),
              for (final u in np.uidsFor(i))
                if (np.responseFor[u] != null && np.responseFor[u] != u)
                  Text('${plainUserName(users[u])} ${t('pollForTag', {'name': plainUserName(users[np.responseFor[u]])})}', style: TextStyle(fontSize: Gs.tSm, color: k.textMuted)),
            ],
          ]),
        ),
    ]);
  }
}
