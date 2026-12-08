// Session detail: header, Plan-Play-Pay-Done tracker, Games | Bill tabs (web page-session-detail, js showSessionDetail).
// The Games tab body is a slot (P3 `SessionGamesTab`), the tournament panel a slot (P4).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import '../_contracts.dart';
import '../logic/format.dart';
import '../logic/perms.dart';
import '../logic/session_logic.dart';
import '../state/bill_providers.dart';
import '../widgets/common.dart';
import 'bill_edit_form.dart';
import 'bill_result_view.dart';
import 'session_details_sheet.dart';

class SessionDetailScreen extends ConsumerStatefulWidget {
  const SessionDetailScreen({super.key, required this.id, this.tab, this.startEditing = false});
  final String id;

  /// bill | games | people (route ?tab=)
  final String? tab;

  /// ?edit=1 opens the cost form straight away (js openSessionBill)
  final bool startEditing;

  @override
  ConsumerState<SessionDetailScreen> createState() => _State();
}

class _State extends ConsumerState<SessionDetailScreen> {
  late String tab = widget.tab == 'bill' ? 'bill' : 'games';
  BillEdit? edit;
  bool _editRequested = false;
  bool _gone = false;

  bool get _hasGames => true;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(sessionDocProvider(widget.id));
    return Scaffold(
      appBar: AppBar(title: async.value == null ? null : Text(fmtDate(async.value!.date))),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => StateMessage(icon: Icons.error_outline, text: billErrorText(e), action: OutlinedButton(onPressed: () => ref.invalidate(sessionDocProvider(widget.id)), child: Text(billText('fl_bill_retry')))),
        data: (s) {
          if (s == null) {
            if (!_gone) {
              _gone = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                billToast(context, t('sessionNotFound'));
                context.canPop() ? context.pop() : context.go('/sessions');
              });
            }
            return const SizedBox.shrink();
          }
          return _body(context, s);
        },
      ),
    );
  }

  Widget _body(BuildContext context, SessionDoc s) {
    final actor = ref.watch(actorProvider);
    final money = ref.watch(groupMoneyProvider);
    final look = ref.watch(courtLookupProvider);
    final group = ref.watch(currentGroupProvider);
    // ?edit=1: open the cost form once, when the editor may
    if (widget.startEditing && !_editRequested && (actor.canEditBill(s) || actor.canEditSessionDetails(s))) {
      _editRequested = true;
      final court = look.find(s.courtId);
      edit = BillEdit.fromSession(
        s,
        courtId: court?.id ?? s.courtId,
        pricePerHour: court != null ? look.price(court) : s.pricePerHour,
        defaultCourtPayer: group?.defaultCourtPayer ?? '',
        defaultShuttlePayer: group?.defaultShuttlePayer ?? '',
      );
      tab = 'bill';
    }
    final step = sessionStep(s, roundTo: money.roundTo);
    final k = AppTokens.of(context);
    final gamesBuilder = ref.watch(sessionGamesTabBuilderProvider);
    final tourBuilder = ref.watch(tournamentPanelBuilderProvider);
    final me = ref.watch(currentUidProvider);
    final owe = myOweOn(s, me, roundTo: money.roundTo);

    return Stack(children: [
      ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 110), children: [
        _Header(session: s),
        BillCard(child: TrackerBar(step)),
        if (_hasGames)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SegRow<String>(
              options: [('games', t('sessionTabGames')), ('bill', t('sessionTabBill'))],
              value: tab,
              onChanged: (v) => setState(() => tab = v),
            ),
          ),
        _DinnerPollCard(session: s),
        if (tab == 'games') ...[
          if (tourBuilder != null) tourBuilder(context, s.id),
          gamesBuilder != null ? gamesBuilder(context, s.id) : StateMessage(icon: Icons.sports_tennis, text: billText('fl_bill_gamesSoon')),
        ] else
          _billTab(context, s, actor),
      ]),
      if (tab != 'games' && edit == null && step == 2 && owe > 0)
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            decoration: BoxDecoration(color: k.surface, border: Border(top: BorderSide(color: k.border))),
            child: SafeArea(top: false, child: FilledButton.icon(key: const ValueKey('payBar'), onPressed: () => context.push('/payments'), icon: const Icon(Icons.account_balance_wallet_outlined), label: Text('${t('homePay')} ${fmtShort(owe, money.symbol)}'))),
          ),
        ),
    ]);
  }

  void _startEdit(SessionDoc s) {
    final look = ref.read(courtLookupProvider);
    final group = ref.read(currentGroupProvider);
    final court = look.find(s.courtId);
    setState(() => edit = BillEdit.fromSession(
          s,
          courtId: court?.id ?? s.courtId,
          pricePerHour: court != null ? look.price(court) : s.pricePerHour,
          defaultCourtPayer: group?.defaultCourtPayer ?? '',
          defaultShuttlePayer: group?.defaultShuttlePayer ?? '',
        ));
  }

  Widget _billTab(BuildContext context, SessionDoc s, Actor actor) {
    if (edit != null) {
      return BillEditForm(
        key: ValueKey('edit_${s.id}'),
        session: s,
        edit: edit!,
        onClose: () => setState(() => edit = null),
        onDeleted: () => context.canPop() ? context.pop() : context.go('/sessions'),
      );
    }
    final isEditor = actor.canEditBill(s) || actor.canEditSessionDetails(s);
    if (!s.calculated) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        BillCard(
          title: '${t('players')} (${s.players.length})',
          icon: Icons.people_outline,
          child: Wrap(spacing: 8, runSpacing: 8, children: [for (final u in s.players) PersonChip(u, onTap: () => context.push(Routes.userPath(u)))]),
        ),
        if (s.status == 'cancelled') BillCard(child: Row(children: [const Icon(Icons.block, size: 16), const SizedBox(width: 8), Text(billText('fl_bill_sessionCancelled'), key: const ValueKey('cancelledBanner'))])),
        if (isEditor)
          Row(children: [
            if (actor.canEditSessionDetails(s)) Expanded(child: OutlinedButton.icon(key: const ValueKey('editSessionBtn'), onPressed: () => showSessionDetailsSheet(context, s), icon: const Icon(Icons.edit_outlined, size: 16), label: Text(t('editSession')))),
            if (actor.canEditSessionDetails(s) && actor.canEditBill(s)) const SizedBox(width: 12),
            if (actor.canEditBill(s)) Expanded(child: FilledButton.icon(key: const ValueKey('enterBillBtn'), onPressed: () => _startEdit(s), icon: const Icon(Icons.receipt_long_outlined, size: 16), label: Text(t('enterBill')))),
          ])
        else
          StateMessage(icon: Icons.receipt_long_outlined, text: t('waitingForBill')),
        if (actor.canEditSessionDetails(s) && s.status != 'cancelled')
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextButton(
              key: const ValueKey('cancelSessionBtn'),
              onPressed: () async {
                final ok = await showConfirmSheet(context, title: billText('fl_bill_cancelSessionAsk'), yes: billText('fl_bill_cancelSession'), danger: true);
                if (!ok || !context.mounted) return;
                try {
                  await ref.read(billServiceProvider).cancelSession(s.id);
                  if (context.mounted) billToast(context, billText('fl_bill_sessionCancelled'));
                } catch (e) {
                  if (context.mounted) billToast(context, billErrorText(e));
                }
              },
              child: Text(billText('fl_bill_cancelSession'), style: TextStyle(color: AppTokens.of(context).red)),
            ),
          ),
      ]);
    }
    return BillResultView(session: s, onEdit: () => _startEdit(s), onDeleted: () => context.canPop() ? context.pop() : context.go('/sessions'));
  }
}

/// Date, where, who made it, courts booked (js _renderSessionHeader)
class _Header extends ConsumerWidget {
  const _Header({required this.session});
  final SessionDoc session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final s = session;
    final users = ref.watch(usersByIdProvider);
    final made = s.createdAtMs;
    final nos = s.courtNos.map((n) => '$n').toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(children: [
        Text(fmtDate(s.date), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: k.text)),
        const SizedBox(height: 2),
        Text(
          '${s.time}${s.duration > 0 ? ' • ${fmtHours(s.duration)}' : ''} • ${s.courtName}${s.courtLocation.isNotEmpty ? ' (${s.courtLocation})' : ''}',
          textAlign: TextAlign.center,
          style: TextStyle(color: k.textSecondary, fontSize: Gs.tSm),
        ),
        if (s.createdBy.isNotEmpty || made != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              t('createdByAt', {'name': s.createdBy.isNotEmpty ? plainUserName(users[s.createdBy]) : '?', 'when': made == null ? '' : _when(made)}),
              style: TextStyle(color: k.textMuted, fontSize: Gs.tXs),
            ),
          ),
        if (nos.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text('${t(nos.length > 1 ? 'courtsWord' : 'courtWord')} ${nos.join(', ')}', style: TextStyle(color: k.textSecondary, fontSize: Gs.tXs))),
      ]),
    );
  }

  String _when(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${fmtDate(todayIso(d))} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }
}

/// "Dinner after?" (js dinnerPollHtml): players answer for themselves around the end of the game
class _DinnerPollCard extends ConsumerWidget {
  const _DinnerPollCard({required this.session});
  final SessionDoc session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = session;
    final me = ref.watch(currentUidProvider);
    if (me == null || !s.players.contains(me)) return const SizedBox.shrink();
    final start = sessionStartMs(s.date, s.time);
    final end = start + (s.duration > 0 ? s.duration : 2) * 3600000;
    final now = DateTime.now().millisecondsSinceEpoch;
    final answers = s.dinnerPoll;
    final open = start > 0 && now >= end - 30 * 60000 && now <= end + 12 * 3600000;
    if (!open && answers.isEmpty) return const SizedBox.shrink();
    final going = dinnerYes(s);
    final mine = answers[me];
    final k = AppTokens.of(context);
    return BillCard(
      title: t('dinnerAfterQ'),
      icon: Icons.restaurant_outlined,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (open)
          SegRow<bool?>(
            options: [(true, t('answerJoin')), (false, t('answerSkip'))],
            value: mine is bool ? mine : null,
            onChanged: (v) async {
              try {
                await ref.read(billServiceProvider).answerDinner(s.id, me, v == true);
              } catch (e) {
                if (context.mounted) billToast(context, billErrorText(e));
              }
            },
          ),
        const SizedBox(height: 8),
        Row(children: [
          for (final u in going) Padding(padding: const EdgeInsets.only(right: 4), child: BillAvatar(u, size: 26)),
          Text(t('dinnerGoingN', {'n': going.length}), style: TextStyle(color: k.textMuted, fontSize: Gs.tXs)),
        ]),
        if (going.isNotEmpty) Text(t('dinnerSplitHint'), style: TextStyle(color: k.textMuted, fontSize: Gs.tXs)),
      ]),
    );
  }
}
