// Bill tab of a calculated session: your part, pay by type with QR, the maths, per person, Messenger text
// (web js _renderSplitResult / _yourPartHtml / _payTypeCard).
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

import 'package:godsmash/core/ui/gs_text_util.dart';
import '../_contracts.dart';
import '../logic/format.dart';
import '../logic/perms.dart';
import '../logic/session_logic.dart';
import '../state/bill_providers.dart';
import '../state/flows.dart';
import '../widgets/common.dart';
import '../widgets/qr_slot.dart';

class BillResultView extends ConsumerWidget {
  const BillResultView({super.key, required this.session, required this.onEdit, required this.onDeleted});
  final SessionDoc session;
  final VoidCallback onEdit;
  final VoidCallback onDeleted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final s = session;
    final money = ref.watch(groupMoneyProvider);
    final actor = ref.watch(actorProvider);
    final users = ref.watch(usersByIdProvider);
    final l = computeLedger(s.raw, roundTo: money.roundTo);
    final sym = money.symbol;
    final editor = actor.canEditBill(s) || actor.canEditSessionDetails(s);
    String nm(String u) => plainUserName(users[u]);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _YourPart(session: s, ledger: l, symbol: sym),
      Padding(
        padding: const EdgeInsets.fromLTRB(8, Gs.s3, 8, Gs.s3),
        child: Row(children: [
          Expanded(child: Text(t('totalSession'), style: TextStyle(color: k.textSecondary, fontSize: Gs.tMd))),
          Text(fmtShort(l.totals.grand, sym), key: const ValueKey('grandTotal'), style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: k.accentText(Theme.of(context).brightness))),
        ]),
      ),
      // ---- pay by type: one card per cost, with the payer's QR and each player's part
      BillSection(t('payByType'), 'card', null),
      if (l.totals.court > 0)
        _PayTypeCard(
          icon: 'court',
          title: t('court'),
          desc: '${s.courtName} — ${s.raw['courtParts'] is List && (s.raw['courtParts'] as List).isNotEmpty ? courtPartsText(_parts(s.raw['courtParts'])) : '${fmtHours(s.duration)} × ${fmtLak(s.pricePerHour, sym)}'}',
          total: l.totals.court,
          payer: s.courtPayer,
          qrType: 'court',
          parts: evenSplit(s.players, l.totals.court),
          extra: _receipt(asStrOrNull(s.raw['courtReceipt'])),
          symbol: sym,
        ),
      if (l.totals.shuttle > 0)
        _PayTypeCard(
          icon: 'shuttle',
          title: t('shuttlecocks'),
          desc: s.shuttlecocks.map((c) => '${c['qty']} ${c['brand']} (${fmtLak(asDouble(c['price']), sym)}/${c['cocksPerTube']})').join(', '),
          total: l.totals.shuttle,
          payer: s.shuttlePayer,
          qrType: 'shuttle',
          parts: evenSplit(s.players, l.totals.shuttle),
          extra: _receipt(asStrOrNull(s.raw['shuttleReceipt'])),
          symbol: sym,
        ),
      for (final oc in s.otherCosts)
        if (asDouble(oc['amount']) > 0)
          _PayTypeCard(
            icon: 'other',
            title: asStr(oc['desc']),
            desc: asStrOrNull(oc['forUid']) != null ? '${t('for')} ${nm(oc['forUid'] as String)}' : '${t('everyone')} (÷${s.players.length})',
            total: asDouble(oc['amount']),
            payer: asStr(oc['paidBy']),
            qrType: 'dinner',
            parts: asStrOrNull(oc['forUid']) != null ? {oc['forUid'] as String: asDouble(oc['amount'])} : evenSplit(s.players, asDouble(oc['amount'])),
            extra: _receipt(asStrOrNull(oc['receipt'])),
            symbol: sym,
          ),
      if (l.totals.dinner > 0)
        _PayTypeCard(
          icon: 'dinner',
          title: t('dinnerBill'),
          desc: '÷${asStrList(s.dinner?['diners']).length} ${t('diners')}',
          total: l.totals.dinner,
          payer: asStr(s.dinner?['paidBy']),
          qrType: 'dinner',
          parts: evenSplit(asStrList(s.dinner?['diners']), l.totals.dinner),
          extra: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (asStr(s.dinner?['restaurantName']).isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 6), child: Row(children: [GsIcon('pin', size: 14, color: k.textMuted), const SizedBox(width: 4), Text(asStr(s.dinner?['restaurantName']))])),
            _receipt(asStrOrNull(s.dinner?['receiptUrl'])) ?? const SizedBox.shrink(),
          ]),
          symbol: sym,
        ),
      // ---- the maths, folded for players (open for organisers)
      Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: ValueKey('howCalc_$editor'),
          initiallyExpanded: editor,
          tilePadding: EdgeInsets.zero,
          trailing: Transform.rotate(angle: 1.5708, child: GsIcon('chevron', size: 16, color: k.textMuted)),
          title: Row(children: [GsIcon('calc', size: 18, color: k.textSecondary), const SizedBox(width: 8), Text(t('howCalc'), style: TextStyle(color: k.textSecondary, fontWeight: FontWeight.w600))]),
          children: [
            _CostBreakdown(session: s, ledger: l, symbol: sym, nameOf: nm),
            _Settlement(session: s, ledger: l, symbol: sym),
            _PerPerson(session: s, ledger: l, symbol: sym),
            _RoundingNote(ledger: l, roundTo: money.roundTo, symbol: sym, nameOf: nm),
          ],
        ),
      ),
      const SizedBox(height: 8),
      _MessengerBox(session: s),
      if (editor) Padding(padding: const EdgeInsets.only(top: Gs.s2), child: KeyedSubtree(key: const ValueKey('editCostsBtn'), child: GsButton(kind: GsButtonKind.secondary, icon: 'pen', label: t('editCosts'), onPressed: onEdit))),
      if (actor.canDeleteSession(s))
        Padding(
          padding: const EdgeInsets.only(top: Gs.s2),
          child: KeyedSubtree(
            key: const ValueKey('deleteSessionBtn'),
            child: GsButton(
              kind: GsButtonKind.danger,
              label: t('deleteSession'),
              onPressed: () async {
                if (await deleteSessionFlow(context, ref, s)) onDeleted();
              },
            ),
          ),
        ),
    ]);
  }

  static List<CourtPart> _parts(Object? v) => [
        for (final p in asMapList(v)) CourtPart(asStr(p['from']), asStr(p['to']), asDouble(p['hours']), asDouble(p['rate'])),
      ];

  static Widget? _receipt(String? url) => url == null || url.isEmpty ? null : _ReceiptThumb(url);
}

class _ReceiptThumb extends StatelessWidget {
  const _ReceiptThumb(this.url);
  final String url;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      BillImage(url, width: 140, height: 140, zoom: true),
      const SizedBox(height: 2),
      Text('${t('receipt')} · ${billText('fl_bill_tapToZoom')}', style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)),
    ]);
  }
}

/// My part, who I pay, the button (js _yourPartHtml)
class _YourPart extends ConsumerWidget {
  const _YourPart({required this.session, required this.ledger, required this.symbol});
  final SessionDoc session;
  final Ledger ledger;
  final String symbol;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUidProvider);
    if (me == null) return const SizedBox.shrink();
    final k = AppTokens.of(context);
    final actor = ref.watch(actorProvider);
    final users = ref.watch(usersByIdProvider);
    final s = session;
    final my = ledger.shares[me];
    final out = [for (final tr in ledger.transfers) if (tr.from == me) tr];
    final inn = [for (final tr in ledger.transfers) if (tr.to == me) tr];
    if (my == null && out.isEmpty && inn.isEmpty) return const SizedBox.shrink();
    final settled = s.settled;
    bool done(LedgerTransfer tr) => settled[tr.key] == true;
    Widget row(LedgerTransfer tr, bool mine) {
      final who = mine ? tr.to : tr.from;
      final canMark = actor.canMarkTransfer(s, tr, users);
      final label = t(mine ? 'payToName' : 'owesYou', {'name': plainUserName(users[who])});
      Widget act;
      if (done(tr)) {
        act = Row(mainAxisSize: MainAxisSize.min, children: [GsIcon('check', size: 16, color: k.accent), const SizedBox(width: 4), Text(t('paid'), style: TextStyle(color: k.accent, fontWeight: FontWeight.w600))]);
      } else if (canMark) {
        act = KeyedSubtree(key: ValueKey('mark_${tr.key}'), child: GsButton(size: GsButtonSize.small, expand: false, label: t(mine ? 'markPaid' : 'payItemReceived'), onPressed: () => settleFlow(context, ref, session: s, key: tr.key, value: true)));
      } else {
        act = Text(t('unpaid'), style: TextStyle(color: k.textMuted));
      }
      return Container(
        margin: const EdgeInsets.only(top: Gs.s3),
        padding: const EdgeInsets.all(Gs.s3),
        decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rMd)),
        child: Row(children: [
          BillAvatar(who, size: 30),
          const SizedBox(width: Gs.s3),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: TextStyle(color: k.text, fontSize: Gs.tMd)), Text(fmtLak(tr.amount, symbol), style: TextStyle(color: k.text, fontWeight: FontWeight.w800, fontSize: Gs.tMd))])),
          act,
        ]),
      );
    }

    final parts = <String>[
      if (my != null && my.court != 0) 'court ${fmtShort(my.court, symbol)}',
      if (my != null && my.shuttle != 0) 'cocks ${fmtShort(my.shuttle, symbol)}',
      if (my != null && my.other != 0) 'other ${fmtShort(my.other, symbol)}',
      if (my != null && my.dinner != 0) 'dinner ${fmtShort(my.dinner, symbol)}',
    ];
    return BillCard(
      highlight: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(hasLao(t('yourPart')) ? t('yourPart') : t('yourPart').toUpperCase(), textAlign: TextAlign.center, style: TextStyle(color: k.textMuted, fontSize: Gs.tMd - 1, fontWeight: FontWeight.w700, letterSpacing: hasLao(t('yourPart')) ? 0 : 1.5)),
        Text(fmtLak(my?.total ?? 0, symbol), key: const ValueKey('yourPart'), textAlign: TextAlign.center, style: TextStyle(fontSize: 44, fontWeight: FontWeight.w800, color: k.accentText(Theme.of(context).brightness))),
        if (parts.length > 1) Text(parts.join(' + '), textAlign: TextAlign.center, style: TextStyle(color: k.textMuted, fontSize: Gs.tMd - 1)),
        for (final tr in out) row(tr, true),
        for (final tr in inn) row(tr, false),
        if (out.isEmpty && inn.isEmpty)
          Padding(padding: const EdgeInsets.only(top: Gs.s3), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [GsIcon('check', size: 18, color: k.accent), const SizedBox(width: 6), Text(t('nothingOwed'), style: TextStyle(color: k.accent, fontWeight: FontWeight.w600))]))
        else if (out.isNotEmpty && out.every(done) && inn.isEmpty)
          Padding(padding: const EdgeInsets.only(top: Gs.s3), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [GsIcon('check', size: 18, color: k.accent), const SizedBox(width: 6), Text(t('allSettledYou'), style: TextStyle(color: k.accent, fontWeight: FontWeight.w600))])),
      ]),
    );
  }
}

/// One cost (court, cocks, a drink, dinner): who paid, their QR, each player's part (js _payTypeCard)
class _PayTypeCard extends ConsumerWidget {
  const _PayTypeCard({required this.icon, required this.title, required this.desc, required this.total, required this.payer, required this.qrType, required this.parts, required this.symbol, this.extra});
  final String icon;
  final String title;
  final String desc;
  final double total;
  final String payer;
  final String qrType;
  final Map<String, double> parts;
  final String symbol;
  final Widget? extra;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final users = ref.watch(usersByIdProvider);
    final owing = [for (final u in parts.keys) if (u != payer) u];
    return BillCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [IconPlate(icon, size: 28), const SizedBox(width: Gs.s2), Flexible(child: Text(title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: Gs.tMd, color: k.text)))]),
              if (desc.isNotEmpty) Text(desc, style: TextStyle(color: k.textMuted, fontSize: Gs.tXs)),
            ]),
          ),
          Text(fmtLak(total, symbol), style: TextStyle(fontWeight: FontWeight.w800, fontSize: Gs.tMd, color: k.text)),
        ]),
        if (payer.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: k.border, width: Gs.bw)),
            child: Row(children: [
              BillAvatar(payer, size: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('paidFirst'), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)),
                  Text(plainUserName(users[payer]), style: TextStyle(fontWeight: FontWeight.w700, color: k.text)),
                  Text(t('scanToPay'), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)),
                ]),
              ),
              QrSlot(uid: payer, type: qrType, size: 96),
            ]),
          ),
        ],
        if (owing.isNotEmpty) ...[
          const SizedBox(height: 10),
          for (final u in owing)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                BillAvatar(u, size: 26),
                const SizedBox(width: 8),
                Expanded(child: Text(plainUserName(users[u]), overflow: TextOverflow.ellipsis)),
                if (payer.isNotEmpty) Padding(padding: const EdgeInsets.only(right: 8), child: Text('→ ${plainUserName(users[payer])}', style: TextStyle(color: k.textMuted, fontSize: Gs.tXs))),
                Text(fmtLak(parts[u], symbol), style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ),
        ],
        if (payer.isNotEmpty && parts[payer] != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${plainUserName(users[payer])} — ${t('ownShare')} ${fmtLak(parts[payer], symbol)}', style: TextStyle(color: k.textMuted, fontSize: Gs.tXs))),
        if (extra != null) Padding(padding: const EdgeInsets.only(top: 10), child: extra),
      ]),
    );
  }
}

class _CostBreakdown extends StatelessWidget {
  const _CostBreakdown({required this.session, required this.ledger, required this.symbol, required this.nameOf});
  final SessionDoc session;
  final Ledger ledger;
  final String symbol;
  final String Function(String) nameOf;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final s = session;
    final l = ledger;
    final cocks = sessionCocks(s);
    Widget card(String ic, String label, double amount, String? payer, [String? meta]) => Expanded(
          child: Container(
            margin: const EdgeInsets.all(3),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: k.border, width: Gs.bw)),
            child: Column(children: [
              GsIcon(ic, size: 24, color: k.accent),
              Text(label, style: TextStyle(fontSize: Gs.tXs, color: k.textSecondary), textAlign: TextAlign.center),
              Text('${meta == null ? '' : '$meta  '}${fmtShort(amount, symbol)}', style: TextStyle(fontWeight: FontWeight.w700, color: k.text, fontSize: Gs.tSm)),
              Text(payer != null && payer.isNotEmpty && amount > 0 ? nameOf(payer) : ' ', style: TextStyle(fontSize: Gs.tXs, color: k.textMuted), overflow: TextOverflow.ellipsis),
            ]),
          ),
        );
    return Column(children: [
      Row(children: [
        card('court', t('court'), l.totals.court, s.courtPayer, s.duration > 0 ? fmtHours(s.duration) : null),
        card('shuttle', t('shuttlecocks'), l.totals.shuttle, s.shuttlePayer, cocks > 0 ? '$cocks ${t('cocks')}' : null),
      ]),
      Row(children: [
        card('other', t('otherCosts'), l.totals.other, null),
        card('dinner', t('dinnerBill'), l.totals.dinner, asStrOrNull(s.dinner?['paidBy'])),
      ]),
      if (l.totals.discount > 0)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            GsIcon('percent', size: 18, color: k.textSecondary),
            const SizedBox(width: 6),
            Expanded(child: Text('${t('discount')}${s.discount?['type'] == 'percent' ? ' ${numStr(asDouble(s.discount?['value']))}%' : ''} (${fmtLak(l.totals.gross, symbol)} → ${fmtLak(l.totals.grand, symbol)})', style: TextStyle(color: k.textSecondary, fontSize: Gs.tSm))),
            Text('−${fmtLak(l.totals.discount, symbol)}', style: TextStyle(color: k.accent, fontWeight: FontWeight.w700)),
          ]),
        ),
    ]);
  }
}

/// Settlement after deduction: one block per pair of people (js "settlement" card)
class _Settlement extends ConsumerWidget {
  const _Settlement({required this.session, required this.ledger, required this.symbol});
  final SessionDoc session;
  final Ledger ledger;
  final String symbol;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final actor = ref.watch(actorProvider);
    final users = ref.watch(usersByIdProvider);
    final s = session;
    return BillCard(
      title: t('settlement'),
      icon: 'calc',
      child: ledger.transfers.isEmpty
          ? Text(t('nothingToPay'), style: TextStyle(color: k.textMuted))
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('settlementHint'), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)),
              for (final tr in ledger.transfers) ...[
                const SizedBox(height: 10),
                _block(context, ref, k, actor, users, s, tr),
              ],
            ]),
    );
  }

  Widget _block(BuildContext context, WidgetRef ref, AppTokens k, Actor actor, Map<String, UserDoc> users, SessionDoc s, LedgerTransfer tr) {
    final isDone = s.settled[tr.key] == true;
    final canMark = actor.canMarkTransfer(s, tr, users);
    final gross = tr.items.fold<double>(0, (a, x) => a + x.amount);
    final minus = tr.minus.fold<double>(0, (a, x) => a + x.amount);
    Widget action;
    if (isDone) {
      action = canMark
          ? KeyedSubtree(key: ValueKey('unmark_${tr.key}'), child: GsButton(kind: GsButtonKind.secondary, size: GsButtonSize.small, expand: false, icon: 'check', label: t('paid'), onPressed: () => settleFlow(context, ref, session: s, key: tr.key, value: false)))
          : StatusPill(t('paid'), k.stSettled, textColor: k.stSettledText);
    } else if (canMark) {
      action = KeyedSubtree(key: ValueKey('settle_${tr.key}'), child: GsButton(size: GsButtonSize.small, expand: false, label: t('markPaid'), onPressed: () => settleFlow(context, ref, session: s, key: tr.key, value: true)));
    } else {
      action = StatusPill(t('unpaid'), k.stUnpaid, textColor: k.stUnpaidText);
    }
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: isDone ? k.stSettled : k.border, width: Gs.bw)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [PersonChip(tr.from, size: 22), GsIcon('next', size: 14, color: k.textMuted), PersonChip(tr.to, size: 22)])),
          action,
        ]),
        const SizedBox(height: 8),
        Table(children: [
          TableRow(children: [_cell(t('owes'), k, head: true), _cell('− ${t('deduct')}', k, head: true), _cell('= ${t('toPay')}', k, head: true)]),
          TableRow(children: [_cell(groupThousands(gross), k), _cell(minus > 0 ? groupThousands(minus) : '—', k), _cell(fmtLak(tr.amount, symbol), k, bold: true)]),
        ]),
        const SizedBox(height: 6),
        Text(transferBreakdown(tr), style: TextStyle(color: k.textMuted, fontSize: Gs.tXs)),
      ]),
    );
  }

  Widget _cell(String text, AppTokens k, {bool head = false, bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text(text, textAlign: TextAlign.right, style: TextStyle(fontSize: head ? Gs.tXs : Gs.tSm, color: head ? k.textMuted : k.text, fontWeight: bold ? FontWeight.w800 : FontWeight.w400)),
      );
}

class _PerPerson extends ConsumerWidget {
  const _PerPerson({required this.session, required this.ledger, required this.symbol});
  final SessionDoc session;
  final Ledger ledger;
  final String symbol;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final users = ref.watch(usersByIdProvider);
    final uids = [for (final e in ledger.shares.entries) if (e.value.total > 0 || (ledger.paid[e.key] ?? 0) > 0) e.key];
    return BillCard(
      title: t('perPerson'),
      child: Column(children: [
        for (final u in uids)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(children: [
              BillAvatar(u, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${plainUserName(users[u])}${session.players.contains(u) ? '' : ' (${t('notPlaying')})'}', style: TextStyle(color: k.text)),
                  if ((ledger.paid[u] ?? 0) > 0) Text('${t('paidOut')} ${fmtLak(ledger.paid[u], symbol)}', style: TextStyle(fontSize: Gs.tXs, color: k.accent)),
                  Text(
                    [
                      if (ledger.shares[u]!.court != 0) 'court ${fmtLak(ledger.shares[u]!.court, symbol)}',
                      if (ledger.shares[u]!.shuttle != 0) 'cocks ${fmtLak(ledger.shares[u]!.shuttle, symbol)}',
                      if (ledger.shares[u]!.other != 0) 'other ${fmtLak(ledger.shares[u]!.other, symbol)}',
                      if (ledger.shares[u]!.dinner != 0) 'dinner ${fmtLak(ledger.shares[u]!.dinner, symbol)}',
                    ].join(' + '),
                    style: TextStyle(fontSize: Gs.tXs, color: k.textMuted),
                  ),
                ]),
              ),
              Text(fmtLak(ledger.shares[u]!.total, symbol), style: const TextStyle(fontWeight: FontWeight.w700)),
            ]),
          ),
      ]),
    );
  }
}

/// "Rounded to 1,000: A +1,000 · B -1,000" (js rnd-note)
class _RoundingNote extends StatelessWidget {
  const _RoundingNote({required this.ledger, required this.roundTo, required this.symbol, required this.nameOf});
  final Ledger ledger;
  final int roundTo;
  final String symbol;
  final String Function(String) nameOf;

  @override
  Widget build(BuildContext context) {
    final rnd = ledgerRounding(ledger);
    if (rnd.isEmpty) return const SizedBox.shrink();
    final k = AppTokens.of(context);
    final text = '${t('billRounded', {'n': fmtLak(roundTo, symbol)})} ${rnd.take(3).map((x) => '${nameOf(x.uid)} ${x.diff > 0 ? '+' : '−'}${fmtLak(x.diff.abs(), symbol)}').join(' · ')}';
    return Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(text, key: const ValueKey('roundingNote'), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)));
  }
}

/// Copy the text for the group chat, with a preview (js copyMessengerFromPreview)
class _MessengerBox extends ConsumerWidget {
  const _MessengerBox({required this.session});
  final SessionDoc session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final users = ref.watch(usersByIdProvider);
    final money = ref.watch(groupMoneyProvider);
    final text = buildMessengerText(session, nameOf: (u) => users[u]?.displayName.isNotEmpty == true ? users[u]!.displayName : '?', symbol: money.symbol, roundTo: money.roundTo);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      KeyedSubtree(
        key: const ValueKey('copyMessenger'),
        child: GsButton(
          kind: GsButtonKind.share,
          icon: 'share',
          label: t('copyMessenger'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (context.mounted) billToast(context, t('copied'));
          },
        ),
      ),
      Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          trailing: Transform.rotate(angle: 1.5708, child: GsIcon('chevron', size: 16, color: k.textMuted)),
          title: Text(t('msgPreview'), style: TextStyle(fontSize: Gs.tSm, color: k.textSecondary)),
          children: [Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rMd)), child: SelectableText(text, key: const ValueKey('messengerPreview'), style: const TextStyle(fontSize: 13, height: 1.35)))],
        ),
      ),
    ]);
  }
}
