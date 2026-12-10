/// Port of the pure parts of js/sessions.js, js/payments.js and js/games.js (sessionStep, myOweOn):
/// session status, the cost form to session data, paid marks, settle, Messenger text, delete cascade helpers.
/// The ledger itself (computeLedger, courtCostFor, ...) is core: lib/core/logic/ledger.dart.
library;

import 'package:godsmash/core/core.dart';

import 'format.dart';
import 'poll_logic.dart';

// ------------------------------------------------------------------ status

enum SesStatus { upcoming, costs, unpaid, settled }

class SessionStatusInfo {
  const SessionStatusInfo(this.key, this.openCount);
  final SesStatus key;

  /// number of unpaid payments (only for [SesStatus.unpaid])
  final int openCount;

  String get label => switch (key) {
        SesStatus.upcoming => t('statusUpcoming'),
        SesStatus.costs => t('needsCosts'),
        SesStatus.unpaid => t('statusWaiting', {'n': openCount}),
        SesStatus.settled => t('settled'),
      };
}

bool _settledTruthy(Object? v) => v == true || (v is num && v != 0) || (v is String && v.isNotEmpty) || v is Map || v is List;

/// js openTransfers for a session
List<LedgerTransfer> openTransfersOf(SessionDoc s, {int roundTo = 1000}) => openTransfers(s.raw, roundTo: roundTo);

/// js sessionStatus
SessionStatusInfo sessionStatus(SessionDoc s, String today, {int roundTo = 1000}) {
  if (!s.calculated) {
    if (s.date.isNotEmpty && s.date.compareTo(today) > 0) return const SessionStatusInfo(SesStatus.upcoming, 0);
    return const SessionStatusInfo(SesStatus.costs, 0);
  }
  final open = openTransfersOf(s, roundTo: roundTo).length;
  return open > 0 ? SessionStatusInfo(SesStatus.unpaid, open) : const SessionStatusInfo(SesStatus.settled, 0);
}

/// js sessionStep: 0 plan, 1 play, 2 pay, 3 done
int sessionStep(SessionDoc s, {int roundTo = 1000}) {
  if (s.status == 'completed') return 3;
  if (!s.calculated) return 1;
  return openTransfersOf(s, roundTo: roundTo).isNotEmpty ? 2 : 3;
}

/// What I still owe for a session (open transfers I pay)
double myOweOn(SessionDoc s, String? me, {int roundTo = 1000}) {
  var t0 = 0.0;
  for (final tr in openTransfersOf(s, roundTo: roundTo)) {
    if (tr.from == me) t0 += tr.amount;
  }
  return t0;
}

/// Number of cocks used in a session
int sessionCocks(SessionDoc s) => s.shuttlecocks.fold<int>(0, (a, c) => a + (c['qty'] is num ? (c['qty'] as num).toInt() : 0));

/// The total of a settled bill, always from the ledger (the stored grandTotal can be stale)
double grandOf(SessionDoc s, {int roundTo = 1000}) => computeLedger(s.raw, roundTo: roundTo).totals.grand;

// ------------------------------------------------------------------ payments page (js payments.js)

class PayGroup {
  PayGroup(this.uid);
  final String uid;
  double total = 0;
  final List<({SessionDoc session, LedgerTransfer transfer})> items = [];
}

class PaymentSummary {
  final Map<String, PayGroup> owe = {};
  final Map<String, PayGroup> owed = {};
  double oweTotal = 0;
  double owedTotal = 0;
  List<PayGroup> get oweSorted => _sorted(owe);
  List<PayGroup> get owedSorted => _sorted(owed);
  static List<PayGroup> _sorted(Map<String, PayGroup> m) => stableSorted<PayGroup>(m.values, (a, b) => signOf(b.total - a.total));
}

/// js myPaymentSummary: every unpaid transfer that involves me
PaymentSummary myPaymentSummary(Iterable<SessionDoc> sessions, String? me, {int roundTo = 1000}) {
  final out = PaymentSummary();
  if (me == null) return out;
  for (final s in sessions) {
    for (final tr in openTransfersOf(s, roundTo: roundTo)) {
      final side = tr.from == me ? out.owe : (tr.to == me ? out.owed : null);
      if (side == null) continue;
      final other = identical(side, out.owe) ? tr.to : tr.from;
      final g = side.putIfAbsent(other, () => PayGroup(other));
      g.total += tr.amount;
      g.items.add((session: s, transfer: tr));
      if (identical(side, out.owe)) {
        out.oweTotal += tr.amount;
      } else {
        out.owedTotal += tr.amount;
      }
    }
  }
  return out;
}

// ------------------------------------------------------------------ sorting and filters (js byLatest, monthsOf)

String sessionSortKey(SessionDoc s) => '${s.date} ${s.time}';

/// Latest first by the play date and time, then by creation time
int byLatestSessions(SessionDoc a, SessionDoc b) {
  final da = sessionSortKey(a), db = sessionSortKey(b);
  if (da != db) return db.compareTo(da);
  return (b.createdAtMs ?? 0).compareTo(a.createdAtMs ?? 0);
}

int byLatestPolls(PollDoc a, PollDoc b) {
  String key(PollDoc p) {
    final n = normalizePoll(p);
    return '${n.date} ${n.time}';
  }

  final da = key(a), db = key(b);
  if (da != db) return db.compareTo(da);
  return (b.createdAtMs ?? 0).compareTo(a.createdAtMs ?? 0);
}

/// Distinct "YYYY-MM" values, newest first
List<String> monthsOf<T>(Iterable<T> items, String? Function(T) dateOf) {
  final seen = <String>{};
  for (final x in items) {
    final d = dateOf(x);
    if (d != null && d.length >= 7) seen.add(d.substring(0, 7));
  }
  return seen.toList()..sort((a, b) => b.compareTo(a));
}

/// "30 days ago" as yyyy-mm-dd (js _daysAgoIso)
String daysAgoIso(int days, [DateTime? now]) => todayIso((now ?? DateTime.now()).subtract(Duration(days: days)));

// ------------------------------------------------------------------ the cost form (js startEditSession, _editToSessionData)

/// State of the cost form
class BillEdit {
  BillEdit({
    required this.date,
    required this.time,
    required this.duration,
    required this.courtId,
    required this.courtNos,
    required this.pricePerHour,
    required this.discountType,
    required this.discountValue,
    required this.players,
    required this.courtPayer,
    required this.shuttlecocks,
    required this.shuttlePayer,
    required this.otherCosts,
    this.courtReceipt,
    this.shuttleReceipt,
    this.dinner,
  });

  String date;
  String time;
  double duration;
  String courtId;
  List<String> courtNos;
  double pricePerHour;

  /// none | amount | percent
  String discountType;
  double discountValue;
  List<String> players;
  String courtPayer;
  List<Map<String, dynamic>> shuttlecocks;
  String shuttlePayer;
  List<Map<String, dynamic>> otherCosts;
  String? courtReceipt;
  String? shuttleReceipt;
  Map<String, dynamic>? dinner;

  /// Every field as plain data (a deep copy), to tell if the form changed
  Map<String, dynamic> snapshot() => deepCopy({
        'date': date,
        'time': time,
        'duration': duration,
        'courtId': courtId,
        'courtNos': courtNos,
        'discountType': discountType,
        'discountValue': discountValue,
        'players': players,
        'courtPayer': courtPayer,
        'shuttlecocks': shuttlecocks,
        'shuttlePayer': shuttlePayer,
        'otherCosts': otherCosts,
        'courtReceipt': courtReceipt,
        'shuttleReceipt': shuttleReceipt,
        'dinner': dinner,
      })! as Map<String, dynamic>;

  /// js startEditSession. [courtId] is the group's own copy of the court when there is one; [defaultCourtPayer] and
  /// [defaultShuttlePayer] are the group's defaults (used only when that person plays).
  factory BillEdit.fromSession(
    SessionDoc s, {
    required String courtId,
    required double pricePerHour,
    String defaultCourtPayer = '',
    String defaultShuttlePayer = '',
  }) {
    String dflt(String uid) => uid.isNotEmpty && s.players.contains(uid) ? uid : '';
    final d = s.discount;
    final din = s.dinner;
    return BillEdit(
      date: s.date.isEmpty ? todayIso() : s.date,
      time: s.time.isEmpty ? '18:00' : s.time,
      duration: s.duration > 0 ? s.duration : 2,
      courtId: courtId,
      courtNos: [for (final n in s.courtNos) '$n'],
      pricePerHour: pricePerHour,
      discountType: d == null ? 'none' : asStr(d['type'], 'none'),
      discountValue: d == null ? 0 : asDouble(d['value']),
      players: [...s.players],
      courtPayer: s.courtPayer.isNotEmpty ? s.courtPayer : dflt(defaultCourtPayer),
      shuttlecocks: [
        for (final x in s.shuttlecocks)
          {
            'brand': x['brand'],
            'qty': asDouble(x['qty']).toInt(),
            'price': asDouble(x['price']),
            'cocksPerTube': asDouble(x['cocksPerTube']) > 0 ? asDouble(x['cocksPerTube']).toInt() : 12,
          },
      ],
      shuttlePayer: s.shuttlePayer.isNotEmpty ? s.shuttlePayer : dflt(defaultShuttlePayer),
      otherCosts: [
        for (final x in s.otherCosts)
          {'desc': x['desc'], 'amount': asDouble(x['amount']), 'paidBy': x['paidBy'], 'forUid': x['forUid'], 'receipt': x['receipt']},
      ],
      courtReceipt: asStrOrNull(s.raw['courtReceipt']),
      shuttleReceipt: asStrOrNull(s.raw['shuttleReceipt']),
      dinner: din == null
          ? null
          : {
              'totalBill': asDouble(din['totalBill']),
              'paidBy': asStr(din['paidBy']),
              'diners': asStrList(din['diners']),
              'receiptUrl': asStrOrNull(din['receiptUrl']),
              'restaurantId': asStr(din['restaurantId']),
              'restaurantName': asStr(din['restaurantName']),
            },
    );
  }
}

bool partsUseful(List<CourtPart>? parts, double base) =>
    parts != null && (parts.length > 1 || (parts.isNotEmpty && parts.first.rate != base));

List<Map<String, dynamic>>? partsToMaps(List<CourtPart>? parts) =>
    parts == null ? null : [for (final p in parts) {'from': p.from, 'to': p.to, 'hours': p.hours, 'rate': p.rate}];

/// js _editToSessionData: the session fields the cost form produces.
/// [court] is the picked court (null = unknown), [current] the session being edited.
Map<String, dynamic> editToSessionData(BillEdit e, {CourtDoc? court, double Function(CourtDoc)? priceOf, SessionDoc? current, int roundTo = 1000}) {
  final pricePerHour = court != null ? (priceOf?.call(court) ?? e.pricePerHour) : e.pricePerHour;
  final cc = court != null
      ? courtCostFor(pricePerHour, court.priceBands, e.time, e.duration)
      : CourtCost(jsRound(pricePerHour * e.duration), null);
  final courtCost = cc.cost;

  final shuttlecocks = <Map<String, dynamic>>[];
  var shuttleTotal = 0.0;
  for (final sc in e.shuttlecocks) {
    final qty = asDouble(sc['qty']);
    if (qty == 0) continue;
    final per = asDouble(sc['cocksPerTube']) > 0 ? asDouble(sc['cocksPerTube']) : 12;
    final price = asDouble(sc['price']);
    final total = jsRound(qty / per * price);
    shuttlecocks.add({'brand': sc['brand'], 'qty': qty.toInt(), 'price': price, 'cocksPerTube': per.toInt(), 'total': total});
    shuttleTotal += total;
  }

  var otherTotal = 0.0;
  for (final oc in e.otherCosts) {
    otherTotal += asDouble(oc['amount']);
  }

  Map<String, dynamic>? dinner;
  final ed = e.dinner;
  if (ed != null && asDouble(ed['totalBill']) > 0) {
    dinner = {
      'totalBill': asDouble(ed['totalBill']),
      'paidBy': asStr(ed['paidBy']),
      'diners': [...asStrList(ed['diners'])],
      'receiptUrl': asStrOrNull(ed['receiptUrl']),
    };
    if (asStr(ed['restaurantId']).isNotEmpty) {
      dinner['restaurantId'] = ed['restaurantId'];
      dinner['restaurantName'] = asStr(ed['restaurantName']);
    }
  }

  final dinnerAmt = dinner == null ? 0.0 : asDouble(dinner['totalBill']);
  final gross = courtCost + shuttleTotal + otherTotal + dinnerAmt;
  final disc = e.discountType != 'none' ? discountOf({'type': e.discountType, 'value': e.discountValue}, gross) : 0.0;

  final out = <String, dynamic>{
    'date': e.date,
    'time': e.time,
    'duration': e.duration,
    'courtId': e.courtId.isEmpty ? null : e.courtId,
    'courtNos': [...e.courtNos],
    'courtName': court?.name ?? current?.courtName,
    'courtLocation': court != null ? (court.location.isEmpty ? null : court.location) : (current?.courtLocation.isEmpty ?? true ? null : current!.courtLocation),
    'pricePerHour': pricePerHour,
    'players': [...e.players],
    'courtCost': courtCost,
    'courtParts': partsUseful(cc.parts, pricePerHour) ? partsToMaps(cc.parts) : null,
    'courtPayer': e.courtPayer.isEmpty ? null : e.courtPayer,
    'shuttlecocks': shuttlecocks,
    'shuttleTotal': shuttleTotal,
    'shuttlePayer': e.shuttlePayer.isEmpty ? null : e.shuttlePayer,
    'courtReceipt': e.courtReceipt,
    'shuttleReceipt': e.shuttleReceipt,
    'otherCosts': [for (final o in e.otherCosts) Map<String, dynamic>.from(o)],
    'otherTotal': otherTotal,
    'dinner': dinner,
    'discount': disc > 0 ? {'type': e.discountType, 'value': e.discountValue} : null,
    'discountAmount': disc,
    'grandTotal': gross - disc,
  };
  // The ledger is the one truth for the total (a dinner with nobody eating, a cost with no players... are not charged)
  out['grandTotal'] = computeLedger({'settled': <String, dynamic>{}, ...out}, roundTo: roundTo).totals.grand;
  return out;
}

/// Paid marks that are still true after an edit: same payment (from + to) and same amount (js _keepPaidMarks)
({Map<String, dynamic> settled, Map<String, dynamic> settledAt, int dropped}) keepPaidMarks(SessionDoc? old, Map<String, dynamic> data, {int roundTo = 1000}) {
  final settled = <String, dynamic>{};
  final settledAt = <String, dynamic>{};
  var dropped = 0;
  if (old == null || !old.calculated) return (settled: settled, settledAt: settledAt, dropped: 0);
  final oldAmt = {for (final tr in computeLedger(old.raw, roundTo: roundTo).transfers) tr.key: tr.amount};
  final now = {for (final tr in computeLedger(data, roundTo: roundTo).transfers) tr.key: tr.amount};
  final at = old.raw['settledAt'] is Map ? old.raw['settledAt'] as Map : const {};
  for (final e in old.settled.entries) {
    if (!_settledTruthy(e.value)) continue;
    if (now[e.key] != null && oldAmt[e.key] == now[e.key]) {
      settled[e.key] = true;
      if (at[e.key] != null && at[e.key] != 0) settledAt[e.key] = at[e.key];
    } else {
      dropped++;
    }
  }
  return (settled: settled, settledAt: settledAt, dropped: dropped);
}

/// Status of a calculated bill: "active" while a payment is open, else "completed"
String billStatus(Map<String, dynamic> data, Map<String, dynamic> settled, {int roundTo = 1000}) =>
    computeLedger(data, roundTo: roundTo).transfers.any((tr) => !_settledTruthy(settled[tr.key])) ? 'active' : 'completed';

/// js settleTransfers: the update (dotted keys) that marks [keys] paid / unpaid on a FRESH session.
/// Writes only the changed keys, so two people marking at the same time do not overwrite each other.
Map<String, dynamic> settleFields(SessionDoc fresh, List<String> keys, bool value, int nowMs, {int roundTo = 1000}) {
  final settled = Map<String, dynamic>.from(fresh.settled);
  final upd = <String, dynamic>{};
  for (final key in keys) {
    if (value) {
      settled[key] = true;
      upd['settled.$key'] = true;
      upd['settledAt.$key'] = nowMs;
    } else {
      settled.remove(key);
      upd['settled.$key'] = FieldOp.delete;
      upd['settledAt.$key'] = FieldOp.delete;
    }
  }
  upd['status'] = billStatus(fresh.raw, settled, roundTo: roundTo);
  return upd;
}

/// js _sesDetailsSave: the fields of the "Edit session" sheet. With [recomputeBill] (the bill was calculated and the editor may
/// edit bills) the court cost follows the new court / time / duration and the discount and total are worked out again.
Map<String, dynamic> detailsToData({
  required SessionDoc s,
  required String date,
  required String time,
  required double duration,
  required CourtDoc court,
  required double price,
  required List<String> players,
  bool recomputeBill = false,
  int roundTo = 1000,
}) {
  final data = <String, dynamic>{
    'date': date,
    'time': time,
    'duration': duration,
    'courtId': court.id,
    'courtName': court.name,
    'courtLocation': court.location.isEmpty ? null : court.location,
    'pricePerHour': price,
    'players': [...players],
  };
  if (recomputeBill) {
    final cc = courtCostFor(price, court.priceBands, time, duration);
    data['courtCost'] = cc.cost;
    data['courtParts'] = partsUseful(cc.parts, price) ? partsToMaps(cc.parts) : null;
    final gross = cc.cost + s.shuttleTotal + s.otherTotal + (s.dinner == null ? 0.0 : asDouble(s.dinner!['totalBill']));
    final disc = discountOf(s.discount, gross);
    data['discountAmount'] = disc;
    if (disc == 0 && s.discount != null) data['discount'] = null;
    data['grandTotal'] = computeLedger({...s.toMap(), ...data}, roundTo: roundTo).totals.grand;
  }
  return data;
}

// ------------------------------------------------------------------ create (js submitNewSession, confirmPoll)

List<Map<String, dynamic>> buildSessionDocs({
  required String uid,
  required String date,
  required String time,
  required double duration,
  required CourtDoc court,
  required double price,
  required List<String> players,
  required String mode,
  required String gameType,
  required String repeat,
  required int repeatN,
  required int nowMs,
}) {
  final weeks = repeatWeeks(repeat, repeatN);
  final series = weeks > 1 ? newSeriesId(nowMs) : null;
  return [
    for (var k = 0; k < weeks; k++)
      {
        'pollId': null,
        'date': addDays(date, 7 * k),
        'time': time,
        'duration': duration,
        'courtId': court.id,
        'courtName': court.name,
        'courtLocation': court.location.isEmpty ? null : court.location,
        'pricePerHour': price,
        'status': 'active',
        'players': [...players],
        'mode': mode,
        'gameType': gameType,
        'calculated': false,
        'createdBy': uid,
        'seriesId': ?series,
      },
  ];
}

/// The session a confirmed poll makes (js confirmPoll). createdAt (server time) and groupId are added by the writer.
Map<String, dynamic> sessionFromPoll(PollDoc poll, NormPoll np, List<String> players, CourtDoc? court, double price, String actingUid) => {
      'pollId': poll.id,
      'date': np.date.isEmpty ? null : np.date,
      'time': np.time.isEmpty ? null : np.time,
      'duration': np.duration > 0 ? np.duration : 2,
      'courtId': np.courtId.isEmpty ? null : np.courtId,
      'courtName': np.courtName.isEmpty ? null : np.courtName,
      'courtLocation': court == null || court.location.isEmpty ? null : court.location,
      'pricePerHour': price,
      'status': 'active',
      'players': players,
      'mode': poll.raw['mode'] is String && (poll.raw['mode'] as String).isNotEmpty ? poll.raw['mode'] : 'competition',
      'gameType': poll.raw['gameType'] is String && (poll.raw['gameType'] as String).isNotEmpty ? poll.raw['gameType'] : 'md',
      'calculated': false,
      'createdBy': poll.createdBy.isNotEmpty ? poll.createdBy : actingUid,
    };

// ------------------------------------------------------------------ delete cascade (js trash.js, sessions.js v241/v260)

const int trashMatchChunk = 200;

/// js trashChunk
List<List<T>> trashChunk<T>(List<T> list, int n) => [for (var i = 0; i < list.length; i += n) list.sublist(i, i + n > list.length ? list.length : i + n)];

/// js cascadeUndoIds: the comma-separated ids for ONE Undo. The session comes back first (the rules look at it),
/// then its poll, record and games.
String cascadeUndoIds(String? sessionId, String? pollId, String? hofId, List<String>? matchIds) =>
    [sessionId, pollId, hofId, ...?matchIds].where((x) => x != null && x.isNotEmpty).join(',');

/// js trashLabelSession
String trashLabelSession(SessionDoc? s) =>
    s == null ? t('sessionsWord') : '${fmtDate(s.date)}${s.time.isNotEmpty ? ' ${s.time}' : ''}${s.courtName.isNotEmpty ? ' · ${s.courtName}' : ''}';

/// What the delete confirm says (js sessionDeleteInfo)
class DeleteInfo {
  const DeleteInfo(this.title, this.detail, this.body, this.yes);
  final String title;
  final String detail;
  final String body;
  final String yes;
}

DeleteInfo sessionDeleteInfo(SessionDoc? s, {required int games, required bool hof, required bool poll}) {
  var detail = s == null ? t('sessionsWord') : '${fmtDate(s.date)}${s.time.isNotEmpty ? ' · ${s.time}' : ''}${s.courtName.isNotEmpty ? ' · ${s.courtName}' : ''}';
  if (s != null && s.hasTournament) detail += ' · ${t('cdTournament')}';
  final lines = <String>[
    if (games > 0) '• ${t('cdMatches', {'n': games})}',
    if (hof) '• ${t('cdHof')}',
    if (poll) '• ${t('cdPoll')}',
  ];
  final body = '${lines.isNotEmpty ? '${t('cdAlso')}\n${lines.join('\n')}\n\n' : ''}${t('cdUndo')}';
  return DeleteInfo(t('cdTitle'), detail, body, t('delete'));
}

// ------------------------------------------------------------------ Messenger text (js buildMessengerText)

String _num(num? v) => groupThousands(jsRound(v ?? 0));

/// [nameOf] gives the plain (unescaped) name of a uid, "?" when unknown
String buildMessengerText(SessionDoc s, {required String Function(String) nameOf, required String symbol, int roundTo = 1000}) {
  final l = computeLedger(s.raw, roundTo: roundTo);
  final players = s.players;
  final settled = s.settled;
  final d = s.date.isEmpty ? null : DateTime.tryParse('${s.date}T00:00:00');
  final weekday = d == null ? '' : '${weekdayShort(d.weekday % 7)} ';
  String who(Iterable<String?> uids) {
    final names = <String>[];
    for (final u in uids) {
      if (u != null && u.isNotEmpty && !names.contains(nameOf(u))) names.add(nameOf(u));
    }
    return names.isEmpty ? '' : ' (${names.join(', ')})';
  }

  final out = <String>[];
  out.add('\u{1F3F8} $weekday${fmtDate(s.date)}');
  if (s.courtName.isNotEmpty) out.add('\u{1F4CD} ${s.courtName}');

  out.add('');
  out.add('\u{1F9FE} ${t('msgCosts')}');
  if (l.totals.court > 0) out.add('${t('court')}${s.duration > 0 ? ' ${fmtHours(s.duration)}' : ''}: ${_num(l.totals.court)}${who([s.courtPayer])}');
  if (l.totals.shuttle > 0) {
    final n = sessionCocks(s);
    out.add('${t('msgCocks')}${n > 0 ? ' ×$n' : ''}: ${_num(l.totals.shuttle)}${who([s.shuttlePayer])}');
  }
  if (l.totals.other > 0) out.add('${t('msgOther')}: ${_num(l.totals.other)}${who([for (final oc in s.otherCosts) asStrOrNull(oc['paidBy'])])}');
  if (l.totals.dinner > 0) out.add('${t('msgDinner')}: ${_num(l.totals.dinner)}${who([asStrOrNull(s.dinner?['paidBy'])])}');
  out.add('\u{1F4B0} ${t('total')}: ${_num(l.totals.grand)} $symbol');

  final byFrom = <String, List<LedgerTransfer>>{};
  final order = <String>[];
  for (final tr in l.transfers) {
    if (!byFrom.containsKey(tr.from)) {
      byFrom[tr.from] = [];
      order.add(tr.from);
    }
    byFrom[tr.from]!.add(tr);
  }
  if (order.isNotEmpty) {
    out.add('');
    out.add('\u{1F4B8} ${t('msgWhoPays')}');
  }
  for (var i = 0; i < order.length; i++) {
    final from = order[i];
    final trs = byFrom[from]!;
    final total = trs.fold<double>(0, (a, tr) => a + tr.amount);
    if (i > 0) out.add('');
    final allPaid = trs.every((tr) => _settledTruthy(settled[tr.key]));
    final mark = allPaid ? '✅ ' : '⬜ ';
    if (trs.length == 1) {
      out.add('$mark${nameOf(from)} ${_num(total)} → ${nameOf(trs[0].to)}');
      continue;
    }
    out.add('$mark${nameOf(from)} ${_num(total)}');
    for (final tr in trs) {
      out.add('     → ${nameOf(tr.to)} ${_num(tr.amount)}${_settledTruthy(settled[tr.key]) && !allPaid ? ' ✅' : ''}');
    }
  }

  final payers = {for (final tr in l.transfers) tr.from};
  final nothing = [for (final u in players) if (!payers.contains(u)) u];
  if (nothing.isNotEmpty) {
    out.add('');
    out.add('\u{1F64C} ${t('msgNothingToPay')}: ${nothing.map(nameOf).join(', ')}');
  }
  return out.join('\n');
}

/// js `_even`: split an amount equally between uids
Map<String, double> evenSplit(List<String> uids, double amount) => {for (final u in uids) u: amount / uids.length};

/// uids that answered "yes" to "Dinner after?"
List<String> dinnerYes(SessionDoc s) => [for (final e in s.dinnerPoll.entries) if (e.value == true) e.key];

/// Poll plan label of a session / poll: "1 Oct 2026 18:00 · Court"
String planLabel(String date, String time, String court) =>
    '${fmtDate(date)}${time.isNotEmpty ? ' $time' : ''}${court.isNotEmpty ? ' · $court' : ''}';

/// js notify.js sessionStartMs: the start of a session in epoch ms (Bangkok wall clock), 0 without a date or time
int sessionStartMs(String date, String time) {
  if (date.isEmpty || time.isEmpty) return 0;
  final d = date.split('-').map(int.tryParse).toList();
  final tm = time.split(':').map(int.tryParse).toList();
  if (d.length < 3 || d.any((x) => x == null) || d[0] == 0 || tm.isEmpty || tm[0] == null) return 0;
  return DateTime.utc(d[0]!, d[1]!, d[2]!, tm[0]!, tm.length > 1 ? tm[1] ?? 0 : 0).millisecondsSinceEpoch - bkkMs;
}


// ------------------------------------------------------------------ receipt photos (js _imgRefsOf, saveSessionCosts)

bool _isRef(Object? v) => v is String && v.startsWith('img:');
bool _isData(Object? v) => v is String && v.startsWith('data:');

/// js _imgRefsOf: every stored photo reference ("img:ID") on one bill
List<String> receiptRefsOf(Map<String, dynamic>? s) {
  if (s == null) return const [];
  final out = <String>[];
  void add(Object? v) {
    if (_isRef(v)) out.add(v as String);
  }

  add(s['courtReceipt']);
  add(s['shuttleReceipt']);
  final d = s['dinner'];
  if (d is Map) add(d['receiptUrl']);
  final oc = s['otherCosts'];
  if (oc is List) {
    for (final x in oc) {
      if (x is Map) add(x['receipt']);
    }
  }
  return out;
}

/// js saveSessionCosts: a photo picked in the form (data URL) is stored as its own document and the bill keeps only
/// the reference. [store] saves one data URL; the map is changed in place (also the form's own copy through [apply]).
Future<void> storeReceipts(Map<String, dynamic> data, Future<String> Function(String dataUrl) store, {void Function(String field, int? index, String ref)? apply}) async {
  Future<void> one(Object? v, void Function(String ref) set, String field, int? index) async {
    if (!_isData(v)) return;
    final ref = await store(v as String);
    set(ref);
    apply?.call(field, index, ref);
  }

  await one(data['courtReceipt'], (r) => data['courtReceipt'] = r, 'court', null);
  await one(data['shuttleReceipt'], (r) => data['shuttleReceipt'] = r, 'shuttle', null);
  final d = data['dinner'];
  if (d is Map) await one(d['receiptUrl'], (r) => d['receiptUrl'] = r, 'dinner', null);
  final oc = data['otherCosts'];
  if (oc is List) {
    for (var i = 0; i < oc.length; i++) {
      final x = oc[i];
      if (x is Map) await one(x['receipt'], (r) => x['receipt'] = r, 'other', i);
    }
  }
}
