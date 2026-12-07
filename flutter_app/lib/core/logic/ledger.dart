/// Port of js/sessions.js lines 31-235 (computeLedger and the cost helpers). The web file is the
/// source of truth; test/core/ledger_parity_test.dart checks this port against fixtures made by the
/// web code itself (tool/make_fixtures.js). Same operation order everywhere, so floating point
/// results are identical.
library;

import '../constants.dart' as k;
import '../models/field_utils.dart';
import '../models/play_models.dart';
import 'js_compat.dart';

/// What a transfer is made of: one line of the owes matrix
class LedgerItem {
  const LedgerItem(this.kind, this.label, this.amount);

  /// court | shuttle | other | dinner
  final String kind;
  final String label;
  final double amount;
}

/// One person's share of the bill by kind
class LedgerShare {
  double court = 0;
  double shuttle = 0;
  double other = 0;
  double dinner = 0;
  double total = 0;
}

class LedgerTotals {
  double court = 0;
  double shuttle = 0;
  double other = 0;
  double dinner = 0;
  double grand = 0;
  double gross = 0;
  double discount = 0;
}

/// `from` pays `to` [amount] (rounded to roundTo); [exact] is the unrounded net
class LedgerTransfer {
  const LedgerTransfer({
    required this.from,
    required this.to,
    required this.amount,
    required this.exact,
    required this.items,
    required this.minus,
    required this.key,
  });
  final String from;
  final String to;
  final double amount;
  final double exact;

  /// What `from` owes `to`
  final List<LedgerItem> items;

  /// What `to` owes `from`, deducted
  final List<LedgerItem> minus;

  /// "from__to": the key of session.settled
  final String key;
}

class Ledger {
  const Ledger({required this.shares, required this.paid, required this.transfers, required this.totals, required this.received});
  final Map<String, LedgerShare> shares;
  final Map<String, double> paid;
  final List<LedgerTransfer> transfers;
  final LedgerTotals totals;

  /// receiver -> sum of rounded transfers they receive
  final Map<String, double> received;
}

/// js discountOf: `{type: "amount" | "percent", value}` on a gross total
double discountOf(Map<String, dynamic>? d, double gross) {
  if (d == null) return 0;
  final value = d['value'];
  if (value is! num || !(value > 0) || !(gross > 0)) return 0;
  final v = d['type'] == 'percent' ? gross * (value > 100 ? 100 : value) / 100 : value.toDouble();
  final r = jsRound(v);
  return gross < r ? gross : r;
}

bool _truthyNum(Object? v) => v is num && v != 0 && !v.isNaN;

String? _payer(Object? v) => v is String && v.isNotEmpty ? v : null;

/// js computeLedger. [s] is the session map ([SessionDoc.raw] works); [roundTo] is the group currency's
/// rounding unit (1000 for LAK, 1 for THB and USD; the web ROUND_TO).
Ledger computeLedger(Map<String, dynamic> s, {int roundTo = k.roundTo}) {
  final players = asStrList(s['players']);
  final n = players.length;
  final shares = <String, LedgerShare>{};
  final paid = <String, double>{};
  final owes = <String, Map<String, List<LedgerItem>>>{};

  void ensure(String? uid) {
    if (uid == null || uid.isEmpty) return;
    shares.putIfAbsent(uid, LedgerShare.new);
    paid.putIfAbsent(uid, () => 0);
  }

  for (final p in players) {
    ensure(p);
  }

  final totals = LedgerTotals();

  void addShare(LedgerShare sh, String field, double each) {
    switch (field) {
      case 'court':
        sh.court += each;
      case 'shuttle':
        sh.shuttle += each;
      case 'other':
        sh.other += each;
      case 'dinner':
        sh.dinner += each;
    }
  }

  // Split `amount` equally among `uids`; each of them owes their part to `payer`
  void charge(List<String> uids, double amount, String field, String? payer, String label) {
    if (uids.isEmpty || !_truthyNum(amount)) return;
    final each = amount / uids.length;
    ensure(payer);
    if (payer != null) paid[payer] = paid[payer]! + amount;
    for (final u in uids) {
      ensure(u);
      addShare(shares[u]!, field, each);
      if (payer != null && u != payer) {
        owes.putIfAbsent(u, () => <String, List<LedgerItem>>{}).putIfAbsent(payer, () => <LedgerItem>[]).add(LedgerItem(field, label, each));
      }
    }
  }

  final courtCostRaw = asDouble(s['courtCost']);
  final shuttleTotalRaw = asDouble(s['shuttleTotal']);
  final dinner = s['dinner'] is Map ? asMap(s['dinner']) : null;
  final dinnerTotal = dinner == null ? 0.0 : asDouble(dinner['totalBill']);
  final diners = dinner == null ? <String>[] : asStrList(dinner['diners']);
  final otherCosts = asMapList(s['otherCosts']);

  // Discount on the whole bill: every cost is lowered by the same share
  var gross = courtCostRaw + shuttleTotalRaw + (dinner != null && dinnerTotal > 0 && diners.isNotEmpty ? dinnerTotal : 0);
  for (final oc in otherCosts) {
    final a = asDouble(oc['amount']);
    if (a > 0) gross += a;
  }
  final discount = discountOf(s['discount'] is Map ? asMap(s['discount']) : null, gross);
  final f = gross > 0 ? (gross - discount) / gross : 1.0;

  // Court
  final courtCost = courtCostRaw * f;
  if (courtCost > 0 && n > 0) {
    charge(players, courtCost, 'court', _payer(s['courtPayer']), '');
    totals.court = courtCost;
  }

  // Shuttlecocks
  final shuttleTotal = shuttleTotalRaw * f;
  if (shuttleTotal > 0 && n > 0) {
    charge(players, shuttleTotal, 'shuttle', _payer(s['shuttlePayer']), '');
    totals.shuttle = shuttleTotal;
  }

  // Other costs (water, drinks ...): shared by everyone or for one person
  for (final oc in otherCosts) {
    final amt = asDouble(oc['amount']) * f;
    if (amt <= 0) continue;
    final forUid = _payer(oc['forUid']);
    charge(forUid != null ? [forUid] : players, amt, 'other', _payer(oc['paidBy']), asStr(oc['desc']));
    totals.other += amt;
  }

  // Dinner
  if (dinner != null && dinnerTotal > 0 && diners.isNotEmpty) {
    charge(diners, dinnerTotal * f, 'dinner', _payer(dinner['paidBy']), '');
    totals.dinner = dinnerTotal * f;
  }

  totals.grand = totals.court + totals.shuttle + totals.other + totals.dinner;
  totals.gross = gross;
  totals.discount = discount;
  for (final sh in shares.values) {
    sh.total = sh.court + sh.shuttle + sh.other + sh.dinner;
  }

  // Each person pays each payer directly for what they used. When two people owe each other,
  // the smaller side is deducted from the larger one.
  double sum(List<LedgerItem> list) {
    var t = 0.0;
    for (final it in list) {
      t += it.amount;
    }
    return t;
  }

  final transfers = <LedgerTransfer>[];
  final seen = <String>{};
  for (final x in owes.keys) {
    for (final y in owes[x]!.keys) {
      final pairKey = x.compareTo(y) < 0 ? '$x|$y' : '$y|$x';
      if (seen.contains(pairKey)) continue;
      seen.add(pairKey);

      final xy = owes[x]?[y] ?? const <LedgerItem>[];
      final yx = owes[y]?[x] ?? const <LedgerItem>[];
      final net = sum(xy) - sum(yx);
      if (net.abs() < roundTo / 2) continue;
      final from = net > 0 ? x : y;
      final to = net > 0 ? y : x;
      transfers.add(LedgerTransfer(
        from: from,
        to: to,
        amount: jsRound(net.abs() / roundTo) * roundTo,
        exact: net.abs(),
        items: net > 0 ? xy : yx,
        minus: net > 0 ? yx : xy,
        key: '${from}__$to',
      ));
    }
  }

  // Group by receiver (largest first), then by receiver name order, then biggest payment first
  final received = <String, double>{};
  for (final tr in transfers) {
    received[tr.to] = (received[tr.to] ?? 0) + tr.amount;
  }
  final sorted = stableSorted<LedgerTransfer>(transfers, (a, b) {
    final r = signOf(received[b.to]! - received[a.to]!);
    if (r != 0) return r;
    final l = localeCompare(a.to, b.to);
    if (l != 0) return l;
    return signOf(b.amount - a.amount);
  });

  return Ledger(shares: shares, paid: paid, transfers: sorted, totals: totals, received: received);
}

/// Ledger of a [SessionDoc] in the group's currency
Ledger computeLedgerFor(SessionDoc s, {int roundTo = k.roundTo}) => computeLedger(s.toMap(), roundTo: roundTo);

/// js ledgerRounding: who is off by 1 or more because transfers are rounded. Largest first.
class RoundingDiff {
  const RoundingDiff(this.uid, this.diff);
  final String uid;
  final double diff;
}

List<RoundingDiff> ledgerRounding(Ledger l) {
  final implied = <String, double>{};
  for (final tr in l.transfers) {
    implied[tr.from] = (implied[tr.from] ?? 0) - tr.amount;
    implied[tr.to] = (implied[tr.to] ?? 0) + tr.amount;
  }
  final uids = <String>[...l.paid.keys];
  for (final u in l.shares.keys) {
    if (!uids.contains(u)) uids.add(u);
  }
  final out = <RoundingDiff>[];
  for (final u in uids) {
    final ideal = (l.paid[u] ?? 0) - (l.shares[u]?.total ?? 0);
    final d = jsRound((implied[u] ?? 0) - ideal);
    if (d.abs() >= 1) out.add(RoundingDiff(u, d));
  }
  return stableSorted<RoundingDiff>(out, (a, b) => signOf(b.diff.abs() - a.diff.abs()));
}

/// js openTransfers: transfers of a calculated session that are not marked as paid yet
List<LedgerTransfer> openTransfers(Map<String, dynamic> s, {int roundTo = k.roundTo}) {
  if (s['calculated'] != true) return const <LedgerTransfer>[];
  final settled = asMap(s['settled']);
  return [
    for (final tr in computeLedger(s, roundTo: roundTo).transfers)
      if (!_settledTruthy(settled[tr.key])) tr,
  ];
}

bool _settledTruthy(Object? v) => v == true || (v is num && v != 0) || (v is String && v.isNotEmpty) || v is Map || v is List;

const Map<String, String> _ledgerIcons = {
  'court': '\u{1F3DF}️',
  'shuttle': '\u{1FAB6}',
  'other': '\u{1F964}',
  'dinner': '\u{1F37D}️',
};

/// js transferBreakdown: "court 49,286 + dinner 125,000 - court 42,857" as plain text with the same emoji.
String transferBreakdown(LedgerTransfer tr) {
  List<String> fmt(List<LedgerItem> list) {
    final merged = <String, LedgerItem>{};
    for (final it in list) {
      final key = '${it.kind}|${it.label}';
      final old = merged[key];
      merged[key] = LedgerItem(it.kind, it.label, (old?.amount ?? 0) + it.amount);
    }
    return [
      for (final m in merged.values) '${_ledgerIcons[m.kind]}${m.label.isNotEmpty ? ' ${m.label}' : ''} ${groupThousands(m.amount)}',
    ];
  }

  final plus = fmt(tr.items).join(' + ');
  final minus = fmt(tr.minus);
  return plus + (minus.isNotEmpty ? ' − ${minus.join(' − ')}' : '');
}

// ---------------------------------------------------------------- court price by time of day

int _hm(String? v) {
  final p = (v ?? '').split(':');
  int num0(String s) => int.tryParse(s.trim().replaceFirst(RegExp(r'^\+'), '')) ?? 0;
  return (p.isNotEmpty ? num0(p[0]) : 0) * 60 + (p.length > 1 ? num0(p[1]) : 0);
}

String _hmStr(int m) {
  final x = ((m % 1440) + 1440) % 1440;
  return '${(x ~/ 60).toString().padLeft(2, '0')}:${(x % 60).toString().padLeft(2, '0')}';
}

class CourtPart {
  CourtPart(this.from, this.to, this.hours, this.rate);
  String from;
  String to;
  double hours;
  double rate;
}

class CourtCost {
  const CourtCost(this.cost, this.parts);
  final double cost;

  /// Only for courts that have price periods
  final List<CourtPart>? parts;
}

/// js courtCostFor. [basePrice] is the court's normal price per hour (js courtPrice(court)), [priceBands] the
/// court's `[{from, to, price}]`. Each stretch of the booking is charged at the price of the period it falls in.
CourtCost courtCostFor(double basePrice, List<Map<String, dynamic>> priceBands, String? time, double? duration) {
  final base = basePrice;
  final hours = duration ?? 0;
  final bands = [
    for (final b in priceBands)
      if (asStr(b['from']).isNotEmpty && asStr(b['to']).isNotEmpty && asDouble(b['price']) > 0) b,
  ];
  if (bands.isEmpty || time == null || time.isEmpty || hours <= 0) return CourtCost(jsRound(base * hours), null);
  final start = _hm(time);
  final end = start + jsRound(hours * 60).toInt();
  final spans = <({int f, int e, double price})>[];
  final cuts = <int>[start, end];
  for (final b in bands) {
    final f = _hm(asStr(b['from']));
    var e = _hm(asStr(b['to']));
    if (e <= f) e += 1440;
    for (final o in const [-1440, 0, 1440]) {
      final price = asDouble(b['price']);
      spans.add((f: f + o, e: e + o, price: price));
      for (final x in [f + o, e + o]) {
        if (x > start && x < end) cuts.add(x);
      }
    }
  }
  cuts.sort();
  final parts = <CourtPart>[];
  var cost = 0.0;
  for (var i = 0; i < cuts.length - 1; i++) {
    final a = cuts[i], b2 = cuts[i + 1];
    if (b2 <= a) continue;
    var rate = base;
    for (final sp in spans) {
      if (sp.f <= a && a < sp.e) rate = sp.price;
    }
    cost += rate * (b2 - a) / 60;
    if (parts.isNotEmpty && parts.last.rate == rate) {
      parts.last.to = _hmStr(b2);
      parts.last.hours += (b2 - a) / 60;
    } else {
      parts.add(CourtPart(_hmStr(a), _hmStr(b2), (b2 - a) / 60, rate));
    }
  }
  return CourtCost(jsRound(cost), parts);
}

/// js courtPartsText: "17:00-18:00 x 100,000 + 18:00-19:00 x 120,000"
String courtPartsText(List<CourtPart>? parts) =>
    (parts ?? const <CourtPart>[]).map((p) => '${p.from}–${p.to} × ${groupThousands(p.rate)}').join(' + ');
