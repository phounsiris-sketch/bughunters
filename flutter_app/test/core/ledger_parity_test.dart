import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/logic/ledger.dart';

import 'parity.dart';

/// computeLedger and the cost helpers must give EXACTLY what the web gives (fixtures from js/sessions.js).
void main() {
  final fx = loadFixture('ledger.json');
  final cases = (fx['cases'] as List).cast<Map<String, dynamic>>();

  test('the fixture has the cases we expect', () {
    expect(cases.length, greaterThanOrEqualTo(30));
    expect(fx['source'], 'js/sessions.js');
  });

  for (final c in cases) {
    test('computeLedger: ${c['name']}', () {
      final session = c['session'] as Map<String, dynamic>;
      final roundTo = c['roundTo'] as int;
      final want = c['ledger'] as Map<String, dynamic>;
      final got = computeLedger(session, roundTo: roundTo);

      // shares
      final wantShares = want['shares'] as Map<String, dynamic>;
      expect(got.shares.keys.toSet(), wantShares.keys.toSet(), reason: 'same people');
      for (final u in wantShares.keys) {
        final w = wantShares[u] as Map<String, dynamic>, g = got.shares[u]!;
        expectSameNum(g.court, w['court'], '$u court');
        expectSameNum(g.shuttle, w['shuttle'], '$u shuttle');
        expectSameNum(g.other, w['other'], '$u other');
        expectSameNum(g.dinner, w['dinner'], '$u dinner');
        expectSameNum(g.total, w['total'], '$u total');
      }
      // paid
      final wantPaid = want['paid'] as Map<String, dynamic>;
      expect(got.paid.keys.toSet(), wantPaid.keys.toSet());
      for (final u in wantPaid.keys) {
        expectSameNum(got.paid[u], wantPaid[u], '$u paid');
      }
      // totals
      final wt = want['totals'] as Map<String, dynamic>;
      expectSameNum(got.totals.court, wt['court'], 'totals.court');
      expectSameNum(got.totals.shuttle, wt['shuttle'], 'totals.shuttle');
      expectSameNum(got.totals.other, wt['other'], 'totals.other');
      expectSameNum(got.totals.dinner, wt['dinner'], 'totals.dinner');
      expectSameNum(got.totals.grand, wt['grand'], 'totals.grand');
      expectSameNum(got.totals.gross, wt['gross'], 'totals.gross');
      expectSameNum(got.totals.discount, wt['discount'], 'totals.discount');
      expectSameNum(got.totals.grand, c['grand'], 'grand of the list');
      // received
      final wr = want['received'] as Map<String, dynamic>;
      expect(got.received.keys.toSet(), wr.keys.toSet());
      for (final u in wr.keys) {
        expectSameNum(got.received[u], wr[u], '$u received');
      }
      // transfers: same list in the same ORDER, amounts, keys, items
      final wantT = (want['transfers'] as List).cast<Map<String, dynamic>>();
      expect(got.transfers.length, wantT.length, reason: 'number of transfers');
      for (var i = 0; i < wantT.length; i++) {
        final w = wantT[i], g = got.transfers[i];
        expect(g.from, w['from'], reason: 'transfer $i from');
        expect(g.to, w['to'], reason: 'transfer $i to');
        expect(g.key, w['key'], reason: 'transfer $i key');
        expectSameNum(g.amount, w['amount'], 'transfer $i amount');
        expectSameNum(g.exact, w['exact'], 'transfer $i exact');
        for (final side in ['items', 'minus']) {
          final wi = (w[side] as List).cast<Map<String, dynamic>>();
          final gi = side == 'items' ? g.items : g.minus;
          expect(gi.length, wi.length, reason: 'transfer $i $side count');
          for (var j = 0; j < wi.length; j++) {
            expect(gi[j].kind, wi[j]['kind']);
            expect(gi[j].label, wi[j]['label']);
            expectSameNum(gi[j].amount, wi[j]['amount'], 'transfer $i $side $j');
          }
        }
      }
      // breakdown text
      final wb = (c['breakdowns'] as List).cast<String>();
      expect([for (final tr in got.transfers) transferBreakdown(tr)], wb);
      // rounding report
      final wrnd = (c['rounding'] as List).cast<Map<String, dynamic>>();
      final grnd = ledgerRounding(got);
      expect(grnd.length, wrnd.length, reason: 'rounding notes');
      for (var i = 0; i < wrnd.length; i++) {
        expect(grnd[i].uid, wrnd[i]['uid']);
        expectSameNum(grnd[i].diff, wrnd[i]['diff'], 'rounding $i');
      }
      // open transfers after the first one is marked paid
      final settled = <String, dynamic>{if (wantT.isNotEmpty) wantT.first['key'] as String: true};
      final open = openTransfers({...session, 'settled': settled}, roundTo: roundTo).map((t) => t.key).toList();
      expect(open, (c['open'] as List).cast<String>());
    });
  }

  test('courtCostFor: price periods give the web cost and parts', () {
    final list = (fx['courtCost'] as List).cast<Map<String, dynamic>>();
    expect(list.length, greaterThanOrEqualTo(7));
    for (final c in list) {
      final input = c['input'] as Map<String, dynamic>;
      final court = input['court'] as Map<String, dynamic>?;
      final base = ((court?['price'] as num?) ?? 0).toDouble();
      final bands = ((court?['priceBands'] as List?) ?? const []).cast<Map<String, dynamic>>();
      final got = courtCostFor(base, bands, input['time'] as String?, (input['duration'] as num?)?.toDouble());
      final want = c['result'] as Map<String, dynamic>;
      expectSameNum(got.cost, want['cost'], 'cost of ${input['time']} ${input['duration']}');
      final wp = want['parts'] as List?;
      if (wp == null) {
        expect(got.parts, isNull);
      } else {
        expect(got.parts!.length, wp.length);
        for (var i = 0; i < wp.length; i++) {
          final w = wp[i] as Map<String, dynamic>;
          expect(got.parts![i].from, w['from']);
          expect(got.parts![i].to, w['to']);
          expectSameNum(got.parts![i].hours, w['hours'], 'part $i hours');
          expectSameNum(got.parts![i].rate, w['rate'], 'part $i rate');
        }
      }
    }
    expect(courtPartsText([CourtPart('17:00', '18:00', 1, 100000), CourtPart('18:00', '19:00', 1, 120000)]), '17:00–18:00 × 100,000 + 18:00–19:00 × 120,000');
  });

  test('discountOf gives the web numbers', () {
    for (final c in (fx['discount'] as List).cast<Map<String, dynamic>>()) {
      final d = c['discount'] as Map<String, dynamic>?;
      expectSameNum(discountOf(d, (c['gross'] as num).toDouble()), c['result'], 'discount $d on ${c['gross']}');
    }
  });

  test('ledger invariants (same as tests/ledger.test.js): shares add up, transfers net to zero and are multiples of the unit', () {
    for (final c in cases) {
      final s = c['session'] as Map<String, dynamic>;
      final roundTo = c['roundTo'] as int;
      final l = computeLedger(s, roundTo: roundTo);
      var sum = 0.0;
      for (final sh in l.shares.values) {
        sum += sh.total;
      }
      expect((sum - l.totals.grand).abs() < 1e-6, isTrue, reason: '${c['name']}: shares add up to the total');
      final net = <String, double>{};
      for (final tr in l.transfers) {
        expect(tr.from == tr.to, isFalse);
        expect(tr.amount > 0 && tr.amount % roundTo == 0, isTrue, reason: '${c['name']}: transfer is a multiple of $roundTo');
        net[tr.from] = (net[tr.from] ?? 0) - tr.amount;
        net[tr.to] = (net[tr.to] ?? 0) + tr.amount;
      }
      expect(net.values.fold<double>(0, (a, b) => a + b), 0);
    }
  });
}
