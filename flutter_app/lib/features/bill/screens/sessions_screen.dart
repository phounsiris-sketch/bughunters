// Sessions list (web page-sessions, js renderSessionsList). CANVAS spec: sessions.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/core.dart';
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
    return Scaffold(
      appBar: AppBar(title: Text(t('navSessions'))),
      floatingActionButton: groupId == null
          ? null
          : FloatingActionButton.extended(
              key: const ValueKey('newSessionFab'),
              onPressed: () => context.push('/session-create'),
              icon: const Icon(Icons.add),
              label: Text(t('newSession')),
            ),
      body: groupId == null
          ? StateMessage(icon: Icons.group_outlined, text: billText('fl_bill_noGroup'))
          : asyncBody<List<SessionDoc>>(sessionsAsync, (all) => _list(context, k, all), onRetry: () => ref.invalidate(groupSessionsProvider(groupId))),
    );
  }

  Widget _list(BuildContext context, AppTokens k, List<SessionDoc> sessions) {
    final money = ref.watch(groupMoneyProvider);
    final me = ref.watch(currentUidProvider);
    final today = todayIso();
    final cutoff = daysAgoIso(30);
    final recent = [for (final s in sessions) if (s.date.isEmpty || s.date.compareTo(cutoff) >= 0) s];
    final older = [for (final s in sessions) if (s.date.isNotEmpty && s.date.compareTo(cutoff) < 0) s];
    final inView = view == 'history' ? older : recent;
    final months = monthsOf<SessionDoc>(inView, (s) => s.date);
    final monthSel = months.contains(month) ? month : '';
    final list = [
      for (final s in inView)
        if ((status.isEmpty || sessionStatus(s, today, roundTo: money.roundTo).key.name == status) && (monthSel.isEmpty || s.date.startsWith(monthSel))) s,
    ]..sort(byLatestSessions);

    final pay = myPaymentSummary(sessions, me, roundTo: money.roundTo);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        SegRow<String>(
          options: [('recent', '${t('last30Days')} (${recent.length})'), ('history', '${t('history')} (${older.length})')],
          value: view,
          onChanged: (v) => setState(() {
            view = v;
            month = '';
          }),
        ),
        const SizedBox(height: 12),
        _filters(months, monthSel),
        if (pay.oweTotal > 0 || pay.owedTotal > 0) _PayBanner(pay: pay, symbol: money.symbol),
        if (list.isEmpty)
          StateMessage(
            icon: Icons.event_note_outlined,
            text: inView.isNotEmpty ? t('noMatch') : (view == 'history' ? t('noHistory') : '${t('noSessions')}\n${t('createFirst')}'),
            action: view == 'recent' && inView.isEmpty ? FilledButton(onPressed: () => context.push('/session-create'), child: Text('+ ${t('newSession')}')) : null,
          )
        else
          for (final s in list) SessionCard(key: ValueKey('session_${s.id}'), session: s),
      ],
    );
  }

  Widget _filters(List<String> months, String monthSel) {
    return Row(children: [
      Expanded(
        child: DropdownButtonFormField<String>(
          key: ValueKey('statusFilter_$status'),
          isExpanded: true,
          initialValue: status,
          decoration: const InputDecoration(isDense: true),
          items: [
            DropdownMenuItem(value: '', child: Text(t('allStatuses'))),
            DropdownMenuItem(value: 'upcoming', child: Text(t('statusUpcoming'))),
            DropdownMenuItem(value: 'costs', child: Text(t('needsCosts'))),
            DropdownMenuItem(value: 'unpaid', child: Text(t('unpaid'))),
            DropdownMenuItem(value: 'settled', child: Text(t('settled'))),
          ],
          onChanged: (v) => setState(() => status = v ?? ''),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: DropdownButtonFormField<String>(
          key: ValueKey('monthFilter_$monthSel'),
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
    ]);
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        key: const ValueKey('payBanner'),
        borderRadius: BorderRadius.circular(Gs.rLg),
        onTap: () => context.push('/payments'),
        child: Ink(
          padding: const EdgeInsets.all(Gs.s4),
          decoration: BoxDecoration(gradient: k.payBannerBg, borderRadius: BorderRadius.circular(Gs.rLg), border: Border.all(color: k.border)),
          child: Row(children: [
            Icon(Icons.account_balance_wallet_outlined, color: k.orange, size: 26),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(pay.oweTotal > 0 ? '${t('youOwe')} ${fmtLak(pay.oweTotal, symbol)}' : t('allPaidUp'), style: TextStyle(fontWeight: FontWeight.w700, color: k.text)),
                if (pay.owedTotal > 0) Text('${t('owedToYou')} ${fmtLak(pay.owedTotal, symbol)}', style: TextStyle(fontSize: Gs.tXs, color: k.textSecondary)),
              ]),
            ),
            Text(pay.oweTotal > 0 ? t('payNow') : t('view'), style: TextStyle(color: k.accent, fontWeight: FontWeight.w700)),
            Icon(Icons.chevron_right, color: k.accent),
          ]),
        ),
      ),
    );
  }
}

/// One session card (js .session-card): date, status, where, who, total, and the edit / bill / delete actions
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
    final canDetails = actor.canEditSessionDetails(s), canBill = actor.canEditBill(s), canDel = actor.canDeleteSession(s);
    final grand = s.calculated ? grandOf(s, roundTo: money.roundTo) : 0.0;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(Gs.rLg), border: Border.all(color: k.border), boxShadow: k.cardShadow),
      child: Column(children: [
        InkWell(
          borderRadius: BorderRadius.circular(Gs.rLg),
          onTap: () => context.push(Routes.sessionPath(s.id)),
          child: Padding(
            padding: const EdgeInsets.all(Gs.s4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              DateTile(s.date),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(fmtDate(s.date), style: TextStyle(fontWeight: FontWeight.w700, color: k.text)),
                    StatusPill(st.label, colors.bg, textColor: colors.fg),
                  ]),
                  const SizedBox(height: 4),
                  Text(sessionWhereLine(s), style: TextStyle(color: k.textSecondary, fontSize: Gs.tSm)),
                  const SizedBox(height: 6),
                  Row(children: [
                    IconStat(Icons.people_outline, '${s.players.length}'),
                    const SizedBox(width: 8),
                    for (final u in s.players.take(3)) Padding(padding: const EdgeInsets.only(right: 2), child: BillAvatar(u, size: 22)),
                    if (s.players.length > 3) Text('+${s.players.length - 3}', style: TextStyle(color: k.textMuted, fontSize: Gs.tXs)),
                  ]),
                  if (s.createdBy.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(children: [BillAvatar(s.createdBy, size: 18), const SizedBox(width: 6), Flexible(child: Text('${t('createdBy')} ${plainUserName(users[s.createdBy])}', style: TextStyle(color: k.textMuted, fontSize: Gs.tXs), overflow: TextOverflow.ellipsis))]),
                    ),
                ]),
              ),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(s.calculated ? fmtShort(grand, money.symbol) : '—', style: TextStyle(fontWeight: FontWeight.w800, color: k.accent, fontSize: Gs.tMd)),
                if (s.calculated && s.players.isNotEmpty) Text('~${fmtShort(grand / s.players.length, money.symbol)} ${t('each')}', style: TextStyle(color: k.textMuted, fontSize: Gs.tXs)),
              ]),
            ]),
          ),
        ),
        if (canDetails || canBill)
          Padding(
            padding: const EdgeInsets.fromLTRB(Gs.s4, 0, Gs.s4, Gs.s3),
            child: Row(children: [
              if (canDetails)
                TextButton.icon(key: ValueKey('editDetails_${s.id}'), onPressed: () => showSessionDetailsSheet(context, s), icon: const Icon(Icons.edit_outlined, size: 16), label: Text(t('editDetails'))),
              if (canBill)
                TextButton.icon(key: ValueKey('editBill_${s.id}'), onPressed: () => context.push('${Routes.sessionPath(s.id, tab: 'bill')}&edit=1'), icon: const Icon(Icons.receipt_long_outlined, size: 16), label: Text(t('editBillShort'))),
              const Spacer(),
              if (canDel)
                IconButton(key: ValueKey('delete_${s.id}'), tooltip: t('delete'), icon: Icon(Icons.delete_outline, color: k.red), onPressed: () => deleteSessionFlow(context, ref, s)),
            ]),
          ),
      ]),
    );
  }
}
