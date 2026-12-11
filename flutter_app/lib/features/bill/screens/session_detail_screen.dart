// Session detail: header, Plan-Play-Pay-Done tracker, Games | Bill tabs (web page-session-detail, js showSessionDetail).
// The Games tab body is a slot (P3 `SessionGamesTab`), the tournament panel a slot (P4).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../_contracts.dart';
import '../logic/format.dart';
import '../logic/maps.dart';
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
    // the header bar and the bottom bar are drawn by the app shell
    return Scaffold(
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => StateMessage(icon: 'warning', text: billErrorText(e), action: GsButton(label: billText('fl_bill_retry'), kind: GsButtonKind.secondary, expand: false, onPressed: () => ref.invalidate(sessionDocProvider(widget.id)))),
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
      ListView(padding: const EdgeInsets.fromLTRB(Gs.s4, Gs.s3, Gs.s4, 110), children: [
        BillCrumb([(t('navGames'), () => context.go(Routes.gamesPath())), if (tab == 'games') (fmtDate(s.date), () => context.go('/sessions'))], tab == 'games' ? t('sessionTabGames') : fmtDate(s.date)),
        _Header(session: s),
        BillCard(margin: const EdgeInsets.only(bottom: Gs.s3), child: TrackerBar(step)),
        if (_hasGames)
          SessionTabs(
            options: [('games', t('sessionTabGames'), 'scoreboard'), ('bill', t('sessionTabBill'), 'bill')],
            value: tab,
            onChanged: (v) => setState(() => tab = v),
          ),
        _DinnerPollCard(session: s),
        if (tab == 'games') ...[
          if (tourBuilder != null) tourBuilder(context, s.id),
          gamesBuilder != null ? gamesBuilder(context, s.id) : StateMessage(icon: 'court', text: billText('fl_bill_gamesSoon')),
        ] else
          _billTab(context, s, actor),
      ]),
      if (tab != 'games' && edit == null && step <= 1 && _canAddGames(s, me, actor))
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(Gs.s4, 10, Gs.s4, Gs.s4),
            decoration: BoxDecoration(color: k.surface, border: Border(top: BorderSide(color: k.border, width: Gs.bw))),
            child: SafeArea(
              top: false,
              child: Row(key: const ValueKey('actionBar'), children: [
                Expanded(child: GsButton(key: const ValueKey('barLive'), icon: 'scoreboard', kind: GsButtonKind.secondary, label: t('lsTitle'), onPressed: () => context.push(Routes.livePath(s.id)))),
                const SizedBox(width: Gs.s3),
                Expanded(
                  child: GsButton(
                    key: const ValueKey('barAddScore'),
                    icon: 'add',
                    label: t('addGameScore'),
                    onPressed: () {
                      ref.read(addScoreRequestProvider.notifier).request(s.id);
                      setState(() => tab = 'games');
                    },
                  ),
                ),
              ]),
            ),
          ),
        ),
      if (tab != 'games' && edit == null && step == 2 && owe > 0)
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(Gs.s4, 10, Gs.s4, Gs.s4),
            decoration: BoxDecoration(color: k.surface, border: Border(top: BorderSide(color: k.border, width: Gs.bw))),
            child: SafeArea(top: false, child: KeyedSubtree(key: const ValueKey('payBar'), child: GsButton(icon: 'wallet', label: '${t('homePay')} ${fmtShort(owe, money.symbol)}', onPressed: () => context.push('/payments')))),
          ),
        ),
    ]);
  }

  /// js _canAddGames: a player of the session, or an admin
  bool _canAddGames(SessionDoc s, String? me, Actor actor) => (me != null && s.players.contains(me)) || actor.can('editConfig');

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
          icon: 'users',
          child: Wrap(spacing: Gs.s2, runSpacing: Gs.s2, children: [for (final u in s.players) PersonChip(u, selected: false, onTap: () => context.push(Routes.userPath(u)))]),
        ),
        if (s.status == 'cancelled') BillCard(child: Row(children: [GsIcon('warning', size: 18, color: AppTokens.of(context).red), const SizedBox(width: Gs.s2), Text(billText('fl_bill_sessionCancelled'), key: const ValueKey('cancelledBanner'))])),
        if (isEditor)
          Container(
            padding: const EdgeInsets.all(Gs.s3),
            decoration: BoxDecoration(color: AppTokens.of(context).surface, border: Border(top: BorderSide(color: AppTokens.of(context).border, width: Gs.bw))),
            child: Row(children: [
              if (actor.canEditSessionDetails(s)) Expanded(child: KeyedSubtree(key: const ValueKey('editSessionBtn'), child: GsButton(icon: 'pen', kind: GsButtonKind.secondary, label: t('editSession'), onPressed: () => showSessionDetailsSheet(context, s)))),
              if (actor.canEditSessionDetails(s) && actor.canEditBill(s)) const SizedBox(width: Gs.s3),
              if (actor.canEditBill(s)) Expanded(child: KeyedSubtree(key: const ValueKey('enterBillBtn'), child: GsButton(icon: 'bill', label: t('enterBill'), onPressed: () => _startEdit(s)))),
            ]),
          )
        else
          StateMessage(icon: 'bill', text: t('waitingForBill')),
        if (actor.canEditSessionDetails(s) && s.status != 'cancelled')
          Padding(
            padding: const EdgeInsets.only(top: Gs.s3),
            child: KeyedSubtree(
              key: const ValueKey('cancelSessionBtn'),
              child: GsButton(
              kind: GsButtonKind.danger,
              label: billText('fl_bill_cancelSession'),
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
            )),
          ),
      ]);
    }
    return BillResultView(session: s, onEdit: () => _startEdit(s), onDeleted: () => context.canPop() ? context.pop() : context.go('/sessions'));
  }
}

/// Date, where, who made it, courts booked (js _renderSessionHeader): centred 18/700 date, a muted line with the round
/// map-pin button, "Created by" line (css `.sess-where`, `.loc-ic`)
class _Header extends ConsumerWidget {
  const _Header({required this.session});
  final SessionDoc session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final s = session;
    final users = ref.watch(usersByIdProvider);
    final made = s.createdAtMs;
    final court = ref.watch(courtLookupProvider).find(s.courtId);
    final pinOpener = ref.watch(courtPinOpenerProvider);
    final nos = s.courtNos.map((n) => '$n').toList();
    final where = '${s.time}${s.duration > 0 ? ' · ${fmtHours(s.duration)}' : ''} · ${s.courtName}${s.courtLocation.isNotEmpty ? ' (${s.courtLocation})' : ''}';
    return Padding(
      padding: const EdgeInsets.only(bottom: Gs.s4),
      child: Column(children: [
        Text(fmtDate(s.date), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: k.text)),
        const SizedBox(height: 6),
        Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: Gs.s2, runSpacing: 4, children: [
          Text(where, textAlign: TextAlign.center, style: TextStyle(color: k.textSecondary, fontSize: Gs.tMd - 1)),
          if (court != null && hasCourtPin(court.lat, court.lng)) ...[
            _LocIc(
              key: const ValueKey('locRoute'),
              icon: 'route',
              label: t('openLocation'),
              onTap: () => launchUrl(Uri.parse(courtDirUrl(court.lat!, court.lng!)), mode: LaunchMode.externalApplication),
            ),
            _LocIc(
              key: const ValueKey('locShare'),
              icon: 'share',
              label: t('shareLocation'),
              onTap: () => SharePlus.instance.share(ShareParams(
                title: court.name,
                text: '${court.name} \u2014 ${courtMapUrl(court.lat!, court.lng!)}',
              )),
            ),
          ] else if (court != null && pinOpener != null && ref.watch(actorProvider).can('editConfig'))
            _LocIc(
              key: const ValueKey('locPin'),
              icon: 'pin',
              label: t('pinCourtLocation'),
              onTap: () => pinOpener(context, court),
            ),
        ]),
        if (s.createdBy.isNotEmpty || made != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              t('createdByAt', {'name': s.createdBy.isNotEmpty ? plainUserName(users[s.createdBy]) : '?', 'when': made == null ? '' : _when(made)}),
              style: TextStyle(color: k.textMuted, fontSize: Gs.tSm),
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
      icon: 'dinner',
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

/// Round 34px location button (css `.loc-ic`)
class _LocIc extends StatelessWidget {
  const _LocIc({super.key, required this.icon, required this.label, required this.onTap});
  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return GsPressable(
      onTap: onTap,
      semanticLabel: label,
      child: Tooltip(
        message: label,
        child: Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: k.card, border: Border.all(color: k.border, width: Gs.bw)),
          child: GsIcon(icon, size: 18, color: k.accent),
        ),
      ),
    );
  }
}
