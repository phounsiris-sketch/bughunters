// "My payments": everything I still owe, one total per person with their QR codes, and what others owe me
// (web page-payments, js renderPayments / markPaymentOne).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

import '../_contracts.dart';
import 'package:godsmash/core/ui/gs_text_util.dart';
import '../logic/format.dart';
import '../logic/session_logic.dart';
import '../state/bill_providers.dart';
import '../state/flows.dart';
import '../widgets/common.dart';
import '../widgets/qr_slot.dart';

class PaymentsScreen extends ConsumerWidget {
  const PaymentsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gid = ref.watch(currentGroupIdProvider);
    final async = ref.watch(sessionsProvider);
    return Scaffold(
      body: gid == null
          ? StateMessage(icon: 'users', text: billText('fl_bill_noGroup'))
          : asyncBody<List<SessionDoc>>(async, (sessions) => _body(context, ref, sessions), onRetry: () => ref.invalidate(groupSessionsProvider(gid))),
    );
  }

  Widget _body(BuildContext context, WidgetRef ref, List<SessionDoc> sessions) {
    final k = AppTokens.of(context);
    final money = ref.watch(groupMoneyProvider);
    final me = ref.watch(currentUidProvider);
    final sum = myPaymentSummary(sessions, me, roundTo: money.roundTo);
    final sym = money.symbol;
    return ListView(padding: const EdgeInsets.fromLTRB(Gs.s4, Gs.s3, Gs.s4, 96), children: [
      BillCrumb([(t('navGames'), () => context.go(Routes.gamesPath()))], t('myPayments')),
      Row(children: [
        Expanded(child: _Total(label: t('youOwe'), value: fmtLak(sum.oweTotal, sym), color: k.orange, keyName: 'oweTotal')),
        const SizedBox(width: Gs.s3),
        Expanded(child: _Total(label: t('owedToYou'), value: fmtLak(sum.owedTotal, sym), color: k.accent, keyName: 'owedTotal')),
      ]),
      const SizedBox(height: Gs.s3),
      _Section(t('toPayNow'), 'wallet', k.orange),
      if (sum.oweSorted.isEmpty)
        BillCard(child: StateMessage(icon: 'check', text: t('allPaidUp')))
      else
        for (final g in sum.oweSorted) _PersonCard(group: g, side: 'owe', symbol: sym, roundTo: money.roundTo),
      if (sum.owedSorted.isNotEmpty) ...[
        _Section(t('owedToYou'), 'users', k.shareGreen),
        for (final g in sum.owedSorted) _PersonCard(group: g, side: 'owed', symbol: sym, roundTo: money.roundTo),
      ],
    ]);
  }
}

/// css `.section-title` with its icon plate
class _Section extends StatelessWidget {
  const _Section(this.text, this.icon, this.color);
  final String text;
  final String icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 4, 2, Gs.s2),
        child: Row(children: [IconPlate(icon, size: 30, color: color), const SizedBox(width: 10), GsSectionTitle(text)]),
      );
}

class _Total extends StatelessWidget {
  const _Total({required this.label, required this.value, required this.color, required this.keyName});
  final String label;
  final String value;
  final Color color;
  final String keyName;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final lao = hasLao(label);
    return BillCard(
      margin: EdgeInsets.zero,
      child: Column(children: [
        Text(lao ? label : label.toUpperCase(), style: TextStyle(fontSize: Gs.tMd - 1, letterSpacing: lao ? 0 : 1, color: k.textMuted)),
        const SizedBox(height: 4),
        Text(value, key: ValueKey(keyName), style: TextStyle(fontSize: Gs.tXl - 2, fontWeight: FontWeight.w800, color: color)),
      ]),
    );
  }
}

/// One person: what I pay them (with their QR) or what they owe me, and each payment on its own
class _PersonCard extends ConsumerWidget {
  const _PersonCard({required this.group, required this.side, required this.symbol, required this.roundTo});
  final PayGroup group;
  final String side;
  final String symbol;
  final int roundTo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final users = ref.watch(usersByIdProvider);
    final name = plainUserName(users[group.uid]);
    final owe = side == 'owe';
    final items = [...group.items]..sort((a, b) => b.session.date.compareTo(a.session.date));
    return BillCard(
      key: ValueKey('person_${side}_${group.uid}'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          BillAvatar(group.uid, size: owe ? 44 : 40),
          const SizedBox(width: Gs.s3),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [if (owe) Text(t('payTo'), style: TextStyle(fontSize: Gs.tMd - 1, color: k.textMuted)), Text(name, style: TextStyle(fontWeight: FontWeight.w700, fontSize: Gs.tMd + 2, color: k.text))])),
          Text(fmtLak(group.total, symbol), key: ValueKey('personTotal_${side}_${group.uid}'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: Gs.tMd + 2, color: owe ? k.orange : k.accent)),
        ]),
        if (owe) Padding(padding: const EdgeInsets.only(top: Gs.s3), child: QrStrip(uid: group.uid)),
        const SizedBox(height: Gs.s2),
        for (final it in items)
          GsPressable(
            key: ValueKey('item_${it.session.id}_${it.transfer.key}'),
            scale: 1,
            onTap: () => context.push(Routes.sessionPath(it.session.id, tab: 'bill')),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: Gs.s3),
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: k.border, width: Gs.bw))),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${fmtDate(it.session.date)} · ${it.session.courtName}', style: TextStyle(fontWeight: FontWeight.w600, fontSize: Gs.tMd - 1, color: k.text)),
                    Padding(padding: const EdgeInsets.only(top: 2), child: Text(transferBreakdown(it.transfer), style: TextStyle(fontSize: Gs.tMd - 2, color: k.textMuted))),
                  ]),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(fmtLak(it.transfer.amount, symbol), style: TextStyle(fontWeight: FontWeight.w800, fontSize: Gs.tMd, color: k.text)),
                  const SizedBox(height: Gs.s2),
                  KeyedSubtree(
                    key: ValueKey('pay_${it.session.id}_${it.transfer.key}'),
                    child: GsButton(
                      size: GsButtonSize.small,
                      expand: false,
                      icon: 'check',
                      kind: owe ? GsButtonKind.primary : GsButtonKind.secondary,
                      label: t(owe ? 'payItemPaid' : 'payItemReceived'),
                      onPressed: () => _mark(context, ref, it, name),
                    ),
                  ),
                ]),
              ]),
            ),
          ),
      ]),
    );
  }

  /// js markPaymentOne: confirm ONE payment as paid / received, never several at once
  Future<void> _mark(BuildContext context, WidgetRef ref, ({SessionDoc session, LedgerTransfer transfer}) it, String name) {
    final owe = side == 'owe';
    return settleFlow(
      context,
      ref,
      session: it.session,
      key: it.transfer.key,
      value: true,
      title: t(owe ? 'sheetPaidTitle' : 'sheetReceivedTitle', {'name': name}),
      big: fmtLak(it.transfer.amount, symbol),
      body: '${fmtDate(it.session.date)}${it.session.courtName.isNotEmpty ? ' • ${it.session.courtName}' : ''}',
      yes: t(owe ? 'payItemPaid' : 'payItemReceived'),
    );
  }
}
