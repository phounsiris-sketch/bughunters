import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/rank_home/logic/matches_all.dart';
import 'package:godsmash/features/rank_home/logic/stat_match.dart';
import 'package:godsmash/features/rank_home/logic/stats_core.dart';
import 'package:godsmash/features/rank_home/logic/stats_helpers.dart';

/// The Dart ports must give what the web code gives (fixtures from tool/gen_fixtures.js, which runs js/stats.js,
/// js/stats-core.js and js/matches-all.js themselves).
Map<String, dynamic> _load() {
  final f = File('test/features/rank_home/fixtures/rank_home.json');
  if (!f.existsSync()) fail('Missing fixture. Run: node flutter_app/test/features/rank_home/tool/gen_fixtures.js (from the repo root)');
  return jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
}

void _num(Object? got, Object? want, String where) {
  expect(got, isA<num>(), reason: where);
  expect((got! as num).toDouble(), closeTo((want! as num).toDouble(), 1e-9), reason: where);
}

Map<String, dynamic>? _lite(PartnerRow? x) => x == null ? null : {'uid': x.uid, 'n': x.n, 'w': x.w, 'l': x.l};

String _name(String u) => u.isEmpty ? u : u[0].toUpperCase() + u.substring(1);

void main() {
  final fx = _load();
  final cases = (fx['cases'] as List).cast<Map<String, dynamic>>();
  var checks = 0;

  for (final c in cases) {
    group('stats-core parity: ${c['name']}', () {
      final matches = [for (final m in (c['matches'] as List).cast<Map<String, dynamic>>()) StatMatch.fromMap(m)];
      final sessions = [for (final s in (c['sessions'] as List).cast<Map<String, dynamic>>()) SessionDoc.fromMap(s['id'] as String, s)];
      final e = StatsEngine(matches, today: c['today'] as String, nameOf: _name);
      final per = c['per'] as Map<String, dynamic>;

      test('ranked lists per scope', () {
        final r = c['ranked'] as Map<String, dynamic>;
        for (final sc in r.keys) {
          expect(e.rankedFor(sc).map((p) => p.uid).toList(), (r[sc] as List).cast<String>(), reason: sc);
          checks++;
        }
        final tpg = e.topPairInGroup();
        expect(tpg?.key, c['topPairInGroup']);
      });

      for (final uid in per.keys) {
        test('player $uid: scopes, partners, trend, insight', () {
          final p = per[uid] as Map<String, dynamic>;
          final scopes = p['scopes'] as Map<String, dynamic>;
          for (final sc in scopes.keys) {
            final w = scopes[sc] as Map<String, dynamic>, where = '$uid/$sc';
            final sf = e.statsFor(uid, sc);
            expect(sf.decided, w['decided'], reason: where);
            expect(sf.played, w['played'], reason: where);
            expect(sf.streakNow, w['streakNow'], reason: where);
            expect(sf.streakBest, w['streakBest'], reason: where);
            expect(sf.pts, w['pts'], reason: where);
            expect(sf.winRate, w['winRate'], reason: where);
            expect(e.rankOf(uid, sc), w['rank'], reason: where);
            expect(sf.games.map((g) => '${g.m.id}${g.won ? 'W' : 'L'}${g.pts}').toList(), (w['gameIds'] as List).cast<String>(), reason: where);
            final b = e.bestPartnerOf(uid, sc), wp = e.worstPartnerOf(uid, sc);
            expect(_lite(b), _liteOf(w['best']), reason: '$where best');
            expect(_lite(wp), _liteOf(w['worst']), reason: '$where worst');
            final ins = e.insightFor(uid, sc), wi = w['insight'] as Map<String, dynamic>;
            expect(ins.key, wi['key'], reason: '$where insight');
            expect(ins.n, wi['n'], reason: '$where insight n');
            expect(ins.uid, wi['uid'], reason: '$where insight uid');
            expect(ins.pct, wi['pct'], reason: '$where insight pct');
            final tr = e.ratingTrend(uid, sc), wt = w['trend'] as Map<String, dynamic>?;
            expect(tr == null, wt == null, reason: '$where trend null');
            if (tr != null) {
              expect([tr.start, tr.end, tr.delta, tr.peak], [wt!['start'], wt['end'], wt['delta'], wt['peak']], reason: '$where trend');
              final wv = (wt['vals'] as List).cast<num>();
              expect(tr.vals.length, wv.length, reason: '$where trend vals');
              for (var i = 0; i < wv.length; i++) {
                _num(tr.vals[i], wv[i], '$where trend vals[$i]');
              }
            }
            final pv = e.partnersView(uid, sc), wpv = (w['partnersView'] as List).cast<Map<String, dynamic>>();
            expect(pv.map((x) => [x.uid, x.n, x.w, x.l, x.pairRating]).toList(), wpv.map((x) => [x['uid'], x['n'], x['w'], x['l'], x['pairRating']]).toList(), reason: '$where partnersView');
            if (w['records'] != null) {
              final rec = e.pairRecordsFor(sc), wr = w['records'] as Map<String, dynamic>;
              expect(rec.keys.toList(), wr.keys.toList(), reason: '$where records');
              for (final k in wr.keys) {
                expect([rec[k]!.w, rec[k]!.l], [(wr[k] as Map)['w'], (wr[k] as Map)['l']], reason: '$where records $k');
              }
            }
            checks++;
          }
          final tp = e.topPairOf(uid), wtp = p['topPair'] as Map<String, dynamic>?;
          expect(tp?.key, wtp?['key']);
          if (tp != null) expect([tp.rating, tp.wins, tp.losses, tp.other], [wtp!['rating'], wtp['wins'], wtp['losses'], wtp['other']]);
          expect(e.formStrip(uid, 5).map((g) => '${g.m.id}${g.won ? 'W' : 'L'}').toList(), (p['form'] as List).cast<String>());
        });

        test('player $uid: head to head, tips, badges', () {
          final p = per[uid] as Map<String, dynamic>;
          final h = p['h2h'] as Map<String, dynamic>;
          for (final period in h.keys) {
            final w = h[period] as Map<String, dynamic>, a = h2hAggregate(e, uid, period);
            expect(a.n, w['n'], reason: '$uid/$period n');
            List<List<Object>> rows(List<H2hRow> l) => [for (final r in l) [r.k, r.n, r.w, r.l, r.pts]];
            List<List<Object?>> wrows(Object? l) => [for (final r in (l as List).cast<Map<String, dynamic>>()) [r['k'], r['n'], r['w'], r['l'], r['pts']]];
            expect(rows(a.partners), wrows(w['partners']), reason: '$uid/$period partners');
            expect(rows(a.toughest), wrows(w['toughest']), reason: '$uid/$period toughest');
            expect(rows(a.easiest), wrows(w['easiest']), reason: '$uid/$period easiest');
            expect(rows(a.singles), wrows(w['singles']), reason: '$uid/$period singles');
            checks++;
          }
          final games = e.myGames(uid);
          final ins = pairInsights(e, uid, games, 'all');
          final tips = ins == null ? <String>[] : [for (final t in ins.tips) '${t.key}|${t.uid == null ? '' : _name(t.uid!)}'];
          // the web top-up tips (tip_gen_N) never replace {name}: the fixture keeps the raw placeholder
          expect(tips, [for (final t in (p['tips'] as List).cast<String>()) t.replaceAll('|{name}', '|')], reason: '$uid tips');
          final bs = badgesFor(e, uid, sessions), wb = (p['badges'] as List).cast<Map<String, dynamic>>();
          expect(bs.map((b) => [b.key, b.earned, b.value, b.need]).toList(), wb.map((b) => [b['key'], b['earned'], b['value'], b['need']]).toList(), reason: '$uid badges');
        });

        test('player $uid: all matches filter, summary, groups', () {
          final p = per[uid] as Map<String, dynamic>, ma = p['ma'] as Map<String, dynamic>;
          final all = maGames(e, uid), wall = (ma['all'] as List).cast<Map<String, dynamic>>();
          expect(all.length, wall.length);
          for (var i = 0; i < all.length; i++) {
            final w = wall[i], g = all[i];
            expect([g.m.id, g.won, g.pts, g.sid, g.tid], [w['id'], w['won'], w['pts'], w['sid'], w['tid']]);
            if (w['d'] == null) {
              expect(g.d, isNull);
            } else {
              _num(g.d, w['d'], '${g.m.id} delta');
            }
          }
          for (final f in (ma['filters'] as List).cast<Map<String, dynamic>>()) {
            final wf = f['f'] as Map<String, dynamic>;
            final list = maFilter(all, MaFilter(from: wf['from'], result: wf['result'], type: wf['type'], partner: wf['partner'], opp: wf['opp'], oppPair: wf['oppPair']));
            expect(list.map((g) => g.m.id).toList(), (f['ids'] as List).cast<String>(), reason: 'filter $wf');
            final sm = maSummary(list), ws = f['summary'] as Map<String, dynamic>;
            expect([sm.n, sm.w, sm.l, sm.pct, sm.delta], [ws['n'], ws['w'], ws['l'], ws['pct'], ws['delta']], reason: 'summary $wf');
            final days = maGroup(list, sessions), wd = (f['days'] as List).cast<Map<String, dynamic>>();
            expect(days.length, wd.length, reason: 'days $wf');
            for (var i = 0; i < days.length; i++) {
              final d = days[i], w = wd[i];
              expect([d.date, d.games.length, d.w, d.l, jsRound(d.delta)], [w['date'], w['n'], w['w'], w['l'], jsRound(w['delta'] as num)]);
              expect(d.games.map((g) => g.m.id).toList(), (w['ids'] as List).cast<String>());
              final ws2 = (w['sessions'] as List).cast<Map<String, dynamic>>();
              expect(d.sessions.map((s) => [s.sid, s.tour, s.games.map((g) => g.m.id).toList(), s.w, s.l]).toList(),
                  ws2.map((s) => [s['sid'], s['tour'], s['ids'], s['w'], s['l']]).toList(), reason: 'sessions of ${d.date}');
              final wo = w['other'] as Map<String, dynamic>?;
              expect(d.other?.games.map((g) => g.m.id).toList(), wo == null ? isNull : (wo['ids'] as List).cast<String>());
            }
            checks++;
          }
        });
      }
    });
  }

  test('rankSliceIdx matches the web for n 0..25 and every my-row index', () {
    final slices = (fx['slices'] as List).cast<Map<String, dynamic>>();
    for (final s in slices) {
      final got = [for (final x in rankSliceIdx(s['n'] as int, s['me'] as int)) x.isGap ? {'gap': x.gap} : {'i': x.i}];
      expect(got, s['out'], reason: 'n=${s['n']} me=${s['me']}');
    }
    expect(slices.length, greaterThan(300));
  });

  test('period and scope starts equal the web (month ends, leap day, year end)', () {
    final ps = fx['periodStarts'] as Map<String, dynamic>;
    for (final d in ps.keys) {
      final w = ps[d] as Map<String, dynamic>;
      expect(scopeFrom('3m', d), w['3m'], reason: d);
      expect(scopeFrom('6m', d), w['6m'], reason: d);
      expect(scopeFrom('1y', d), w['1y'], reason: d);
      expect(scopeFrom('month', d), w['month'], reason: d);
      expect(maPeriodFrom('30d', d), w['d30'], reason: d);
    }
    final p = fx['periods'] as Map<String, dynamic>, today = fx['today'] as String;
    for (final k in p.keys) {
      expect(maPeriodFrom(k, today), p[k], reason: k);
    }
  });

  test('maTimeRange, weekKey and tip seeds equal the web', () {
    for (final t in (fx['times'] as List).cast<Map<String, dynamic>>()) {
      expect(maTimeRange(t['time'] as String, (t['duration'] as num).toDouble()), t['out'], reason: '${t['time']} ${t['duration']}');
    }
    final w = fx['weeks'] as Map<String, dynamic>;
    for (final k in w.keys) {
      expect(weekKey(k), w[k], reason: k);
    }
    for (final s in (fx['tipSeeds'] as List).cast<Map<String, dynamic>>()) {
      final last = MyGame(StatMatch(id: s['id'] as String, date: '2026-01-01', teamA: const [], teamB: const [], games: const []), true, 0, const [], const []);
      final empty = MyGame(StatMatch(id: '', date: '', teamA: const [], teamB: const [], games: const []), true, 0, const [], const []);
      expect(tipSeed(s['uid'] as String, [last, empty, empty, empty, last]), s['seed'], reason: '${s['uid']}');
    }
  });

  tearDownAll(() => stdout.writeln('rank_home parity: $checks fixture groups compared'));
}

Map<String, dynamic>? _liteOf(Object? m) => m == null ? null : {'uid': (m as Map)['uid'], 'n': m['n'], 'w': m['w'], 'l': m['l']};
