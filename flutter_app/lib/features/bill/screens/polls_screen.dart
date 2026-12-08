// Polls list (web page-polls, js renderPolls / _renderPollCard): vote, confirm to a session, edit, cancel, delete.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/core.dart';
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
    return PollAutoConfirmer(
      child: Scaffold(
        appBar: AppBar(title: Text(t('navPolls'))),
        floatingActionButton: gid == null ? null : FloatingActionButton.extended(key: const ValueKey('newPollFab'), onPressed: () => context.push('/poll-create'), icon: const Icon(Icons.add), label: Text(t('createPoll'))),
        body: gid == null
            ? StateMessage(icon: Icons.group_outlined, text: billText('fl_bill_noGroup'))
            : asyncBody<List<PollDoc>>(async, (all) => _list(context, all), onRetry: () => ref.invalidate(groupPollsProvider(gid))),
      ),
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
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), children: [
      SegRow<String>(options: [('active', '${t('activePolls')} (${active.length})'), ('history', '${t('history')} (${archived.length})')], value: view, onChanged: (v) => setState(() {
            view = v;
            month = '';
          })),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: DropdownButtonFormField<String>(
            key: ValueKey('pollStatus_$status'),
            isExpanded: true,
            initialValue: status,
            decoration: const InputDecoration(isDense: true),
            items: [
              DropdownMenuItem(value: '', child: Text(t('allStatuses'))),
              DropdownMenuItem(value: 'draft', child: Text(t('pollDraft'))),
              DropdownMenuItem(value: 'confirmed', child: Text(t('confirmed'))),
              DropdownMenuItem(value: 'cancelled', child: Text(t('cancelled'))),
            ],
            onChanged: (v) => setState(() => status = v ?? ''),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: DropdownButtonFormField<String>(
            key: ValueKey('pollMonth_$monthSel'),
            isExpanded: true,
            initialValue: monthSel,
            decoration: const InputDecoration(isDense: true),
            items: [
              DropdownMenuItem(value: '', child: Text(t('allDates'))),
              for (final m in months) DropdownMenuItem(value: m, child: Text(monthYear(int.parse(m.substring(0, 4)), int.parse(m.substring(5, 7)) - 1))),
            ],
            onChanged: (v) => setState(() => month = v ?? ''),
          ),
        ),
      ]),
      const SizedBox(height: 12),
      if (showing.isEmpty)
        StateMessage(
          icon: Icons.how_to_vote_outlined,
          text: inView.isNotEmpty ? t('noMatch') : (view == 'history' ? t('noHistory') : '${t('noPolls')}\n${t('createFirstPoll')}'),
          action: view == 'active' && inView.isEmpty ? FilledButton(onPressed: () => context.push('/poll-create'), child: Text('+ ${t('createPoll')}')) : null,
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
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(Gs.s4),
      decoration: BoxDecoration(gradient: k.pollCardBg, borderRadius: BorderRadius.circular(Gs.rLg), border: Border.all(color: k.pollCardBorder), boxShadow: k.cardShadow),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          DateTile(np.date),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(np.courtName, style: TextStyle(fontWeight: FontWeight.w700, color: k.text)),
              const SizedBox(height: 4),
              Wrap(spacing: 12, children: [
                IconStat(Icons.schedule, '${np.time}${np.duration > 0 ? ' (${fmtHours(np.duration)})' : ''}'),
                IconStat(Icons.people_outline, '$inN/$minPlayers'),
              ]),
            ]),
          ),
          StatusPill(statusLabel, kind.bg, textColor: kind.fg),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: Row(children: [Text('${t('createdBy')} ', style: TextStyle(color: k.textMuted, fontSize: Gs.tXs)), Flexible(child: PersonChip(p.createdBy, size: 22))])),
          if (isCreator) ...[
            IconButton(key: ValueKey('editPoll_${p.id}'), tooltip: t('editPoll'), icon: const Icon(Icons.edit_outlined, size: 18), onPressed: () => flows.edit(p)),
            IconButton(key: ValueKey('deletePoll_${p.id}'), tooltip: t('deletePoll'), icon: Icon(Icons.delete_outline, size: 18, color: k.red), onPressed: () => flows.delete(p, unconfirm: false)),
          ],
        ]),
        if (p.raw['mode'] != null || (p.note ?? '').isNotEmpty) ...[
          if (p.raw['mode'] != null)
            Padding(padding: const EdgeInsets.only(top: 4), child: Wrap(spacing: 6, children: [_Tag(t('mode_${p.mode.wire}')), if (p.raw['gameType'] != null) _Tag(t('gameType_${p.gameType.wire}'))])),
          if ((p.note ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(p.note!, style: TextStyle(color: k.text, fontSize: Gs.tSm))),
        ],
        const SizedBox(height: 10),
        _VoteBar(inN: inN, outN: outN, need: enough ? 0 : minPlayers),
        if (isOpen && closesAt != 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              Icon(isVotable ? Icons.schedule : Icons.lock_outline, size: 14, color: isVotable && closesAt - nowMs < 3 * 3600000 ? k.orange : k.textMuted),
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
          if (myAnswer < 0) Padding(padding: const EdgeInsets.only(top: 8), child: Text(t('voteTapHint'), style: TextStyle(fontSize: Gs.tXs, color: k.accent))),
          const SizedBox(height: 8),
          Row(children: [
            for (var i = 0; i < np.answers.length; i++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: i < np.answers.length - 1 ? 8 : 0),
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
          Theme(data: Theme.of(context).copyWith(dividerColor: Colors.transparent), child: ExpansionTile(tilePadding: EdgeInsets.zero, title: Text(t('pollWho'), style: TextStyle(fontSize: Gs.tSm, color: k.textSecondary)), children: [_WhoList(np: np, minPlayers: minPlayers)])),
        ] else
          Padding(padding: const EdgeInsets.only(top: 8), child: _WhoList(np: np, minPlayers: minPlayers)),
        // ---- confirm
        if (isOpen && isCreator && enough)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: FilledButton.icon(key: ValueKey('confirmPlan_${p.id}'), onPressed: () => flows.askConfirm(p), icon: const Icon(Icons.check, size: 16), label: Text('${t('confirmPlan')} (${joined.length} ${t('playersWord')})')),
          )
        else if (isOpen && isCreator)
          Padding(padding: const EdgeInsets.only(top: 8), child: Text(t('needMinPlayers', {'n': minPlayers}), style: TextStyle(fontSize: Gs.tSm, color: k.textMuted))),
        if (p.status == 'confirmed' && (p.sessionId ?? '').isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 10), child: OutlinedButton(key: ValueKey('openSession_${p.id}'), onPressed: () => context.push(Routes.sessionPath(p.sessionId!)), child: Text('${t('openSession')} →'))),
        // ---- manage
        if (isCreator && (isOpen || p.status == 'confirmed'))
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: ValueKey('manage_${p.id}'),
              tilePadding: EdgeInsets.zero,
              title: Row(children: [const Icon(Icons.settings_outlined, size: 14), const SizedBox(width: 6), Text(t('pollManage'), style: TextStyle(fontSize: Gs.tSm, color: k.textSecondary))]),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(spacing: 8, children: [
                    if (isOpen) OutlinedButton(key: ValueKey('voteOthers_${p.id}'), onPressed: () => flows.voteForOthers(p), child: Text('+ ${t('addVotesForOthers')}')),
                    if (p.status == 'confirmed') OutlinedButton(key: ValueKey('unconfirm_${p.id}'), onPressed: () => flows.delete(p, unconfirm: true), child: Text(t('unconfirmPoll'))),
                    if (isOpen) OutlinedButton(key: ValueKey('cancelPoll_${p.id}'), style: OutlinedButton.styleFrom(foregroundColor: k.red), onPressed: () => flows.cancel(p), child: Text(t('cancelPoll'))),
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
    return Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: k.chipBg, borderRadius: BorderRadius.circular(Gs.rPill)), child: Text(text, style: TextStyle(fontSize: Gs.tXs, color: k.textSecondary)));
  }
}

/// In (green), out (red), still needed (grey): one bar (js voteBarHtml)
class _VoteBar extends StatelessWidget {
  const _VoteBar({required this.inN, required this.outN, required this.need});
  final int inN;
  final int outN;
  final int need;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final total = inN + outN;
    return Column(children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 8,
          child: Row(children: [
            if (inN > 0) Expanded(flex: inN, child: Container(color: k.stSettled)),
            if (outN > 0) Expanded(flex: outN, child: Container(color: k.stUnpaid)),
            if (total == 0) Expanded(child: Container(color: k.chipBg)),
          ]),
        ),
      ),
      const SizedBox(height: 4),
      Row(children: [
        Icon(Icons.check, size: 14, color: k.stSettledText),
        Text(' $inN', style: TextStyle(color: k.stSettledText, fontWeight: FontWeight.w700, fontSize: Gs.tSm)),
        if (outN > 0) ...[const SizedBox(width: 10), Icon(Icons.close, size: 14, color: k.stUnpaidText), Text(' $outN', style: TextStyle(color: k.stUnpaidText, fontWeight: FontWeight.w700, fontSize: Gs.tSm))],
        const Spacer(),
        if (need > 0) Text(t('pollNeed', {'n': need}), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)),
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
    return InkWell(
      borderRadius: BorderRadius.circular(Gs.rMd),
      onTap: onTap,
      child: Semantics(
        selected: on,
        button: true,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(color: on ? color : k.pollOptionBg, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: on ? color : k.border)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (on) const Icon(Icons.check, size: 16, color: Colors.white),
            if (on) const SizedBox(width: 4),
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700, color: on ? Colors.white : k.text))),
            const SizedBox(width: 6),
            Text(count, style: TextStyle(fontSize: Gs.tXs, color: on ? Colors.white70 : k.textMuted)),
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
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${answerLabel(np.answers[i])}  ${np.uidsFor(i).length}${i == 0 ? '/$minPlayers' : ''}', style: TextStyle(fontWeight: FontWeight.w700, color: k.text)),
            if (np.uidsFor(i).isNotEmpty) ...[
              const SizedBox(height: 4),
              Wrap(spacing: 4, runSpacing: 4, children: [for (final u in np.uidsFor(i)) BillAvatar(u, size: 22)]),
              for (final u in np.uidsFor(i))
                if (np.responseFor[u] != null && np.responseFor[u] != u)
                  Text('${plainUserName(users[u])} ${t('pollForTag', {'name': plainUserName(users[np.responseFor[u]])})}', style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)),
            ],
          ]),
        ),
    ]);
  }
}
