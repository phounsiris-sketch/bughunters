import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/logic/elo.dart';

import 'parity.dart';

/// computeStats (Elo) must give what the web gives (fixtures from js/stats.js).
/// Counters, order, streaks, partners, history order and every rank change must be EXACT. Ratings are compared exactly
/// too; the only allowance is 1e-9 relative on doubles in case the C library pow() differs from the JS engine in the
/// last bit. The test prints how many values were bit-exact so a drift can be seen.
void main() {
  final fx = loadFixture('elo.json');
  final cases = (fx['cases'] as List).cast<Map<String, dynamic>>();
  final count = ParityCount();
  const tol = 1e-9;

  test('constants equal the web', () {
    expect(fx['ratingStart'], 1500);
    expect(fx['k'], 32);
    expect(fx['rankMin'], 10);
  });

  for (final c in cases) {
    test('computeStats: ${c['name']}', () {
      final matches = [
        for (final m in (c['matches'] as List).cast<Map<String, dynamic>>()) EloMatch.fromMap(m['id'] as String, m),
      ];
      final got = computeStats(matches, today: c['today'] as String);
      final want = c['stats'] as Map<String, dynamic>;

      expect(got.month, want['month']);
      expect(got.ranked.map((p) => p.uid).toList(), (want['ranked'] as List).cast<String>(), reason: 'ranking order');

      final wp = want['players'] as Map<String, dynamic>;
      expect(got.players.keys.toList(), wp.keys.toList(), reason: 'same players, same first-seen order');
      for (final uid in wp.keys) {
        final w = wp[uid] as Map<String, dynamic>, g = got.players[uid]!;
        expect(g.comp, w['comp'], reason: '$uid comp');
        expect(g.played, w['played'], reason: '$uid played');
        expect(g.wins, w['wins'], reason: '$uid wins');
        expect(g.losses, w['losses'], reason: '$uid losses');
        expect(g.minutes, w['minutes'], reason: '$uid minutes');
        expect(g.ptsDiff, w['ptsDiff'], reason: '$uid ptsDiff');
        expect(g.games, w['games'], reason: '$uid games');
        expect(g.streak, w['streak'], reason: '$uid streak');
        expect(g.maxStreak, w['maxStreak'], reason: '$uid maxStreak');
        expect(g.monthWins, w['monthWins']);
        expect(g.monthLosses, w['monthLosses']);
        expect(g.monthPlayed, w['monthPlayed']);
        expect(g.monthMinutes, w['monthMinutes']);
        expect(g.compAtStart, w['compAtStart']);
        expectSameNum(g.rating, w['rating'], '$uid rating', tol: tol, count: count);
        if (w['monthStart'] == null) {
          expect(g.monthStart, isNull, reason: '$uid monthStart');
        } else {
          expectSameNum(g.monthStart, w['monthStart'], '$uid monthStart', tol: tol, count: count);
        }
        // partners and opponents
        for (final side in ['partners', 'opponents']) {
          final ws = w[side] as Map<String, dynamic>;
          final gs = side == 'partners' ? g.partners : g.opponents;
          expect(gs.keys.toList(), ws.keys.toList(), reason: '$uid $side');
          for (final k in ws.keys) {
            expect(gs[k]!.n, (ws[k] as Map)['n'], reason: '$uid $side $k n');
            expect(gs[k]!.w, (ws[k] as Map)['w'], reason: '$uid $side $k w');
          }
        }
        // by month
        final wbm = w['byMonth'] as Map<String, dynamic>;
        expect(g.byMonth.keys.toList(), wbm.keys.toList());
        for (final mk in wbm.keys) {
          final x = wbm[mk] as Map<String, dynamic>, y = g.byMonth[mk]!;
          expect([y.played, y.wins, y.losses, y.minutes], [x['played'], x['wins'], x['losses'], x['minutes']], reason: '$uid $mk');
          if (x['rating'] == null) {
            expect(y.rating, isNull);
          } else {
            expectSameNum(y.rating, x['rating'], '$uid $mk rating', tol: tol, count: count);
          }
        }
        // history: same games in the same order, same rating after each
        final wh = (w['history'] as List).cast<Map<String, dynamic>>();
        expect(g.history.length, wh.length, reason: '$uid history length');
        for (var i = 0; i < wh.length; i++) {
          expect(g.history[i].matchId, wh[i]['id'], reason: '$uid history $i');
          expect(g.history[i].at, wh[i]['at']);
          expectSameNum(g.history[i].r, wh[i]['r'], '$uid history $i r', tol: tol, count: count);
          expectSameNum(g.history[i].d, wh[i]['d'], '$uid history $i d', tol: tol, count: count);
        }
      }

      // pairs
      final wpairs = want['pairs'] as Map<String, dynamic>;
      expect(got.pairs.keys.toList(), wpairs.keys.toList(), reason: 'pairs');
      for (final k in wpairs.keys) {
        final w = wpairs[k] as Map<String, dynamic>, g = got.pairs[k]!;
        expect([g.comp, g.wins, g.losses, g.monthWins, g.monthLosses], [w['comp'], w['wins'], w['losses'], w['monthWins'], w['monthLosses']], reason: 'pair $k');
        expect(g.compAtStart, w['compAtStart']);
        expectSameNum(g.rating, w['rating'], 'pair $k rating', tol: tol, count: count);
        if (w['monthStart'] == null) {
          expect(g.monthStart, isNull);
        } else {
          expectSameNum(g.monthStart, w['monthStart'], 'pair $k monthStart', tol: tol, count: count);
        }
      }

      // head to head
      final wh2 = (want['h2h'] as List).cast<Map<String, dynamic>>();
      expect(got.h2h.length, wh2.length);
      for (var i = 0; i < wh2.length; i++) {
        expect([got.h2h[i].matchId, got.h2h[i].winner, got.h2h[i].pts], [wh2[i]['id'], wh2[i]['w'], wh2[i]['pts']], reason: 'h2h $i');
      }

      // rank change since the start of the month
      final rc = want['rankChange'] as Map<String, dynamic>;
      expect(got.playerRankChange, (rc['players'] as Map).cast<String, int?>(), reason: 'player rank change');
      expect(got.pairRankChange, (rc['pairs'] as Map).cast<String, int?>(), reason: 'pair rank change');

      // helpers
      for (final u in got.players.keys) {
        expect(got.ratingOf(u), jsRoundInt(wp[u]['rating'] as num));
      }
      expect(got.ratingOf('nobody'), 1500);
      expect(got.ratingText('nobody'), '–');
    });

    test('matchScore, matchWinner and pairKey: ${c['name']}', () {
      for (final w in (c['matchScores'] as List).cast<Map<String, dynamic>>()) {
        final m = [for (final x in (c['matches'] as List).cast<Map<String, dynamic>>()) if (x['id'] == w['id']) x].first;
        final em = EloMatch.fromMap(m['id'] as String, m);
        final sc = matchScore(em);
        final ws = w['score'] as Map<String, dynamic>;
        expect([sc.a, sc.b, sc.pts, sc.games], [ws['a'], ws['b'], ws['pts'], ws['games']], reason: 'score of ${w['id']}');
        expect(matchWinner(em), w['winner'], reason: 'winner of ${w['id']}');
        expect(pairKey(em.teamA), w['pairA']);
        expect(pairKey(em.teamB), w['pairB']);
      }
    });
  }

  tearDownAll(() {
    // ignore: avoid_print
    print('Elo parity: ${count.exact} doubles bit-exact, ${count.near} within $tol (C pow vs JS pow).');
  });
}

int jsRoundInt(num x) => (x + 0.5).floor();
