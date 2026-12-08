// Sessions list (web page-sessions, js renderSessionsList). CANVAS spec: sessions.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

import '../_contracts.dart';
import '../logic/format.dart';
import '../logic/session_logic.dart';
import '../state/bill_providers.dart';
import '../state/flows.dart';
import '../widgets/common.dart';
import 'session_details_sheet.dart';

class SessionsScreen extends ConsumerStatefulWidget {
  const SessionsScreen({super.key});
  @override
  ConsumerState<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends ConsumerState<SessionsScreen> {
  /// recent (last 30 days + upcoming) | history
  String view = 'recent';
  String status = '';
  String month = '';

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final sessionsAsync = ref.watch(sessionsProvider);
    final groupId = ref.watch(currentGroupIdProvider);
    // the header bar, the + button and the bottom bar are drawn by the app shell
    return Scaffold(
      body: groupId == null
          ? StateMessage(icon: 'users', text: billText('fl_bill_noGroup'))
          : asyncBody<List<SessionDoc>>(
              sessionsAsync,
              (all) => _list(context, k, all),
              onRetry: () => ref.invalidate(groupSessionsProvider(groupId)),
            ),
    );
  }

  Widget _list(BuildContext context, AppTokens k, List<SessionDoc> sessions) {
    final money = ref.watch(groupMoneyProvider);
    final me = ref.watch(currentUidProvider);
    final today = todayIso();
    final cutoff = daysAgoIso(30);
    final recent = [
      for (final s in sessions)
        if (s.date.isEmpty || s.date.compareTo(cutoff) >= 0) s,
    ];
    final older = [
      for (final s in sessions)
        if (s.date.isNotEmpty && s.date.compareTo(cutoff) < 0) s,
    ];
    final inView = view == 'history' ? older : recent;
    final months = monthsOf<SessionDoc>(inView, (s) => s.date);
    final monthSel = months.contains(month) ? month : '';
    final list = [
      for (final s in inView)
        if ((status.isEmpty ||
                sessionStatus(s, today, roundTo: money.roundTo).key.name ==
                    status) &&
            (monthSel.isEmpty || s.date.startsWith(monthSel)))
          s,
    ]..sort(byLatestSessions);

    final pay = myPaymentSummary(sessions, me, roundTo: money.roundTo);

    return ListView(
      padding: const EdgeInsets.fromLTRB(Gs.s4, Gs.s3, Gs.s4, 96),
      children: [
        BillCrumb([
          (t('navGames'), () => context.go(Routes.gamesPath())),
        ], t('navSessions')),
        ViewSwitch<String>(
          options: [
            ('recent', '${t('last30Days')} (${recent.length})', 'calendar'),
            ('history', '${t('history')} (${older.length})', 'history'),
          ],
          value: view,
          onChanged: (v) => setState(() {
            view = v;
            month = '';
          }),
        ),
        const SizedBox(height: Gs.formGap),
        _filters(months, monthSel),
        if (pay.oweTotal > 0 || pay.owedTotal > 0)
          _PayBanner(pay: pay, symbol: money.symbol),
        if (list.isEmpty)
          StateMessage(
            icon: 'calendar',
            text: inView.isNotEmpty
                ? t('noMatch')
                : (view == 'history'
                      ? t('noHistory')
                      : '${t('noSessions')}\n${t('createFirst')}'),
            action: view == 'recent' && inView.isEmpty
                ? GsButton(
                    label: '+ ${t('newSession')}',
                    expand: false,
                    onPressed: () => context.push('/session-create'),
                  )
                : null,
          )
        else
          for (final s in list)
            SessionCard(key: ValueKey('session_${s.id}'), session: s),
      ],
    );
  }

  /// css `.filter-bar .form-select`: pill selects, 14 px, padding 8 14
  InputDecoration _pill(AppTokens k) {
    OutlineInputBorder b(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(Gs.rPill),
      borderSide: BorderSide(color: c, width: Gs.bw),
    );
    return InputDecoration(
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      border: b(k.controlBorder),
      enabledBorder: b(k.controlBorder),
      focusedBorder: b(k.primary),
    );
  }

  Widget _filters(List<String> months, String monthSel) {
    final k = AppTokens.of(context);
    final chevron = Transform.rotate(
      angle: 1.5708,
      child: GsIcon('chevron', size: 16, color: k.textSecondary),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: Gs.s3),
      child: Row(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 150,
                child: DropdownButtonFormField<String>(
                  key: ValueKey('statusFilter_$status'),
                  isExpanded: true,
                  initialValue: status,
                  icon: chevron,
                  borderRadius: BorderRadius.circular(Gs.rMenu),
                  dropdownColor: k.card,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: k.textMuted,
                    fontSize: Gs.tMd - 1,
                  ),
                  decoration: _pill(k),
                  items: [
                    DropdownMenuItem(value: '', child: Text(t('allStatuses'))),
                    DropdownMenuItem(
                      value: 'upcoming',
                      child: Text(t('statusUpcoming')),
                    ),
                    DropdownMenuItem(
                      value: 'costs',
                      child: Text(t('needsCosts')),
                    ),
                    DropdownMenuItem(value: 'unpaid', child: Text(t('unpaid'))),
                    DropdownMenuItem(
                      value: 'settled',
                      child: Text(t('settled')),
                    ),
                  ],
                  onChanged: (v) => setState(() => status = v ?? ''),
                ),
              ),
            ),
          ),
          const SizedBox(width: Gs.s2),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: 150,
                child: DropdownButtonFormField<String>(
                  key: ValueKey('monthFilter_$monthSel'),
                  isExpanded: true,
                  initialValue: monthSel,
                  icon: chevron,
                  borderRadius: BorderRadius.circular(Gs.rMenu),
                  dropdownColor: k.card,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: k.textMuted,
                    fontSize: Gs.tMd - 1,
                  ),
                  decoration: _pill(k),
                  items: [
                    DropdownMenuItem(value: '', child: Text(t('allDates'))),
                    for (final m in months)
                      DropdownMenuItem(
                        value: m,
                        child: Text(
                          monthYear(
                            int.parse(m.substring(0, 4)),
                            int.parse(m.substring(5, 7)) - 1,
                          ),
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => month = v ?? ''),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "You owe 100,000" banner above the list (js pay-banner)
class _PayBanner extends StatelessWidget {
  const _PayBanner({required this.pay, required this.symbol});
  final PaymentSummary pay;
  final String symbol;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return GsPressable(
      key: const ValueKey('payBanner'),
      onTap: () => context.push('/payments'),
      child: Container(
        margin: const EdgeInsets.only(bottom: Gs.s3),
        padding: const EdgeInsets.all(Gs.s4),
        decoration: BoxDecoration(
          gradient: k.payBannerBg,
          borderRadius: BorderRadius.circular(Gs.rLg),
          border: Border.all(color: k.border, width: Gs.bw),
        ),
        child: Row(
          children: [
            GsIcon('wallet', color: k.orange, size: 26),
            const SizedBox(width: Gs.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pay.oweTotal > 0
                        ? '${t('youOwe')} ${fmtLak(pay.oweTotal, symbol)}'
                        : t('allPaidUp'),
                    style: GsText.bodyMedium.copyWith(
                      fontWeight: FontWeight.w700,
                      color: k.text,
                    ),
                  ),
                  if (pay.owedTotal > 0)
                    Text(
                      '${t('owedToYou')} ${fmtLak(pay.owedTotal, symbol)}',
                      style: GsText.small.copyWith(color: k.textSecondary),
                    ),
                ],
              ),
            ),
            Text(
              pay.oweTotal > 0 ? t('payNow') : t('view'),
              style: GsText.seg.copyWith(
                color: k.accent,
                fontWeight: FontWeight.w700,
              ),
            ),
            GsIcon('chevron', size: 18, color: k.accent),
          ],
        ),
      ),
    );
  }
}

/// One session card (css `.session-card`, r14): date + status pill, where, who, total, and the Details / Bill / delete strip
class SessionCard extends ConsumerWidget {
  const SessionCard({super.key, required this.session});
  final SessionDoc session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final s = session;
    final money = ref.watch(groupMoneyProvider);
    final actor = ref.watch(actorProvider);
    final users = ref.watch(usersByIdProvider);
    final st = sessionStatus(s, todayIso(), roundTo: money.roundTo);
    final colors = statusColors(k, st.key.name);
    final canDetails = actor.canEditSessionDetails(s),
        canBill = actor.canEditBill(s),
        canDel = actor.canDeleteSession(s);
    final grand = s.calculated ? grandOf(s, roundTo: money.roundTo) : 0.0;
    final where = sessionWhereLine(s);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: k.card,
        borderRadius: BorderRadius.circular(Gs.rMenu),
        border: Border.all(color: k.border, width: Gs.bw),
        boxShadow: k.cardShadow,
      ),
      child: Column(
        children: [
          GsPressable(
            scale: 1,
            onTap: () => context.push(Routes.sessionPath(s.id)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: Gs.s2,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              fmtDate(s.date),
                              style: TextStyle(
                                fontSize: Gs.tMd,
                                fontWeight: FontWeight.w600,
                                color: k.text,
                              ),
                            ),
                            StatusPill(
                              st.label,
                              colors.bg,
                              textColor: colors.fg,
                            ),
                          ],
                        ),
                        if (where.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              children: [
                                GsIcon('pin', size: 14, color: k.textMuted),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    where,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: k.textMuted,
                                      fontSize: Gs.tSm,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: Gs.s2),
                        Wrap(
                          spacing: 10,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            IconStat('users', '${s.players.length}'),
                            for (final u in s.players.take(3)) PersonChip(u),
                            if (s.players.length > 3)
                              MoreChip(s.players.length - 3),
                          ],
                        ),
                        if (s.createdBy.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: Gs.s2),
                            child: Row(
                              children: [
                                BillAvatar(s.createdBy, size: 18),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text.rich(
                                    TextSpan(
                                      children: [
                                        TextSpan(
                                          text: '${t('createdBy')} ',
                                          style: TextStyle(color: k.textMuted),
                                        ),
                                        TextSpan(
                                          text: plainUserName(
                                            users[s.createdBy],
                                          ),
                                          style: TextStyle(
                                            color: k.text,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                    style: const TextStyle(fontSize: Gs.tSm),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        s.calculated ? fmtShort(grand, money.symbol) : '—',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: k.accent,
                          fontSize: Gs.tMd,
                        ),
                      ),
                      if (s.calculated && s.players.isNotEmpty)
                        Text(
                          '~${fmtShort(grand / s.players.length, money.symbol)} ${t('each')}',
                          style: TextStyle(
                            color: k.textMuted,
                            fontSize: Gs.tXs,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (canDetails || canBill)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: Gs.s2,
              ),
              decoration: BoxDecoration(
                color: k.surface,
                border: Border(
                  top: BorderSide(color: k.border, width: Gs.bw),
                ),
              ),
              child: Row(
                children: [
                  if (canDetails)
                    KeyedSubtree(
                      key: ValueKey('editDetails_${s.id}'),
                      child: GsButton(
                        label: t('editDetails'),
                        icon: 'pen',
                        size: GsButtonSize.small,
                        expand: false,
                        kind: GsButtonKind.secondary,
                        onPressed: () => showSessionDetailsSheet(context, s),
                      ),
                    ),
                  if (canDetails && canBill) const SizedBox(width: Gs.s2),
                  if (canBill)
                    KeyedSubtree(
                      key: ValueKey('editBill_${s.id}'),
                      child: GsButton(
                        label: t('editBillShort'),
                        icon: 'bill',
                        size: GsButtonSize.small,
                        expand: false,
                        kind: GsButtonKind.secondary,
                        onPressed: () => context.push(
                          '${Routes.sessionPath(s.id, tab: 'bill')}&edit=1',
                        ),
                      ),
                    ),
                  const Spacer(),
                  if (canDel)
                    DeleteIconButton(
                      key: ValueKey('delete_${s.id}'),
                      tooltip: t('delete'),
                      onTap: () => deleteSessionFlow(context, ref, s),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
