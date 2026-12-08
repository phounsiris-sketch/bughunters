import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/bill/logic/session_logic.dart';

import 'helpers.dart';

Map<String, dynamic> S(Map<String, dynamic> o) => ses(o).toMap();

void main() {
  setUpAll(installTestI18n);
  snapshotTests();

  group('ledger invariants (tests/ledger.test.js mirrored on the core port)', () {
    final cases = <String, Map<String, dynamic>>{
      'plain court': S({'courtCost': 200000, 'courtPayer': 'a'}),
      'court+shuttle+dinner, different payers': S({'courtCost': 240000, 'courtPayer': 'a', 'shuttleTotal': 95000, 'shuttlePayer': 'b', 'dinner': {'totalBill': 311000, 'paidBy': 'c', 'diners': ['a', 'c', 'd']}}),
      '15% discount, uneven': S({'courtCost': 333333, 'courtPayer': 'a', 'shuttleTotal': 77777, 'shuttlePayer': 'b', 'discount': {'type': 'percent', 'value': 15}}),
      'discount bigger than the bill': S({'courtCost': 100000, 'courtPayer': 'a', 'discount': {'type': 'amount', 'value': 500000}}),
      'discount on zero': S({'courtCost': 0, 'discount': {'type': 'percent', 'value': 20}}),
      'payer not playing': S({'courtCost': 300000, 'courtPayer': 'ghost'}),
      'other cost for a non-player': S({'courtCost': 100000, 'courtPayer': 'a', 'otherCosts': [{'desc': 'water', 'amount': 40000, 'paidBy': 'b', 'forUid': 'f'}]}),
      'diner not in players': S({'courtCost': 100000, 'courtPayer': 'a', 'dinner': {'totalBill': 200000, 'paidBy': 'a', 'diners': ['a', 'e']}}),
      'two-way netting': S({'players': ['a', 'b'], 'courtCost': 200000, 'courtPayer': 'a', 'shuttleTotal': 190000, 'shuttlePayer': 'b'}),
      '7 players, thirds': S({'players': ['a', 'b', 'c', 'd', 'e', 'f', 'ghost'], 'courtCost': 100001, 'courtPayer': 'a', 'shuttleTotal': 99999, 'shuttlePayer': 'b'}),
      'drink for one, bought by that one': S({'courtCost': 100000, 'courtPayer': 'a', 'otherCosts': [{'desc': 'drink', 'amount': 25000, 'paidBy': 'b', 'forUid': 'b'}]}),
    };
    cases.forEach((name, s) {
      test(name, () {
        final l = computeLedger(s);
        final sum = l.shares.values.fold<double>(0, (a, x) => a + x.total);
        expect((sum - l.totals.grand).abs() < 1e-6, isTrue, reason: 'shares add up to the total');
        final net = <String, double>{};
        for (final tr in l.transfers) {
          expect(tr.from, isNot(tr.to));
          expect(tr.amount > 0 && tr.amount % 1000 == 0, isTrue, reason: 'multiples of 1000');
          net[tr.from] = (net[tr.from] ?? 0) - tr.amount;
          net[tr.to] = (net[tr.to] ?? 0) + tr.amount;
        }
        expect(net.values.fold<double>(0, (a, x) => a + x), 0, reason: 'transfers net to zero');
        expect(grandOf(SessionDoc('s', s)), l.totals.grand);
      });
    });
    test('a dinner nobody eats is not charged', () {
      expect(grandOf(ses({'courtCost': 100000, 'courtPayer': 'a', 'dinner': {'totalBill': 200000, 'paidBy': 'a', 'diners': <String>[]}})), 100000);
    });
    test('rounding is reported, not silent', () {
      expect(ledgerRounding(computeLedger(cases['7 players, thirds']!)).isNotEmpty, isTrue);
      expect(ledgerRounding(computeLedger(cases['plain court']!)), isEmpty);
    });
    test('THB rounds to 1 (group currency), LAK to 1000', () {
      final s = S({'courtCost': 123456, 'courtPayer': 'a'});
      expect(computeLedger(s).transfers.every((x) => x.amount % 1000 == 0), isTrue);
      expect(computeLedger(s, roundTo: 1).transfers.any((x) => x.amount % 1000 != 0), isTrue);
    });
  });

  group('status and step', () {
    test('upcoming / costs / unpaid / settled', () {
      expect(sessionStatus(ses({'calculated': false, 'date': '2026-12-31'}), '2026-12-01').key, SesStatus.upcoming);
      expect(sessionStatus(ses({'calculated': false, 'date': '2026-11-01'}), '2026-12-01').key, SesStatus.costs);
      final unpaid = ses({'courtCost': 200000, 'courtPayer': 'a'});
      final st = sessionStatus(unpaid, '2026-12-01');
      expect(st.key, SesStatus.unpaid);
      expect(st.openCount, 3);
      expect(st.label, '3 unpaid');
      final done = ses({'courtCost': 200000, 'courtPayer': 'a', 'settled': {'b__a': true, 'c__a': true, 'd__a': true}});
      expect(sessionStatus(done, '2026-12-01').key, SesStatus.settled);
    });
    test('step: plan/play/pay/done', () {
      expect(sessionStep(ses({'status': 'completed'})), 3);
      expect(sessionStep(ses({'calculated': false})), 1);
      expect(sessionStep(ses({'courtCost': 200000, 'courtPayer': 'a'})), 2);
      expect(sessionStep(ses({'courtCost': 0})), 3);
    });
    test('myOweOn', () {
      final s = ses({'courtCost': 200000, 'courtPayer': 'a'});
      expect(myOweOn(s, 'b'), 50000);
      expect(myOweOn(s, 'a'), 0);
    });
  });

  group('payments summary', () {
    test('groups what I owe and what is owed to me, biggest first', () {
      final s1 = ses({'courtCost': 200000, 'courtPayer': 'a'}, id: 's1');
      final s2 = ses({'courtCost': 400000, 'courtPayer': 'b'}, id: 's2');
      final sum = myPaymentSummary([s1, s2], 'a');
      expect(sum.oweTotal, 100000, reason: 'a owes b 100k from s2');
      expect(sum.owedTotal, 150000, reason: 'b, c, d owe a 50k from s1');
      expect(sum.owe.keys, ['b']);
      expect(sum.oweSorted.single.items.single.session.id, 's2');
      expect(sum.owed.length, 3);
      final b = myPaymentSummary([s1, s2], 'b');
      expect(b.oweSorted.single.total, 50000 - 0);
    });
    test('a paid transfer is not open', () {
      final s = ses({'courtCost': 200000, 'courtPayer': 'a', 'settled': {'b__a': true}});
      expect(myPaymentSummary([s], 'b').oweTotal, 0);
      expect(myPaymentSummary([s], 'c').oweTotal, 50000);
    });
    test('nobody signed in', () => expect(myPaymentSummary([ses({})], null).oweTotal, 0));
  });

  group('settle', () {
    test('marking one payment writes only its keys and the status', () {
      final s = ses({'courtCost': 200000, 'courtPayer': 'a'});
      final u = settleFields(s, ['b__a'], true, 123);
      expect(u['settled.b__a'], true);
      expect(u['settledAt.b__a'], 123);
      expect(u['status'], 'active');
      expect(u.keys.toSet(), {'settled.b__a', 'settledAt.b__a', 'status'});
    });
    test('the last payment completes the session', () {
      final s = ses({'courtCost': 200000, 'courtPayer': 'a', 'settled': {'b__a': true, 'c__a': true}});
      expect(settleFields(s, ['d__a'], true, 1)['status'], 'completed');
    });
    test('unmarking deletes the keys and reopens the session', () {
      final s = ses({'courtCost': 200000, 'courtPayer': 'a', 'settled': {'b__a': true, 'c__a': true, 'd__a': true}, 'status': 'completed'});
      final u = settleFields(s, ['d__a'], false, 1);
      expect(u['settled.d__a'], FieldOp.delete);
      expect(u['settledAt.d__a'], FieldOp.delete);
      expect(u['status'], 'active');
    });
  });

  group('the cost form', () {
    BillEdit base() => BillEdit(
          date: '2026-10-01',
          time: '17:00',
          duration: 2,
          courtId: 'c1',
          courtNos: [],
          pricePerHour: 100000,
          discountType: 'none',
          discountValue: 0,
          players: ['a', 'b', 'c', 'd'],
          courtPayer: 'a',
          shuttlecocks: [],
          shuttlePayer: '',
          otherCosts: [],
        );

    test('court cost = hours x price, grand total from the ledger', () {
      final d = editToSessionData(base());
      expect(d['courtCost'], 200000);
      expect(d['grandTotal'], 200000);
      expect(d['courtParts'], isNull);
      expect(d['discount'], isNull);
      expect(d['courtPayer'], 'a');
      expect(d['shuttlePayer'], isNull);
    });
    test('price periods split the booking and keep the parts', () {
      final court = CourtDoc('c1', {
        'name': 'X',
        'groupId': 'g',
        'price': 100000,
        'priceBands': [{'from': '18:00', 'to': '21:00', 'price': 120000}],
      });
      final e = base()..time = '17:00';
      final d = editToSessionData(e, court: court, priceOf: (c) => c.price);
      expect(d['courtCost'], 220000, reason: '1h at 100k + 1h at 120k');
      expect((d['courtParts'] as List).length, 2);
    });
    test('shuttlecocks: qty / cocksPerTube x price, rounded; zero qty dropped', () {
      final e = base()
        ..shuttlePayer = 'b'
        ..shuttlecocks = [
          {'brand': 'Yonex', 'qty': 5, 'price': 250000, 'cocksPerTube': 12},
          {'brand': 'Zero', 'qty': 0, 'price': 1, 'cocksPerTube': 12},
        ];
      final d = editToSessionData(e);
      final list = d['shuttlecocks'] as List;
      expect(list.length, 1);
      expect(list.first['total'], 104167);
      expect(d['shuttleTotal'], 104167);
    });
    test('discount percent lowers every cost in proportion', () {
      final e = base()
        ..discountType = 'percent'
        ..discountValue = 10;
      final d = editToSessionData(e);
      expect(d['discountAmount'], 20000);
      expect(d['grandTotal'], 180000);
      expect(d['discount'], {'type': 'percent', 'value': 10.0});
    });
    test('a dinner with a bill is kept with its restaurant', () {
      final e = base()
        ..dinner = {'totalBill': 300000, 'paidBy': 'c', 'diners': ['a', 'c'], 'receiptUrl': null, 'restaurantId': 'r1', 'restaurantName': 'Pho'};
      final d = editToSessionData(e);
      expect((d['dinner'] as Map)['restaurantId'], 'r1');
      expect(d['grandTotal'], 500000);
      final none = base()..dinner = {'totalBill': 0, 'paidBy': '', 'diners': <String>[]};
      expect(editToSessionData(none)['dinner'], isNull);
    });
    test('fromSession keeps what the session had and defaults payers only for players', () {
      final s = ses({'courtCost': 1, 'duration': 0, 'courtNos': [3, '4'], 'shuttlecocks': [{'brand': 'B', 'qty': 2, 'price': 1000}]});
      final e = BillEdit.fromSession(s, courtId: 'c9', pricePerHour: 5, defaultCourtPayer: 'a', defaultShuttlePayer: 'zzz');
      expect(e.duration, 2);
      expect(e.courtNos, ['3', '4']);
      expect(e.courtPayer, 'a');
      expect(e.shuttlePayer, '');
      expect(e.shuttlecocks.first['cocksPerTube'], 12);
    });
  });

  group('paid marks after an edit (js _keepPaidMarks)', () {
    test('same payment and amount stays, a changed amount starts again', () {
      final old = ses({'courtCost': 200000, 'courtPayer': 'a', 'settled': {'b__a': true, 'c__a': true}, 'settledAt': {'b__a': 5}});
      final changed = ses({'courtCost': 400000, 'courtPayer': 'a'}).toMap();
      final k1 = keepPaidMarks(old, changed);
      expect(k1.settled, isEmpty);
      expect(k1.dropped, 2);
      final same = ses({'courtCost': 200000, 'courtPayer': 'a', 'shuttleTotal': 0}).toMap();
      final k2 = keepPaidMarks(old, same);
      expect(k2.settled.keys, ['b__a', 'c__a']);
      expect(k2.settledAt, {'b__a': 5});
      expect(k2.dropped, 0);
    });
    test('a bill that was not calculated has no marks', () => expect(keepPaidMarks(ses({'calculated': false}), {}).settled, isEmpty));
  });

  group('delete cascade helpers (tests/delete-cascade.test.js)', () {
    test('trashChunk', () {
      expect(trashChunk([1, 2, 3, 4, 5], 2), [[1, 2], [3, 4], [5]]);
      expect(trashChunk(<int>[], 200), isEmpty);
    });
    test('cascadeUndoIds: session first, then poll, record, games', () {
      expect(cascadeUndoIds('s', 'p', 'h', ['m1', 'm2']), 's,p,h,m1,m2');
      expect(cascadeUndoIds('s', null, null, []), 's');
      expect(cascadeUndoIds('s', null, 'h', null), 's,h');
    });
    test('the confirm says what goes with the session', () {
      final info = sessionDeleteInfo(ses({'courtName': 'One', 'tourney': {'v': 1}}), games: 3, hof: true, poll: true);
      expect(info.detail, '1 Oct 2026 · 17:00 · One · Tournament');
      expect(info.body, contains('• 3 matches'));
      expect(info.body, contains('• Hall of Fame entry'));
      expect(info.body, contains('• The linked vote'));
      expect(sessionDeleteInfo(ses({}), games: 0, hof: false, poll: false).body, 'You can undo for 30 days in Recently deleted.');
    });
  });

  group('Messenger text', () {
    test('costs by type, who pays whom, who has nothing to pay', () {
      final s = ses({
        'courtName': 'Court One',
        'duration': 2,
        'courtCost': 200000,
        'courtPayer': 'a',
        'shuttlecocks': [{'brand': 'Y', 'qty': 6}],
        'shuttleTotal': 100000,
        'shuttlePayer': 'b',
        'players': ['a', 'b', 'c', 'd', 'e'],
        'settled': {'c__a': true, 'c__b': true},
      });
      final txt = buildMessengerText(s, nameOf: (u) => u.toUpperCase(), symbol: '₭');
      final lines = txt.split('\n');
      expect(lines.first.startsWith('\u{1F3F8}'), isTrue);
      expect(lines[1], '\u{1F4CD} Court One');
      expect(txt, contains('Court 2h: 200,000 (A)'));
      expect(txt, contains('Cocks ×6: 100,000 (B)'));
      expect(txt, contains('Total: 300,000 ₭'));
      expect(txt, contains('✅ C'), reason: 'C paid everything he owes');
      expect(txt, contains('⬜ D'));
      expect(txt, contains('Nothing to pay: A'), reason: 'A is owed more than he owes');
    });
  });

  test('sorting and month filter helpers', () {
    final a = ses({'date': '2026-10-01', 'time': '18:00'}, id: 'a');
    final b = ses({'date': '2026-10-02', 'time': '17:00'}, id: 'b');
    expect(([a, b]..sort(byLatestSessions)).map((x) => x.id), ['b', 'a']);
    expect(monthsOf([a, b, ses({'date': '2026-09-30'})], (s) => s.date), ['2026-10', '2026-09']);
    expect(daysAgoIso(30, DateTime(2026, 12, 8)), '2026-11-08');
  });

  test('createSession docs: weekly series', () {
    final court = CourtDoc('c1', {'name': 'One', 'location': 'Town'});
    final d = buildSessionDocs(uid: 'u', date: '2026-10-01', time: '17:00', duration: 2, court: court, price: 100000, players: ['a'], mode: 'fun', gameType: 'md', repeat: 'weekly', repeatN: 2, nowMs: 5);
    expect(d.length, 2);
    expect(d[1]['date'], '2026-10-08');
    expect(d[0]['seriesId'], d[1]['seriesId']);
    expect(d[0]['calculated'], false);
    expect(d[0]['pollId'], isNull);
  });

  group('edit session sheet data (js _sesDetailsSave)', () {
    final court = CourtDoc('c2', {'name': 'Two', 'location': 'Town', 'groupId': 'g', 'price': 150000});
    test('details only', () {
      final s = ses({'calculated': false});
      final d = detailsToData(s: s, date: '2026-10-02', time: '18:00', duration: 1, court: court, price: 150000, players: ['a', 'b']);
      expect(d.keys.toSet(), {'date', 'time', 'duration', 'courtId', 'courtName', 'courtLocation', 'pricePerHour', 'players'});
      expect(d['courtLocation'], 'Town');
    });
    test('a calculated bill follows the new court cost, discount and total', () {
      final s = ses({'courtCost': 200000, 'courtPayer': 'a', 'shuttleTotal': 50000, 'shuttlePayer': 'b', 'discount': {'type': 'percent', 'value': 10}, 'discountAmount': 25000});
      final d = detailsToData(s: s, date: '2026-10-02', time: '18:00', duration: 1, court: court, price: 150000, players: ['a', 'b', 'c', 'd'], recomputeBill: true);
      expect(d['courtCost'], 150000);
      expect(d['discountAmount'], 20000, reason: '10% of 150000 + 50000');
      expect(d['grandTotal'], 180000);
      expect(d['courtParts'], isNull);
    });
    test('a discount that no longer applies is cleared', () {
      final s = ses({'courtCost': 200000, 'courtPayer': 'a', 'discount': {'type': 'amount', 'value': 0}});
      final d = detailsToData(s: s, date: 'd', time: 't', duration: 1, court: court, price: 150000, players: ['a'], recomputeBill: true);
      expect(d['discount'], isNull);
      expect(d['discountAmount'], 0);
    });
  });

  test('sessionStartMs is Bangkok wall clock', () {
    expect(sessionStartMs('2026-10-10', '18:00'), DateTime.utc(2026, 10, 10, 11).millisecondsSinceEpoch);
    expect(sessionStartMs('', '18:00'), 0);
    expect(sessionStartMs('2026-10-10', ''), 0);
    expect(sessionStartMs('x', '18:00'), 0);
  });
}

void snapshotTests() {
  test('BillEdit.snapshot tells a changed form from an untouched one', () {
    final s = ses({'courtCost': 1, 'courtPayer': 'a'});
    final e = BillEdit.fromSession(s, courtId: 'c1', pricePerHour: 1);
    final before = e.snapshot();
    expect(jsonEquals(before, e.snapshot()), isTrue);
    e.dinner = {'totalBill': 0.0, 'paidBy': '', 'diners': <String>[]};
    expect(jsonEquals(before, e.snapshot()), isFalse);
    e.dinner = null;
    expect(jsonEquals(before, e.snapshot()), isTrue);
    e.players.add('zz');
    expect(jsonEquals(before, e.snapshot()), isFalse);
  });
}
