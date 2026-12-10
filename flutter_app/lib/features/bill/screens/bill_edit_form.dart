// Cost form of a session (js startEditSession / renderEditForm / saveSessionCosts): court, players, cocks, other costs,
// dinner, discount, summary, "Calculate split" with a preview before the bill goes out.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

import '../_contracts.dart';
import '../logic/format.dart';
import '../logic/session_logic.dart';
import '../state/bill_providers.dart';
import '../state/flows.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

class BillEditForm extends ConsumerStatefulWidget {
  const BillEditForm({super.key, required this.session, required this.edit, required this.onClose, required this.onDeleted});
  final SessionDoc session;
  final BillEdit edit;
  final VoidCallback onClose;
  final VoidCallback onDeleted;

  @override
  ConsumerState<BillEditForm> createState() => _State();
}

class _State extends ConsumerState<BillEditForm> {
  BillEdit get e => widget.edit;
  bool saving = false;
  late final Map<String, dynamic> _initial;  // snapshot of the form when it opened

  @override
  void initState() {
    super.initState();
    _initial = e.snapshot();
  }

  /// js courtNumbers: "Court 3" / "Court C" labels for a court with n courts
  List<String> _courtNumbers(CourtDoc? c) {
    final n = (c?.courtsCount ?? 0) > 30 ? 30 : (c?.courtsCount ?? 0);
    final letter = c?.raw['courtLabels'] == 'letter';
    return [for (var i = 0; i < n; i++) letter ? String.fromCharCode(65 + i) : '${i + 1}'];
  }

  Map<String, dynamic> _data() {
    final look = ref.read(courtLookupProvider);
    final court = look.find(e.courtId);
    return editToSessionData(e, court: court, priceOf: look.price, current: widget.session, roundTo: ref.read(groupMoneyProvider).roundTo);
  }

  List<String> _pickable() {
    final roster = ref.read(rosterProvider);
    return [for (final u in roster) u.id, for (final p in e.players) if (!roster.any((u) => u.id == p)) p];
  }

  String _defaultPayer(String key) {
    final g = ref.read(currentGroupProvider);
    final uid = key == 'court' ? g?.defaultCourtPayer ?? '' : g?.defaultShuttlePayer ?? '';
    return uid.isNotEmpty && e.players.contains(uid) ? uid : '';
  }

  void _togglePlayer(String uid) => setState(() {
        if (e.players.contains(uid)) {
          e.players.remove(uid);
          if (e.courtPayer == uid) e.courtPayer = '';
          if (e.shuttlePayer == uid) e.shuttlePayer = '';
        } else {
          e.players.add(uid);
          if (e.courtPayer.isEmpty) e.courtPayer = _defaultPayer('court');
          if (e.shuttlePayer.isEmpty) e.shuttlePayer = _defaultPayer('shuttle');
        }
      });

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final s = widget.session;
    final actor = ref.watch(actorProvider);
    final money = ref.watch(groupMoneyProvider);
    final look = ref.watch(courtLookupProvider);
    final users = ref.watch(usersByIdProvider);
    final canDetails = actor.canEditSessionDetails(s), canBill = actor.canEditBill(s);
    final sym = money.symbol;
    final data = _data();
    final court = look.find(e.courtId);
    final nums = _courtNumbers(court);
    final pickable = _pickable();
    final dinner = e.dinner;

    Widget lock(bool allowed, Widget child) => allowed ? child : Opacity(opacity: .5, child: IgnorePointer(child: child));
    Widget payerPicker({required String label, required String value, required List<String> from, required ValueChanged<String> onPick, Key? key}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FieldLabel(label),
          DropdownButtonFormField<String>(
            key: key ?? ValueKey('payer_${label}_$value'),
            isExpanded: true,
            initialValue: from.contains(value) ? value : '',
            icon: dropChevron(k.textSecondary),
            dropdownColor: k.card,
            borderRadius: BorderRadius.circular(Gs.rMenu),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: k.text, fontSize: Gs.tMd),
            decoration: const InputDecoration(contentPadding: EdgeInsets.symmetric(horizontal: Gs.s3, vertical: 13)),
            items: [
              DropdownMenuItem(value: '', child: Text(t('selectPayer'))),
              for (final u in from) DropdownMenuItem(value: u, child: Text(plainUserName(users[u]))),
            ],
            onChanged: (v) => onPick(v ?? ''),
          ),
        ]);

    final courtParts = data['courtParts'];
    final courtLine = courtParts is List && courtParts.isNotEmpty
        ? courtPartsText([for (final p in courtParts) CourtPart(asStr((p as Map)['from']), asStr(p['to']), asDouble(p['hours']), asDouble(p['rate']))])
        : '${fmtHours(e.duration)} × ${fmtLak(data['pricePerHour'] as num, sym)}';

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!canDetails || !canBill)
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(children: [GsIcon('lock', size: 14, color: k.textMuted), const SizedBox(width: 6), Expanded(child: Text(t(canBill ? 'onlyBillEditable' : 'onlyDetailsEditable'), style: TextStyle(color: k.textMuted, fontSize: Gs.tXs)))])),
      // ---- when and where
      BillCard(
        title: t('courtDetails'),
        icon: 'calendar',
        child: Column(children: [
          lock(canDetails, Column(children: [
            Row(children: [
              Expanded(child: DateField(label: t('date'), value: e.date, onChanged: (v) => setState(() => e.date = v))),
              const SizedBox(width: 12),
              Expanded(child: TimeField(label: t('startTime'), value: e.time, onChanged: (v) => setState(() => e.time = v))),
            ]),
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                flex: 2,
                child: CourtField(
                  value: e.courtId,
                  onChanged: (v) => setState(() {
                    if (e.courtId != v) e.courtNos = [];
                    e.courtId = v;
                    final c = look.find(v);
                    if (c != null) e.pricePerHour = look.price(c);
                  }),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: DurationField(value: e.duration, onChanged: (v) => setState(() => e.duration = v))),
            ]),
            if (nums.isNotEmpty) ...[
              const SizedBox(height: 12),
              Align(alignment: Alignment.centerLeft, child: Text(t('bookedCourts'), style: TextStyle(fontSize: Gs.tXs, color: k.textSecondary))),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(spacing: 8, children: [
                  for (final n in nums)
                    FilterChip(
                      label: Text(n),
                      selected: e.courtNos.contains(n),
                      onSelected: (_) => setState(() {
                        e.courtNos.contains(n) ? e.courtNos.remove(n) : e.courtNos.add(n);
                        e.courtNos.sort((a, b) => nums.indexOf(a).compareTo(nums.indexOf(b)));
                      }),
                    ),
                ]),
              ),
            ],
          ])),
          const SizedBox(height: 10),
          Align(alignment: Alignment.centerLeft, child: Text.rich(TextSpan(children: [TextSpan(text: '$courtLine = '), TextSpan(text: fmtLak(data['courtCost'] as num, sym), style: TextStyle(fontWeight: FontWeight.w800, color: k.accent))]), key: const ValueKey('courtCostDisplay'))),
          const SizedBox(height: 10),
          lock(canBill, payerPicker(label: t('courtPayer'), value: e.courtPayer, from: e.players, onPick: (v) => setState(() => e.courtPayer = v), key: const ValueKey('courtPayer'))),
          _receipt('court', e.courtReceipt, (v) => e.courtReceipt = v),
        ]),
      ),
      // ---- players
      lock(
        canDetails,
        BillCard(
          title: '${t('players')} (${e.players.length})',
          icon: 'users',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 8, children: [for (final u in pickable) PersonChip(u, selected: e.players.contains(u), onTap: () => _togglePlayer(u))]),
            const SizedBox(height: 6),
            Text(t('payerHint'), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)),
          ]),
        ),
      ),
      // ---- shuttlecocks and the rest of the costs: bill editors only
      lock(canBill, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _shuttleCard(k, sym, data, payerPicker),
        _otherCard(k, sym, users, pickable),
        _dinnerCard(k, sym, users, pickable, dinner, payerPicker),
        _discountCard(k, sym),
      ])),
      // ---- summary
      BillCard(title: t('total'), child: _summary(k, sym, data)),
      keyedBtn('calculateSplit', t('calculateSplit'), saving ? null : _save),
      const SizedBox(height: 8),
      keyedBtn('cancelEdit', t('cancel'), saving ? null : _cancel, kind: GsButtonKind.secondary),
      if (!s.calculated && actor.canDeleteSession(s))
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: keyedBtn('deleteFromForm', t('deleteSession'), () async {
            if (await deleteSessionFlow(context, ref, s)) widget.onDeleted();
          }, kind: GsButtonKind.danger),
        ),
    ]);
  }

  /// js _receiptFieldHtml: the stored photo with a remove button, or the dashed "Attach bill photo" button
  Widget _receipt(String key, String? url, void Function(String?) set, {bool label = false}) {
    if (url != null && url.isNotEmpty) return KeyedSubtree(key: ValueKey('receipt_$key'), child: _receiptRow(url, () => setState(() => set(null))));
    if (ref.watch(receiptPortProvider) == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Align(alignment: Alignment.centerLeft, child: ReceiptAttachButton(key: ValueKey('attach_$key'), onPicked: (v) => setState(() => set(v)))),
    );
  }

  Widget _receiptRow(String url, VoidCallback onRemove) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(children: [
          BillImage(url, width: 64, height: 64, zoom: true),
          const SizedBox(width: 8),
          Text(t('receipt')),
          const Spacer(),
          MiniIconButton(tooltip: t('removeReceipt'), icon: 'close', onTap: onRemove),
        ]),
      );

  // ------------------------------------------------------------------ shuttlecocks
  Widget _shuttleCard(AppTokens k, String sym, Map<String, dynamic> data, Widget Function({required String label, required String value, required List<String> from, required ValueChanged<String> onPick, Key? key}) payerPicker) {
    return BillCard(
      title: '${t('shuttlecocks')}  ${t('splitEqually')}',
      icon: 'shuttle',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < e.shuttlecocks.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${e.shuttlecocks[i]['brand']}'),
                  Text('${fmtLak(asDouble(e.shuttlecocks[i]['price']), sym)} / ${e.shuttlecocks[i]['cocksPerTube']} ${t('cocks')}', style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)),
                ]),
              ),
              MiniIconButton(key: ValueKey('cockMinus_$i'), icon: 'minus', onTap: () => setState(() => e.shuttlecocks[i]['qty'] = (asInt(e.shuttlecocks[i]['qty']) - 1).clamp(0, 9999))),
              SizedBox(width: 32, child: Text('${e.shuttlecocks[i]['qty']}', key: ValueKey('cockQty_$i'), textAlign: TextAlign.center)),
              MiniIconButton(key: ValueKey('cockPlus_$i'), icon: 'plus', onTap: () => setState(() => e.shuttlecocks[i]['qty'] = asInt(e.shuttlecocks[i]['qty']) + 1)),
              SizedBox(
                width: 84,
                child: Text(fmtLak(asDouble(e.shuttlecocks[i]['qty']) / (asDouble(e.shuttlecocks[i]['cocksPerTube']) > 0 ? asDouble(e.shuttlecocks[i]['cocksPerTube']) : 12) * asDouble(e.shuttlecocks[i]['price']), sym), textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              ),
              MiniIconButton(icon: 'close', onTap: () => setState(() => e.shuttlecocks.removeAt(i))),
            ]),
          ),
        keyedBtn('addBrand', '+ ${t('addBrand')}', _addBrand, kind: GsButtonKind.secondary),
        const SizedBox(height: 10),
        payerPicker(label: t('shuttlePayer'), value: e.shuttlePayer, from: e.players, onPick: (v) => setState(() => e.shuttlePayer = v), key: const ValueKey('shuttlePayer')),
        _receipt('shuttle', e.shuttleReceipt, (v) => e.shuttleReceipt = v),
        Padding(padding: const EdgeInsets.only(top: 8), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(t('shuttleTotal')), Text(fmtLak(data['shuttleTotal'] as num, sym), style: TextStyle(fontWeight: FontWeight.w800, color: k.accent))])),
      ]),
    );
  }

  Future<void> _addBrand() async {
    final brands = ref.read(brandsProvider);
    if (brands.isEmpty) {
      billToast(context, t('addBrandsFirst'));
      return;
    }
    final sym = ref.read(groupMoneyProvider).symbol;
    var picked = brands.first.id;
    var qty = 1;
    final ok = await showGsSheet<bool>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => GsSheet(
          align: CrossAxisAlignment.stretch,
          child: Padding(
            padding: EdgeInsets.zero,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(t('addBrand'), textAlign: TextAlign.center, style: GsText.sheetTitle.copyWith(color: AppTokens.of(ctx).text)),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: picked,
                decoration: InputDecoration(labelText: t('selectBrand')),
                items: [for (final b in brands) DropdownMenuItem(value: b.id, child: Text('${b.name} (${fmtLak(b.price, sym)} / ${b.cocksPerTube})'))],
                onChanged: (v) => set(() => picked = v ?? picked),
              ),
              const SizedBox(height: 12),
              InputDecorator(
                decoration: InputDecoration(labelText: t('cocksUsed')),
                child: Row(children: [
                  MiniIconButton(icon: 'minus', onTap: qty > 1 ? () => set(() => qty--) : null),
                  Expanded(child: Text('$qty', textAlign: TextAlign.center, key: const ValueKey('brandQty'))),
                  MiniIconButton(icon: 'plus', onTap: () => set(() => qty++)),
                ]),
              ),
              const SizedBox(height: 16),
              keyedBtn('brandAdd', t('add'), () => Navigator.of(ctx).pop(true)),
            ]),
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final brand = brands.firstWhere((b) => b.id == picked);
    setState(() {
      for (final x in e.shuttlecocks) {
        if (x['brand'] == brand.name) {
          x['qty'] = asInt(x['qty']) + qty;
          return;
        }
      }
      e.shuttlecocks.add({'brand': brand.name, 'qty': qty, 'price': brand.price, 'cocksPerTube': brand.cocksPerTube});
    });
  }

  // ------------------------------------------------------------------ other costs
  Widget _otherCard(AppTokens k, String sym, Map<String, UserDoc> users, List<String> pickable) {
    return BillCard(
      title: t('otherCosts'),
      icon: 'other',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t('otherCostHint'), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)),
        for (var i = 0; i < e.otherCosts.length; i++) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${e.otherCosts[i]['desc']}'),
                  Text('${plainUserName(users[e.otherCosts[i]['paidBy']])} • ${e.otherCosts[i]['forUid'] != null ? '${t('for')} ${plainUserName(users[e.otherCosts[i]['forUid']])}' : t('everyone')}', style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)),
                ]),
              ),
              Text(fmtLak(asDouble(e.otherCosts[i]['amount']), sym), style: const TextStyle(fontWeight: FontWeight.w700)),
              MiniIconButton(icon: 'close', onTap: () => setState(() => e.otherCosts.removeAt(i))),
            ]),
          ),
          _receipt('other$i', asStrOrNull(e.otherCosts[i]['receipt']), (v) => e.otherCosts[i]['receipt'] = v),
        ],
        keyedBtn('addOther', '+ ${t('addOtherCost')}', () => _addOther(pickable), kind: GsButtonKind.secondary),
      ]),
    );
  }

  Future<void> _addOther(List<String> pickable) async {
    if (e.players.isEmpty) {
      billToast(context, t('selectPlayersFirst'));
      return;
    }
    final me = ref.read(currentUidProvider) ?? '';
    final users = ref.read(usersByIdProvider);
    final sym = ref.read(groupMoneyProvider).symbol;
    var desc = '';
    var amount = 0.0;
    var paidBy = pickable.contains(me) ? me : '';
    String? forUid;
    String? pending;
    final result = await showGsSheet<Map<String, dynamic>>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => GsSheet(
          align: CrossAxisAlignment.stretch,
          child: Padding(
            padding: EdgeInsets.zero,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(t('addOtherCost'), textAlign: TextAlign.center, style: GsText.sheetTitle.copyWith(color: AppTokens.of(ctx).text)),
                const SizedBox(height: 12),
                TextField(key: const ValueKey('ocDesc'), decoration: InputDecoration(labelText: t('description'), hintText: t('otherCostPlaceholder')), onChanged: (v) => desc = v),
                const SizedBox(height: 12),
                MoneyField(fieldKey: const ValueKey('ocAmount'), label: '${t('amount')} ($sym)', value: 0, onChanged: (v) => amount = v),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const ValueKey('ocPaidBy'),
                  isExpanded: true,
                  initialValue: paidBy,
                  decoration: InputDecoration(labelText: t('paidBy')),
                  items: [DropdownMenuItem(value: '', child: Text(t('selectPayer'))), for (final u in pickable) DropdownMenuItem(value: u, child: Text(plainUserName(users[u])))],
                  onChanged: (v) => set(() => paidBy = v ?? ''),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const ValueKey('ocFor'),
                  isExpanded: true,
                  initialValue: forUid ?? '',
                  decoration: InputDecoration(labelText: t('splitBetween')),
                  items: [
                    DropdownMenuItem(value: '', child: Text('${t('everyone')} (÷${e.players.length})')),
                    for (final u in e.players) DropdownMenuItem(value: u, child: Text('${t('only')} ${plainUserName(users[u])}')),
                  ],
                  onChanged: (v) => set(() => forUid = (v == null || v.isEmpty) ? null : v),
                ),
                const SizedBox(height: 12),
                if (ref.read(receiptPortProvider) != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (pending != null) ...[BillImage(pending!, width: 64, height: 64, zoom: true), const SizedBox(width: 8)],
                      ReceiptAttachButton(key: const ValueKey('ocReceipt'), onPicked: (v) => set(() => pending = v)),
                    ]),
                  ),
                const SizedBox(height: 16),
                keyedBtn('ocAdd', t('add'), () {
                  if (desc.trim().isEmpty || amount <= 0 || paidBy.isEmpty) {
                    billToast(ctx, t('fillAllFields'));
                    return;
                  }
                  Navigator.of(ctx).pop({'desc': desc.trim(), 'amount': amount, 'paidBy': paidBy, 'forUid': forUid, 'receipt': pending});
                }),
              ]),
            ),
          ),
        ),
      ),
    );
    if (result != null && mounted) setState(() => e.otherCosts.add(result));
  }

  // ------------------------------------------------------------------ dinner
  Widget _dinnerCard(AppTokens k, String sym, Map<String, UserDoc> users, List<String> pickable, Map<String, dynamic>? d, Widget Function({required String label, required String value, required List<String> from, required ValueChanged<String> onPick, Key? key}) payerPicker) {
    final restaurant = ref.watch(dinnerRestaurantFieldBuilderProvider);
    return BillCard(
      title: t('dinnerBill'),
      icon: 'dinner',
      child: d == null
          ? keyedBtn('addDinner', '+ ${t('addDinner')}', () => setState(() {
                final yes = dinnerYes(widget.session);
                e.dinner = {'totalBill': 0.0, 'paidBy': '', 'diners': yes.isNotEmpty ? yes : [...e.players], 'receiptUrl': null, 'restaurantId': '', 'restaurantName': ''};
              }), kind: GsButtonKind.secondary)
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              MoneyField(fieldKey: const ValueKey('dinnerTotal'), label: '${t('totalBill')} ($sym)', value: asDouble(d['totalBill']), onChanged: (v) => setState(() => d['totalBill'] = v)),
              const SizedBox(height: 12),
              payerPicker(label: t('dinnerPayer'), value: asStr(d['paidBy']), from: pickable, onPick: (v) => setState(() => d['paidBy'] = v), key: const ValueKey('dinnerPayer')),
              if (restaurant != null) Padding(padding: const EdgeInsets.only(top: 12), child: restaurant(context, d, (id, name) => setState(() {
                    d['restaurantId'] = id;
                    d['restaurantName'] = name;
                  }))),
              const SizedBox(height: 12),
              Text(t('selectDiners'), style: TextStyle(fontSize: Gs.tXs, color: k.textSecondary)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final u in pickable)
                  PersonChip(u, selected: asStrList(d['diners']).contains(u), onTap: () => setState(() {
                        final l = [...asStrList(d['diners'])];
                        l.contains(u) ? l.remove(u) : l.add(u);
                        d['diners'] = l;
                      })),
              ]),
              _receipt('dinner', asStrOrNull(d['receiptUrl']), (v) => d['receiptUrl'] = v, label: true),
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerLeft, child: keyedBtn('removeDinner', t('removeDinner'), () => setState(() => e.dinner = null), kind: GsButtonKind.danger, expand: false)),
            ]),
    );
  }

  // ------------------------------------------------------------------ discount
  Widget _discountCard(AppTokens k, String sym) {
    return BillCard(
      title: '${t('discount')} (${t('optional')})',
      icon: 'percent',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SegRow<String>(
          options: [('none', t('discountNone')), ('amount', sym), ('percent', '%')],
          value: e.discountType,
          onChanged: (v) => setState(() {
            e.discountValue = v == e.discountType ? e.discountValue : 0;
            e.discountType = v;
          }),
        ),
        if (e.discountType == 'amount') Padding(padding: const EdgeInsets.only(top: 10), child: MoneyField(key: const ValueKey('discAmount'), value: e.discountValue, onChanged: (v) => setState(() => e.discountValue = v))),
        if (e.discountType == 'percent')
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: TextFormField(
              key: const ValueKey('discPercent'),
              initialValue: e.discountValue > 0 ? numStr(e.discountValue) : '',
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(hintText: '0', suffixText: '%'),
              onChanged: (v) => setState(() => e.discountValue = double.tryParse(v) ?? 0),
            ),
          ),
        if (e.discountType != 'none') Padding(padding: const EdgeInsets.only(top: 6), child: Text(t('discountHint'), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted))),
      ]),
    );
  }

  // ------------------------------------------------------------------ summary
  Widget _summary(AppTokens k, String sym, Map<String, dynamic> data) {
    Widget row(IconData ic, String label, num v, {bool accent = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [Icon(ic, size: 16, color: k.textSecondary), const SizedBox(width: 6), Expanded(child: Text(label)), Text(fmtLak(v, sym), style: TextStyle(fontWeight: FontWeight.w700, color: accent ? k.accent : null))]),
        );
    final disc = asDouble(data['discountAmount']);
    final din = data['dinner'] is Map ? asDouble((data['dinner'] as Map)['totalBill']) : 0.0;
    final n = e.players.length;
    return Column(children: [
      row(Icons.sports_tennis, t('court'), data['courtCost'] as num),
      row(Icons.sports, t('shuttlecocks'), data['shuttleTotal'] as num),
      row(Icons.local_drink_outlined, t('otherCosts'), data['otherTotal'] as num),
      row(Icons.restaurant_outlined, t('dinnerBill'), din),
      if (disc > 0) row(Icons.percent, '${t('discount')}${e.discountType == 'percent' ? ' ${numStr(e.discountValue)}%' : ''}', -disc),
      const Divider(),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(t('total'), style: const TextStyle(fontWeight: FontWeight.w700)), Text(fmtLak(data['grandTotal'] as num, sym), key: const ValueKey('editGrand'), style: TextStyle(fontWeight: FontWeight.w800, color: k.accent))]),
      if (n > 0) Align(alignment: Alignment.centerRight, child: Text('${t('courtAndCocksEach', {'n': n})} ${fmtLak((asDouble(data['grandTotal']) - din - asDouble(data['otherTotal'])) / n, sym)}', style: TextStyle(fontSize: Gs.tXs, color: k.textMuted))),
    ]);
  }

  // ------------------------------------------------------------------ save
  /// Leaving the form with changes asks first (in-app sheet); with nothing changed it just closes.
  Future<void> _cancel() async {
    if (!jsonEquals(_initial, e.snapshot())) {
      final leave = await showConfirmSheet(context, title: billText('fl_bill_discardAsk'), yes: billText('fl_bill_discardYes'), no: billText('fl_bill_keepEditing'), danger: true);
      if (!leave || !mounted) return;
    }
    widget.onClose();
  }

  Future<void> _save() async {
    final s = widget.session;
    final actor = ref.read(actorProvider);
    final svc = ref.read(billServiceProvider);
    final money = ref.read(groupMoneyProvider);
    final data = _data();
    final players = asStrList(data['players']);
    if (players.length < 2) return billToast(context, t('needTwoPlayers'));
    if (data['courtId'] == null) return billToast(context, t('selectCourt'));
    final picked = await resolvePlayers(context, ref, s, players);
    if (picked == null || !mounted) return;
    data['players'] = picked.players;
    final by = ref.read(currentUidProvider) ?? '';

    if (!actor.canEditBill(s)) {
      setState(() => saving = true);
      try {
        await svc.saveDetailsOnly(s.id, data, ex: picked.ex);
        await svc.afterPlayers(s, picked.ex, by);
        if (!mounted) return;
        billToast(context, '${t('save')} ✔');
        widget.onClose();
      } catch (err) {
        if (mounted) {
          setState(() => saving = false);
          billToast(context, billErrorText(err));
        }
      }
      return;
    }

    if (asDouble(data['courtCost']) > 0 && data['courtPayer'] == null) return billToast(context, '${t('selectPayer')} — ${t('courtPayer')}');
    if (asDouble(data['shuttleTotal']) > 0 && data['shuttlePayer'] == null) return billToast(context, '${t('selectPayer')} — ${t('shuttlePayer')}');
    final din = data['dinner'];
    if (din is Map) {
      if (asStr(din['paidBy']).isEmpty) return billToast(context, '${t('selectPayer')} — ${t('dinnerPayer')}');
      if (asStrList(din['diners']).isEmpty) return billToast(context, t('selectDiners'));
    }

    // changing a paid amount starts that payment again: say so first
    final keep = keepPaidMarks(s, {...data, 'calculated': true}, roundTo: money.roundTo);
    if (keep.dropped > 0) {
      final ok = await showConfirmSheet(context, title: t('billDropMarks', {'n': keep.dropped}), yes: t('confirm'));
      if (!ok || !mounted) return;
    }
    final go = await _billPreview(data, money);
    if (!go || !mounted) return;
    setState(() => saving = true);
    try {
      final baseBillAt = s.raw['billAt'] is num ? (s.raw['billAt'] as num).toInt() : 0;
      if (await svc.billChangedMeanwhile(s.id, baseBillAt)) {
        if (!mounted) return;
        final replace = await showConfirmSheet(context, title: t('billChangedTitle'), body: t('billChangedBody'), yes: t('billReplace'), danger: true);
        if (!replace) {
          if (mounted) setState(() => saving = false);
          return;
        }
      }
      final port = ref.read(receiptPortProvider);
      final oldRefs = receiptRefsOf(s.raw);
      if (port != null) {
        await storeReceipts(data, port.store, apply: (field, i, r) {
          if (field == 'court') e.courtReceipt = r;
          if (field == 'shuttle') e.shuttleReceipt = r;
          if (field == 'dinner' && e.dinner != null) e.dinner!['receiptUrl'] = r;
          if (field == 'other' && i != null && i < e.otherCosts.length) e.otherCosts[i]['receipt'] = r;
        });
      }
      await svc.publishBill(s, data, ex: picked.ex, roundTo: money.roundTo);
      if (port != null) {
        final now = receiptRefsOf(data);
        await port.discard([for (final r in oldRefs) if (!now.contains(r)) r]);
      }
      await svc.afterPlayers(s, picked.ex, by);
      if (!mounted) return;
      billToast(context, '${t('calculateSplit')} ✔');
      widget.onClose();
    } catch (err) {
      if (mounted) {
        setState(() => saving = false);
        billToast(context, billErrorText(err));
      }
    }
  }

  /// Last look before the bill goes out: who pays whom, one total (js _billPreview)
  Future<bool> _billPreview(Map<String, dynamic> data, GroupMoney money) async {
    final l = computeLedger(data, roundTo: money.roundTo);
    final sym = money.symbol;
    final res = await showGsSheet<bool>(
      context,
      builder: (ctx) {
        final k = AppTokens.of(ctx);
        return GsSheet(
          align: CrossAxisAlignment.stretch,
          child: Padding(
            padding: EdgeInsets.zero,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(t('billPreviewTitle'), textAlign: TextAlign.center, style: GsText.sheetTitle.copyWith(color: k.text)),
                const SizedBox(height: 12),
                Center(child: Text(fmtLak(l.totals.grand, sym), key: const ValueKey('previewTotal'), style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: k.accent))),
                const SizedBox(height: 8),
                if (l.transfers.isEmpty) Text(t('billNoTransfers'), style: TextStyle(color: k.textMuted)),
                for (final tr in l.transfers)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      Expanded(child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [PersonChip(tr.from, size: 22), GsIcon('next', size: 14, color: AppTokens.of(context).textMuted), PersonChip(tr.to, size: 22)])),
                      Text(fmtLak(tr.amount, sym), style: const TextStyle(fontWeight: FontWeight.w700)),
                    ]),
                  ),
                const SizedBox(height: 8),
                Text(t('billRounded', {'n': fmtLak(money.roundTo, sym)}), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)),
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(child: GsButton(kind: GsButtonKind.secondary, label: t('cancel'), onPressed: () => Navigator.of(ctx).pop(false))),
                  const SizedBox(width: Gs.s3),
                  Expanded(child: keyedBtn('publishBill', t('publishBill'), () => Navigator.of(ctx).pop(true))),
                ]),
              ]),
            ),
          ),
        );
      },
    );
    return res ?? false;
  }
}
