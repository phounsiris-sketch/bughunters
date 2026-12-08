// Mirrors the cases of the web tests tests/tournament.test.js, tournament-v249.test.js, tournament-stats.test.js,
// short-series-v266 / series-format-v270 / playoff-any-order-v265 / clear-tour-v268 (engine parts) with the same seeds.
// The seeded() generator is the web LCG, so a seed gives the same draw as in the JS tests.
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/tournament/engine.dart';
import 'package:godsmash/features/tournament/hof.dart';

List<String> uids(int n) => [for (var i = 0; i < n; i++) 'u$i'];
String pk(int a, int b) => a < b ? '$a-$b' : '$b-$a';
List<int> sa(Object? x) => (x as List).cast<int>();

J? playNext(J t, [List<int> Function(J g, J t)? fn]) {
  final g = tourNext(t);
  if (g == null) return null;
  final r = fn != null ? fn(g, t) : [21, 15];
  tourApply(t, g, r[0], r[1]);
  return g;
}

void playRotation(J t, [List<int> Function(J g, J t)? fn]) {
  while (!tourRotDone(t)) {
    playNext(t, fn);
  }
}

void playMix(J t, [List<int> Function(J g, J t)? fn]) {
  var k = 0;
  while (!tourRotDone(t) && k++ < 400) {
    playNext(t, fn);
  }
}

J playAll(J t, [List<int> Function(J g, J t)? fn, Rnd? rnd]) {
  playMix(t, fn);
  tourDraw(t, rnd ?? seeded(5));
  var k = 0;
  while (tourNext(t) != null && k++ < 40) {
    playNext(t, fn);
  }
  return t;
}

String nameOf(String u) => 'Player $u';
NameOf posName(J t) => (i) => nameOf((t['ids'] as List)[i] as String);

J drawn(int n, int seed, {bool v1 = true}) {
  final t = v1 ? tourNewV1(uids(n), seeded(seed)) : tourNew(uids(n), seeded(seed));
  for (final g in tourGames(t)) {
    tourApply(t, g, 21, 10 + (tourGames(t).indexOf(g) % 7));
  }
  tourDraw(t, seeded(seed + 100));
  return t;
}

void play(J t, J g, int a, int b) => tourApply(t, g, a, b);

J eightToSemis(int seed) {
  final t = tourNewV1(uids(8), seeded(seed));
  playRotation(t, (g, t) {
    final x = sa(g['a'])[0] + sa(g['a'])[1] + sa(g['b'])[0];
    return x % 2 != 0 ? [21, 12 + (x % 5)] : [13 + (x % 6), 21];
  });
  expect(tourPhase(t), 1);
  expect(_po(t), isEmpty, reason: 'no playoff before the draw');
  expect(tourDraw(t, seeded(seed + 1)), isTrue);
  return t;
}

List<J> _po(J t) => [for (final g in t['po'] as List) g as J];

void main() {
  group('tournament.test.js 1: schedule invariants (format 1)', () {
    for (final n in [6, 8]) {
      test('$n players, 40 seeds', () {
        final gCount = n == 8 ? 6 : 9, per = gCount * 4 ~/ n;
        for (var seed = 1; seed <= 40; seed++) {
          final t = tourNewV1(uids(n), seeded(seed));
          expect(tourGames(t).length, gCount);
          final plays = <int, int>{}, partners = <String, int>{};
          for (final g in tourGames(t)) {
            final four = [...sa(g['a']), ...sa(g['b'])];
            expect(four.toSet().length, 4);
            for (final p in four) {
              plays[p] = (plays[p] ?? 0) + 1;
            }
            for (final tm in [sa(g['a']), sa(g['b'])]) {
              partners[pk(tm[0], tm[1])] = (partners[pk(tm[0], tm[1])] ?? 0) + 1;
            }
          }
          for (var p = 0; p < n; p++) {
            expect(plays[p], per, reason: 'n=$n seed=$seed');
          }
          final m = tourMeet(t);
          expect(m['cover'], m['total'], reason: 'every pair meets (n=$n seed=$seed)');
          final runs = tourRuns(tourGames(t), n);
          if (n == 8) {
            expect(partners.length, 12);
            expect(runs.rest <= 2 && runs.play <= 2, isTrue, reason: '$runs');
          } else {
            expect(partners.length, 15);
            expect(runs.rest <= 1 && runs.play <= 3, isTrue, reason: '$runs');
          }
          expect(([...sa(t['coin'])]..sort()), [for (var i = 0; i < n; i++) i]);
        }
      });
    }
    test('sizes', () {
      expect([6, 8, 7, 4].every(tourSizeOk), isTrue);
      expect(tourSizeOk(3) || tourSizeOk(21) || tourSizeOk(7.5) || tourSizeOk('8') || tourSizeOk(null), isFalse);
    });
  });

  test('tournament.test.js 2: scores', () {
    expect(tourScoreOk(21, 15) && tourScoreOk(30, 29) && tourScoreOk(0, 1), isTrue);
    expect(tourScoreOk(21, 21), isFalse);
    expect(tourScoreOk(31, 5) || tourScoreOk(-1, 5) || tourScoreOk(1.5, 2) || tourScoreOk('21', 5) || tourScoreOk(double.nan, 3), isFalse);
  });

  test('tournament.test.js 3: table order wins, point diff, points for, the coin', () {
    J g(List<int> a, List<int> b, int x, int y) => {'ph': 'rot', 'a': a, 'b': b, 'sa': x, 'sb': y};
    final t = <String, dynamic>{'n': 6, 'ids': uids(6), 'coin': [2, 0, 1, 3, 4, 5], 'po': <J>[], 'drawn': false, 'semi': null};
    t['games'] = [g([0, 4], [2, 5], 21, 10), g([1, 5], [3, 4], 21, 19), g([2, 3], [0, 1], 21, 20)];
    expect(tourStats(t)[0]['id'], 0);
    final u = <String, dynamic>{'n': 6, 'ids': uids(6), 'coin': [3, 1, 0, 2, 4, 5], 'po': <J>[], 'drawn': false, 'semi': null};
    u['games'] = [g([0, 1], [2, 3], 21, 15), g([2, 3], [0, 1], 21, 15)];
    expect(tourStats(u).map((x) => x['id']).take(4).toList(), [3, 1, 0, 2]);
  });

  test('tournament.test.js 4: best with worst', () {
    final t = tourNewV1(uids(8), seeded(11));
    playRotation(t, (g, _) => sa(g['a'])[0] + sa(g['a'])[1] < sa(g['b'])[0] + sa(g['b'])[1] ? [21, 10] : [10, 21]);
    final rank = tourStats(t).map((x) => x['id'] as int).toList();
    final p = tourPairs(t);
    String s(List<int> m) => (m.toList()..sort()).join('-');
    expect(p.map((x) => s(sa(x['m']))).toList()..sort(), [for (var k = 0; k < 4; k++) s([rank[k], rank[7 - k]])]..sort());
    for (var i = 0; i < p.length; i++) {
      expect(p[i]['seed'], i + 1);
      if (i > 0) expect(p[i - 1]['diff'] >= p[i]['diff'], isTrue);
    }
    final t6 = tourNewV1(uids(6), seeded(3));
    playRotation(t6);
    final r6 = tourStats(t6).map((x) => x['id'] as int).toList();
    expect(tourPairs(t6).map((x) => s(sa(x['m']))).toList()..sort(), [for (var k = 0; k < 3; k++) s([r6[k], r6[5 - k]])]..sort());
  });

  group('tournament.test.js 5: 8 players, semis, 3rd place, best of 3 final (format 1)', () {
    test('2-0 final', () {
      final t = eightToSemis(21);
      expect(_po(t).length, 2);
      expect(sa(t['semi']).toList()..sort(), [0, 1, 2, 3]);
      expect(identical(tourNext(t), _po(t)[0]), isTrue);
      playNext(t, (g, t) => [21, 17]);
      expect(_po(t).length, 2);
      playNext(t, (g, t) => [18, 21]);
      var po = _po(t);
      expect(po.length, 4);
      expect([po[2]['lab'], po[3]['lab']], ['T', 'F1']);
      final s1w = po[0]['pa'], s2w = po[1]['pb'], s1l = po[0]['pb'], s2l = po[1]['pa'];
      expect([po[3]['pa'], po[3]['pb']], [s1w, s2w]);
      expect([po[2]['pa'], po[2]['pb']], [s1l, s2l]);
      playNext(t, (g, t) => [21, 5]);
      playNext(t, (g, t) => [21, 19]);
      expect(_po(t).length, 5);
      playNext(t, (g, t) => [21, 18]);
      expect(_po(t).length, 5);
      expect(tourComplete(t) && tourPhase(t) == 3, isTrue);
      expect(tourAll(t).length, 11);
      expect(tourOrder(t), [s1w, s2w, s1l]);
    });
    test('2-1 final uses 12 games', () {
      final t = eightToSemis(33);
      playNext(t, (g, t) => [21, 10]);
      playNext(t, (g, t) => [21, 10]);
      playNext(t, (g, t) => [21, 10]);
      playNext(t, (g, t) => [21, 19]);
      playNext(t, (g, t) => [19, 21]);
      expect(_po(t).length, 6);
      expect(tourComplete(t), isFalse);
      expect(tourFinalWins(t).wa, 1);
      playNext(t, (g, t) => [22, 20]);
      expect(tourComplete(t) && tourAll(t).length == 12, isTrue);
      expect(tourOrder(t)![0], _po(t)[3]['pa']);
    });
  });

  test('tournament.test.js 6: 6 players round robin and 3-way tie', () {
    final t = tourNewV1(uids(6), seeded(8));
    playRotation(t);
    expect(tourPhase(t), 1);
    expect(tourDraw(t, seeded(9)), isTrue);
    expect(_po(t).length, 3);
    expect(_po(t).map((g) => ([g['pa'] as int, g['pb'] as int]..sort()).join()).toList()..sort(), ['01', '02', '12']);
    for (var i = 0; i < 3; i++) {
      playNext(t, (g, _) => g['pa'] < g['pb'] ? [21, 10] : [10, 21]);
    }
    expect(tourComplete(t) && tourAll(t).length == 12, isTrue);
    expect(tourOrder(t), [0, 1, 2]);
    final u = tourNewV1(uids(6), seeded(8));
    playRotation(u);
    tourDraw(u, seeded(1));
    for (final g in _po(u)) {
      g['sa'] = null;
    }
    final pc = {for (final g in _po(u)) g['lab'] as String: g};
    tourApply(u, pc['R1']!, 21, 19);
    tourApply(u, pc['R2']!, 19, 21);
    tourApply(u, pc['R3']!, 21, 19);
    final tab = tourPairTable(u);
    expect(tab[0]['w'], 1);
    expect(tab.length, 3);
    expect(tab[0]['d'] >= tab[1]['d'] && tab[1]['d'] >= tab[2]['d'], isTrue);
  });

  test('tournament.test.js 7: correcting a score (impact, pairs change, semi flip, final trim)', () {
    final t = eightToSemis(44);
    playNext(t, (g, t) => [21, 9]);
    final before = tourSig(t);
    J? hit;
    late J hg;
    late List<int> flip;
    for (var gi = 0; gi < tourGames(t).length && hit == null; gi++) {
      final g = tourGames(t)[gi];
      final f = g['sa'] > g['sb'] ? [5, 21] : [21, 5];
      final imp = tourImpact(t, g, f[0], f[1]);
      if (imp != null) {
        hit = imp;
        hg = g;
        flip = f;
      }
    }
    expect(hit, isNotNull);
    expect(hit!['kind'], 'pairs');
    expect(hit['played'], 1);
    expect((hit['pairs'] as List).length, 4);
    expect(tourSig(t), before);
    final res = tourApply(t, hg, flip[0], flip[1]);
    expect(res['pairsChanged'] == true && res['fixed'] == true, isTrue);
    expect([t['drawn'], _po(t).length, t['semi']], [false, 0, null]);
    expect(tourPhase(t), 1);
    expect(tourDraw(t, seeded(2)) && _po(t).length == 2, isTrue);

    final v = eightToSemis(46);
    for (var i = 0; i < 4; i++) {
      playNext(v, (g, t) => [21, 10]);
    }
    expect(_po(v).length == 5 && tourDone(_po(v)[2]), isTrue);
    expect(tourImpact(v, _po(v)[0], 10, 21)!['kind'], 'semi');
    expect(tourImpact(v, _po(v)[0], 21, 5), isNull);
    final r2 = tourApply(v, _po(v)[0], 10, 21);
    expect(r2['semiReset'] == true && _po(v).length == 4 && !tourDone(_po(v)[2]) && !tourDone(_po(v)[3]), isTrue);

    final w = eightToSemis(47);
    for (var i = 0; i < 5; i++) {
      playNext(w, (g, t) => [21, 10]);
    }
    expect(tourComplete(w) && _po(w).length == 5, isTrue);
    final f1 = _po(w)[3];
    expect(tourImpact(w, f1, 10, 21), isNull);
    tourApply(w, f1, 10, 21);
    expect(_po(w).length == 6 && !tourDone(_po(w)[5]) && !tourComplete(w), isTrue);
    playNext(w, (g, t) => [21, 7]);
    expect(tourComplete(w) && _po(w).length == 6, isTrue);
    expect(tourImpact(w, _po(w)[3], 21, 5)!['kind'], 'final');
    tourApply(w, _po(w)[3], 21, 5);
    expect(_po(w).length == 5 && tourComplete(w), isTrue);
  });

  group('tournament.test.js v228: a pair that is out', () {
    test('semifinal pair out -> walkover', () {
      final t = drawn(8, 7);
      final s1 = _po(t)[0], out = s1['pa'] as int;
      expect(tourMarkOut(t, out, 'injury', 'knee'), isTrue);
      expect([s1['wo'], s1['sb'], s1['sa']], [true, tourWoScore, 0]);
      expect([(t['out'] as List)[0]['why'], (t['out'] as List)[0]['note']], ['injury', 'knee']);
      expect(tourMarkOut(t, out, 'injury'), isFalse);
      expect(_po(t).length, 2);
      play(t, _po(t)[1], 21, 15);
      expect(_po(t).length >= 4, isTrue);
      expect(_po(t)[2]['wo'], true);
      expect(tourOutOf(t, out), isNotNull);
      expect(tourFinals(t)[0]['wo'], isNull);
      play(t, tourFinals(t)[0], 21, 18);
      play(t, tourFinals(t)[1], 21, 19);
      expect(tourComplete(t), isTrue);
      expect(tourOrder(t)!.length, 3);
    });
    test('finalist out before the final: 2-0 by walkover', () {
      final t = drawn(8, 11);
      play(t, _po(t)[0], 21, 10);
      play(t, _po(t)[1], 21, 12);
      final f1 = tourFinals(t)[0], p = f1['pa'] as int;
      tourMarkOut(t, p, 'left', '');
      final fs = tourFinals(t);
      expect(fs.length, 2);
      expect(fs.every((g) => g['wo'] == true), isTrue);
      final w = tourFinalWins(t);
      expect([w.wb, w.wa], [2, 0]);
      play(t, _po(t)[2], 21, 17);
      expect(tourComplete(t), isTrue);
      expect(tourOrder(t)!.sublist(0, 2), [f1['pb'], p]);
    });
    test('finalist goes out after winning game 1', () {
      final t = drawn(8, 13);
      play(t, _po(t)[0], 21, 10);
      play(t, _po(t)[1], 21, 12);
      play(t, _po(t)[2], 21, 17);
      final f1 = tourFinals(t)[0], p = f1['pa'] as int;
      play(t, f1, 21, 15);
      tourMarkOut(t, p, 'injury', '');
      final fs = tourFinals(t), w = tourFinalWins(t);
      expect(fs.length, 3);
      expect([fs[0]['wo'] == null, fs[1]['wo'], fs[2]['wo']], [true, true, true]);
      expect([w.wb, w.wa], [2, 1]);
      expect(tourComplete(t), isTrue);
      expect(tourOrder(t)![0], f1['pb']);
    });
    test('both pairs of the 3rd place game out: void', () {
      final t = drawn(8, 17);
      final s1 = _po(t)[0], s2 = _po(t)[1];
      tourMarkOut(t, s1['pa'], 'injury');
      expect([s1['wo'], s1['v']], [true, null]);
      tourMarkOut(t, s2['pa'], 'left');
      expect([s2['wo'], s2['v']], [true, null]);
      expect(_po(t).length >= 4, isTrue);
      final third = _po(t)[2];
      expect([third['v'], third['sa'], third['sb']], [true, 0, 0]);
      expect(tourFinals(t)[0]['wo'], isNull);
      play(t, tourFinals(t)[0], 21, 9);
      play(t, tourFinals(t)[1], 21, 9);
      expect(tourComplete(t), isTrue);
      final o = tourOrder(t)!;
      expect(o[2], -1);
      expect(o[0] >= 0 && o[1] >= 0, isTrue);
    });
    test('every pair out: last pair standing', () {
      final t = drawn(8, 19);
      final s1 = _po(t)[0], s2 = _po(t)[1];
      final a = s1['pa'] as int, b = s1['pb'] as int, c = s2['pa'] as int, d = s2['pb'] as int;
      tourMarkOut(t, a, 'other', 'x');
      tourMarkOut(t, b, 'other', 'x');
      tourMarkOut(t, c, 'other', 'x');
      expect(tourComplete(t), isTrue);
      expect(tourMarkOut(t, d, 'other', 'x'), isFalse);
      expect(tourOrder(t)![0], d);
      final ms = tourMatches({'id': 's', 'tourney': t, 'date': '2026-10-24'}, 'g');
      expect(ms.where((m) => m['tid'] != null).length, tourGames(t).length);
    });
    test('6 players round robin walkovers', () {
      final t = drawn(6, 23);
      tourMarkOut(t, 2, 'injury', '');
      expect(_po(t).where((g) => g['wo'] == true).length, 2);
      final left = _po(t).where((g) => g['wo'] != true && g['v'] != true).toList();
      expect(left.length, 1);
      play(t, left[0], 21, 14);
      expect(tourComplete(t), isTrue);
      final tab = tourPairTable(t);
      expect([tab.last['i'], tab.last['w']], [2, 0]);
      final u = drawn(6, 29);
      final g0 = _po(u)[0];
      play(u, g0, 21, 8);
      tourMarkOut(u, g0['pa'], 'left', '');
      expect(g0['wo'], isNull);
      expect(_po(u).where((g) => g['wo'] == true).length, 1);
    });
    test('undo', () {
      final t = drawn(8, 31);
      final s1 = _po(t)[0];
      final a = s1['pa'] as int, c = _po(t)[1]['pa'] as int;
      tourMarkOut(t, a, 'injury');
      tourMarkOut(t, c, 'left');
      expect(_po(t)[2]['v'], true);
      expect(tourUndoImpact(t, c), 0);
      tourUndoOut(t, c);
      expect(!tourDone(_po(t)[1]) && _po(t).length == 2, isTrue);
      expect(s1['wo'], true);
      expect((t['out'] as List).length, 1);
      tourUndoOut(t, a);
      expect(!tourDone(s1) && (t['out'] as List).isEmpty, isTrue);
      expect(tourUndoOut(t, a), isFalse);
      final u = drawn(8, 37), x = _po(u)[0]['pa'] as int;
      tourMarkOut(u, x, 'injury');
      play(u, _po(u)[1], 21, 12);
      play(u, tourFinals(u)[0], 21, 17);
      expect(tourUndoImpact(u, x), 1);
      tourUndoOut(u, x);
      expect(_po(u).length, 2);
      expect(tourDone(_po(u)[0]), isFalse);
    });
    test('cannot mark out before the draw / after the end / bad input', () {
      final t = tourNewV1(uids(8), seeded(5));
      expect(tourMarkOut(t, 0, 'injury'), isFalse);
      for (final g in tourGames(t)) {
        tourApply(t, g, 21, 10 + tourGames(t).indexOf(g) % 7);
      }
      expect(tourMarkOut(t, 0, 'injury'), isFalse);
      final u = drawn(8, 41);
      for (var i = 0; i < 3; i++) {
        play(u, _po(u)[i], 21, 5);
      }
      play(u, tourFinals(u)[0], 21, 5);
      play(u, tourFinals(u)[1], 21, 5);
      expect(tourComplete(u), isTrue);
      expect(tourMarkOut(u, 0, 'injury'), isFalse);
      expect(tourMarkOut(drawn(8, 3), 9, 'injury'), isFalse);
      final v = drawn(8, 43);
      tourMarkOut(v, 0, 'weird<script>', '<b>hi</b>\n');
      expect((v['out'] as List)[0]['why'], 'other');
      expect(((v['out'] as List)[0]['note'] as String).contains('<'), isFalse);
      final w = drawn(8, 47), wg = _po(w)[0];
      tourMarkOut(w, wg['pa'], 'injury');
      expect(tourImpact(w, wg, 21, 3), isNull);
      expect(tourApply(w, wg, 21, 3)['blocked'], true);
      expect(wg['wo'], true);
    });
  });

  test('tournament.test.js v228: tournament games as stats records and merge', () {
    final t = drawn(8, 59);
    final s = {'id': 'S1', 'date': '2026-10-24', 'groupId': 'G', 'createdAt': 1000, 'courtName': 'AP', 'tourney': t};
    play(t, _po(t)[0], 21, 10);
    play(t, _po(t)[1], 18, 21);
    final ms = tourMatches(s, 'G');
    expect(ms.length, tourGames(t).length + 2);
    for (final m in ms) {
      expect([m['tid'], m['confirmed'], m['sessionId'], m['createdBy']], ['S1', true, 'S1', '']);
      expect((m['teamA'] as List).length + (m['teamB'] as List).length, 4);
      expect(RegExp(r'^t:S1:\d+$').hasMatch(m['id']), isTrue);
    }
    expect(ms.map((m) => m['id']).toSet().length, ms.length);
    expect(tourMatches({'id': 'x'}, 'G'), isEmpty);
    final first = ms[0], g0 = (first['games'] as List)[0];
    final dup = <String, dynamic>{'id': 'm1', 'sessionId': 'S1', 'teamA': first['teamB'], 'teamB': first['teamA'], 'games': [{'a': g0['b'], 'b': g0['a']}], 'date': '2026-10-24', 'createdAt': 5};
    final merged = tourMergeMatches([dup], [s], 'G');
    expect(merged.length, ms.length);
    expect(merged.any((m) => m['id'] == 'm1' && m['tid'] == null), isTrue);
    final other = <String, dynamic>{'id': 'm2', 'sessionId': 'S1', 'teamA': first['teamA'], 'teamB': first['teamB'], 'games': [{'a': 3, 'b': 21}], 'date': '2026-10-24', 'createdAt': 5};
    expect(tourMergeMatches([other], [s], 'G').length, ms.length + 1);
    final old = <String, dynamic>{'id': 'm0', 'sessionId': 'Z', 'teamA': ['a', 'b'], 'teamB': ['c', 'd'], 'games': [{'a': 21, 'b': 1}], 'date': '2026-01-01', 'createdAt': 1};
    expect(tourMergeMatches([old], [s], 'G')[0]['id'], 'm0');
  });

  group('tournament.test.js v238: stand-ins', () {
    List<int> onList(J g) {
      final o = tourOn(g);
      return [...o.a, ...o.b];
    }

    test('eligibility, auto pick, this game only, swap and put back, stats credit', () {
      final t = tourNewV1(uids(6), seeded(61));
      playNext(t);
      playNext(t);
      playNext(t);
      const gi = 3;
      final g = tourGames(t)[gi], from = sa(g['a'])[0], on = onList(g);
      final el = tourEligible(t, g, from);
      expect(el.length, 2);
      for (final i in el) {
        expect(on.contains(i) || i == from, isFalse);
      }
      final names = ['Mee', 'Bob', 'Lich', 'Ton', 'Mira', 'Nith'];
      String nm(int i) => names[i];
      final pick = tourAutoPick(t, g, from, nm);
      int load(int i) => tourAll(t).take(tourAll(t).indexWhere((x) => identical(x, g))).where((x) => onList(x).contains(i)).length;
      final exp = (el.toList()..sort((x, y) => load(x) - load(y) != 0 ? load(x) - load(y) : nm(x).compareTo(nm(y)))).first;
      expect(pick, exp);
      final to = el[0];
      expect(tourSub(t, gi, from, to, 'injury', 'ankle', false, nm), isTrue);
      expect(onList(g).contains(to) && !onList(g).contains(from), isTrue);
      expect((g['subs'] as List)[0], {'from': from, 'to': to, 'why': 'injury', 'note': 'ankle'});
      expect((t['hurt'] as List?) ?? [], isEmpty);
      expect(tourSub(t, gi, from, el[1], 'injury', '', false, nm), isFalse);
      expect(tourSub(t, gi, to, el[1], 'other', '', false, nm), isTrue);
      expect((g['subs'] as List).length, 1);
      expect((g['subs'] as List)[0]['to'], el[1]);
      expect(tourSub(t, gi, el[1], from, 'other', '', false, nm), isTrue);
      expect(g['subs'], isNull);
      int pOf(int id) => tourStats(t).firstWhere((x) => x['id'] == id)['p'];
      final before = pOf(to), beforeH = pOf(from);
      tourSub(t, gi, from, to, 'injury', '', false, nm);
      tourApply(t, g, 21, 12);
      expect(pOf(to), before + 1);
      expect(pOf(from), beforeH);
      final ms = tourMatches({'id': 'S', 'tourney': t, 'date': '2026-10-26'}, 'G');
      final m = ms.firstWhere((x) => x['id'] == 't:S:$gi');
      final all = [...m['teamA'], ...m['teamB']];
      expect(all.contains('u$to') && !all.contains('u$from'), isTrue);
    });
    test('all games left, playoff stand-ins, back in', () {
      String nm(int i) => ['Mee', 'Bob', 'Lich', 'Ton', 'Mira', 'Nith'][i];
      final u = tourNewV1(uids(6), seeded(67));
      playNext(u);
      final g1 = tourNext(u)!, gi1 = tourAll(u).indexWhere((x) => identical(x, g1)), h = sa(g1['b'])[1];
      final e1 = tourEligible(u, g1, h);
      expect(tourSub(u, gi1, h, e1[0], 'injury', '', true, nm), isTrue);
      expect((u['hurt'] as List).length, 1);
      for (final x in tourAll(u)) {
        if (!tourDone(x)) expect(_on(x).contains(h), isFalse);
      }
      playRotation(u);
      tourDraw(u, seeded(5));
      expect(_po(u).length, 3);
      for (final x in _po(u)) {
        if (!tourDone(x)) expect(_on(x).contains(h), isFalse);
        for (final sb in (x['subs'] as List?) ?? const []) {
          final side = sa(x['a']).contains(sb['from']) ? sa(x['a']) : sa(x['b']);
          expect(side.contains(sb['to']), isFalse);
        }
      }
      expect(tourBackIn(u, h, nm), isTrue);
      expect((u['hurt'] as List), isEmpty);
      final open = tourAll(u).where((x) => !tourDone(x)).toList();
      expect(open.any((x) => [...sa(x['a']), ...sa(x['b'])].contains(h) && _on(x).contains(h)), isTrue);
      for (final x in open) {
        expect(((x['subs'] as List?) ?? const []).any((sb) => sb['from'] == h), isFalse);
      }
      expect(tourBackIn(u, h, nm), isFalse);
    });
    test('nobody free: walkover; old data stays valid; 8 players semi stand-in from the other semi', () {
      String nm(int i) => 'n$i';
      final v = tourNewV1(uids(6), seeded(71)), vg = tourGames(v)[0];
      final vrest = [0, 1, 2, 3, 4, 5].where((i) => !_on(vg).contains(i)).toList();
      v['hurt'] = [for (final i in vrest) {'i': i, 'why': 'left', 'note': ''}];
      final vh = sa(vg['a'])[0];
      expect(tourEligible(v, vg, vh), isEmpty);
      expect(tourSub(v, 0, vh, vrest[0], 'injury', '', true, nm), isFalse);
      expect(tourSub(v, 0, vh, -1, 'injury', '', true, nm), isTrue);
      expect([vg['wo'], vg['woHurt'], vg['sa'], vg['sb']], [true, vh, 0, 21]);
      expect(tourApply(v, vg, 21, 3)['blocked'], true);
      expect(tourStats(v).firstWhere((x) => x['id'] == vh)['p'], 0);
      expect(tourMatches({'id': 'V', 'tourney': v}, 'G'), isEmpty);
      final w = tourNewV1(uids(6), seeded(73));
      expect(tourSub(w, 0, sa(tourGames(w)[0]['a'])[0], -1, 'injury', '', false, nm), isFalse);
      final old = tourNewV1(uids(8), seeded(79))..remove('out');
      for (final g in tourGames(old)) {
        tourApply(old, g, 21, 10);
      }
      expect(tourOf({'tourney': old}), isNotNull);
      tourStats(old);
      tourDraw(old, seeded(2));
      tourMatches({'id': 'o', 'tourney': old});
      final x = drawn(8, 83), s1 = _po(x)[0], xh = tourOn(s1).a[0];
      final xe = tourEligible(x, s1, xh);
      expect(xe.length, 4);
      for (final i in xe) {
        expect([...sa(_po(x)[1]['a']), ...sa(_po(x)[1]['b'])].contains(i), isTrue);
      }
    });
    test('live apply with a stand-in; refused stand-in changes nothing', () {
      final t = tourNewV1(uids(6), seeded(89));
      playNext(t);
      final g = tourNext(t)!, gi = tourAll(t).indexWhere((x) => identical(x, g));
      String id(int p) => (t['ids'] as List)[p];
      final a = sa(g['a']).map(id).toList(), b = sa(g['b']).map(id).toList();
      final restP = [0, 1, 2, 3, 4, 5].where((i) => !sa(g['a']).contains(i) && !sa(g['b']).contains(i)).toList();
      final hurtU = a[1], subU = id(restP[0]);
      final la = [a[0], subU], lb = List<String>.of(b);
      expect(tourLiveApply(t, {'sid': 'S', 'gi': gi, 'a': a, 'b': b}, 21, 18, la, lb), isFalse);
      expect(tourDone(g), isFalse);
      final tour = {'sid': 'S', 'gi': gi, 'a': a, 'b': b, 'subs': [{'from': hurtU, 'to': subU, 'why': 'injury', 'note': '', 'all': false}]};
      expect(tourLiveApply(t, tour, 18, 21, lb, la), isTrue);
      expect(tourDone(g) && g['sa'] == 21 && g['sb'] == 18, isTrue);
      final ms = tourMatches({'id': 'S', 'tourney': t}, 'G');
      final m = ms.firstWhere((x) => x['id'] == 't:S:$gi');
      expect((m['teamA'] as List).contains(subU) && !(m['teamA'] as List).contains(hurtU), isTrue);
      final g2 = tourNext(t)!, gi2 = tourAll(t).indexWhere((x) => identical(x, g2));
      final a2 = sa(g2['a']).map(id).toList(), b2 = sa(g2['b']).map(id).toList();
      final bad = {'sid': 'S', 'gi': gi2, 'a': a2, 'b': b2, 'subs': [{'from': a2[0], 'to': b2[0], 'why': 'injury', 'note': ''}]};
      expect(tourLiveApply(t, bad, 21, 5, [b2[0], a2[1]], b2), isFalse);
      expect(!tourDone(g2) && g2['subs'] == null, isTrue);
    });
  });

  group('tournament-v249.test.js 1: the mix schedule, every n from 4 to 20', () {
    int restMax(int n) => n <= 8 ? 1 : ((n - 4) / 2.5).ceil();
    for (var n = 4; n <= 20; n++) {
      test('n=$n, 12 seeds', () {
        final k = n % 4 == 0 ? 3 : 4, gCount = n * k ~/ 4;
        expect(tourK(n), k);
        expect(tourMixGames(n), gCount);
        for (var seed = 1; seed <= 12; seed++) {
          final t = tourNew(uids(n), seeded(seed * 7 + n));
          expect([t['fmt'], t['n'], t['q'], tourGames(t).length], [2, n, n <= 5 ? 4 : (n <= 7 ? 6 : 8), gCount]);
          final plays = <int, int>{}, partners = <String, int>{};
          for (final g in tourGames(t)) {
            final four = [...sa(g['a']), ...sa(g['b'])];
            expect(four.toSet().length, 4);
            for (final p in four) {
              expect(p >= 0 && p < n, isTrue);
              plays[p] = (plays[p] ?? 0) + 1;
            }
            for (final tm in [sa(g['a']), sa(g['b'])]) {
              partners[pk(tm[0], tm[1])] = (partners[pk(tm[0], tm[1])] ?? 0) + 1;
            }
            expect([g['ph'], g['sa'], g['sb']], ['rot', null, null]);
          }
          for (var p = 0; p < n; p++) {
            expect(plays[p], k, reason: 'n=$n seed=$seed player $p');
          }
          for (final c in partners.values) {
            expect(c, 1, reason: 'a pair partners at most once (n=$n seed=$seed)');
          }
          final runs = tourRuns(tourGames(t), n);
          expect(runs.rest <= restMax(n), isTrue, reason: 'rest ${runs.rest} n=$n seed=$seed');
          if (n >= 6) expect(runs.play <= 2, isTrue, reason: 'play ${runs.play} n=$n seed=$seed');
          if (n == 4) expect([runs.rest, runs.play], [0, 3]);
          if (n == 5) expect(runs.rest, 1);
          expect(sa(t['coin']).toList()..sort(), [for (var i = 0; i < n; i++) i]);
        }
      });
    }
    test('same seed same schedule; games not bunched (12 players)', () {
      expect(tourNew(uids(11), seeded(3))['games'].toString(), tourNew(uids(11), seeded(3))['games'].toString());
      final t = tourNew(uids(12), seeded(2));
      for (var p = 0; p < 12; p++) {
        final idx = <int>[];
        for (var i = 0; i < tourGames(t).length; i++) {
          if ([...sa(tourGames(t)[i]['a']), ...sa(tourGames(t)[i]['b'])].contains(p)) idx.add(i);
        }
        expect(idx.last - idx.first >= 2, isTrue);
      }
    });
  });

  test('tournament-v249.test.js 2: the estimate for every n, duration format, booked minutes', () {
    const est = {
      4: '1h15–1h30', 5: '1h45–2h00', 6: '2h15', 7: '2h30', 8: '3h00–3h30', 9: '3h45–4h15', 10: '4h00–4h30', 11: '4h15–4h45', 12: '3h45–4h15',
      13: '4h45–5h15', 14: '5h00–5h30', 15: '5h15–5h45', 16: '4h30–5h00', 17: '5h45–6h15', 18: '6h00–6h30', 19: '6h15–6h45', 20: '5h15–5h45'
    };
    for (var n = 4; n <= 20; n++) {
      final e = tourEstimate(n);
      expect(tourEstimateText(e), est[n], reason: 'n=$n');
      expect(e['minGames'], e['mix'] + (n <= 5 ? 2 : (n <= 7 ? 3 : 6)));
      expect(e['maxGames'], e['mix'] + (n <= 5 ? 3 : (n <= 7 ? 3 : 8)));
      expect([e['minMin'], e['per']], [e['minGames'] * 15, 15]);
    }
    expect(tourEstimate(12, 10)['maxMin'], 170);
    expect([tourFmtDur(135), tourFmtDur(120), tourFmtDur(120, true), tourFmtDur(255, true)], ['2h15', '2h', '2h00', '4h15']);
    expect([tourBookedMin({'duration': 2}), tourBookedMin({'duration': 1.5}), tourBookedMin({})], [120, 90, 0]);
    expect(tourMinPerGame, 15);
  });

  test('tournament-v249.test.js 3: playoff by size (pairs, kind, labels, top q play)', () {
    for (var n = 4; n <= 20; n++) {
      final t = tourNew(uids(n), seeded(40 + n));
      playMix(t, (g, x) => [21, 8 + (tourGames(x).indexOf(g) * 5) % 11]);
      final want = n <= 5 ? '1+4 2+3' : (n <= 7 ? '1+6 2+5 3+4' : '1+8 2+7 3+6 4+5');
      expect(([for (final p in tourPairs(t)) (p['ranks'] as List).join('+')]..sort()).join(' '), want, reason: 'n=$n');
      for (final r in tourStats(t)) {
        expect(r['p'], tourK(n));
      }
      tourDraw(t, seeded(1));
      final q = tourQ(t);
      if (n <= 5) {
        expect(tourKind(t), 'final');
        expect(_po(t).length, 1);
        expect(_po(t)[0]['fin'] == true && _po(t)[0]['pa'] == 0 && _po(t)[0]['pb'] == 1, isTrue);
        while (tourNext(t) != null) {
          playNext(t, (g, t) => [21, 12]);
        }
        expect(_po(t).length, 2);
        expect(tourComplete(t), isTrue);
        expect(tourOrder(t)!.length, 2);
      } else if (n <= 7) {
        expect(tourKind(t), 'rr');
        expect([for (final g in _po(t)) [g['pa'], g['pb']]], [[0, 1], [0, 2], [1, 2]]);
        while (tourNext(t) != null) {
          playNext(t);
        }
        expect(tourComplete(t), isTrue);
        expect(tourOrder(t)!.length, 3);
      } else {
        expect(tourKind(t), 'bracket');
        expect(t['semi'], [0, 3, 1, 2]);
        expect([for (final g in _po(t)) [g['pa'], g['pb']]], [[0, 3], [1, 2]]);
        final labs = <String>[];
        while (tourNext(t) != null) {
          labs.add(playNext(t)!['lab']);
        }
        expect(labs.join(','), 'S1,S2,T1,T2,F1,F2');
        expect(tourComplete(t), isTrue);
        expect(tourOrder(t)!.length, 3);
      }
      final inPo = <int>{};
      for (final g in _po(t)) {
        inPo.addAll(_on(g));
      }
      expect(inPo.length, q);
      expect((inPo.toList()..sort()), (tourStats(t).take(q).map((r) => r['id'] as int).toList()..sort()));
    }
  });

  test('tournament-v249.test.js 4: table order wins, point diff, points scored', () {
    final t = <String, dynamic>{'v': 1, 'fmt': 2, 'n': 5, 'q': 4, 'ids': uids(5), 'coin': [0, 1, 2, 3, 4], 'games': <J>[], 'po': <J>[], 'drawn': false, 'semi': null, 'out': <J>[]};
    void g(List<int> a, List<int> b, int x, int y) => (t['games'] as List).add({'ph': 'rot', 'a': a, 'b': b, 'sa': x, 'sb': y});
    g([0, 4], [2, 3], 21, 10);
    g([0, 2], [1, 4], 21, 19);
    g([1, 3], [0, 4], 21, 15);
    g([1, 2], [3, 4], 21, 9);
    g([2, 3], [0, 1], 30, 29);
    final s = tourStats(t);
    for (var i = 1; i < s.length; i++) {
      final a = s[i - 1], b = s[i];
      final da = a['pf'] - a['pa'], db = b['pf'] - b['pa'];
      expect(a['w'] > b['w'] || (a['w'] == b['w'] && (da > db || (da == db && a['pf'] >= b['pf']))), isTrue);
    }
  });

  group('tournament-v249.test.js 5: 3rd place best of 3, final best of 3', () {
    J bracketReady(int n, int seed) {
      final t = tourNew(uids(n), seeded(seed));
      playMix(t, (g, x) => [21, 8 + (tourGames(x).indexOf(g) * 3) % 9]);
      tourDraw(t, seeded(1));
      return t;
    }

    test('series flow, corrections, walkovers', () {
      final t = bracketReady(10, 3);
      playNext(t);
      playNext(t);
      expect(_po(t).length, 4);
      expect(_po(t)[2]['th'] == true && _po(t)[2]['lab'] == 'T1' && _po(t)[2]['fin'] == null && _po(t)[3]['fin'] == true && _po(t)[3]['lab'] == 'F1', isTrue);
      final labs = <String>[];
      const res = {'T1': [21, 10], 'T2': [10, 21], 'T3': [21, 12], 'F1': [21, 10], 'F2': [10, 21], 'F3': [15, 21]};
      while (tourNext(t) != null) {
        final g = tourNext(t)!;
        labs.add(g['lab']);
        tourApply(t, g, res[g['lab']]![0], res[g['lab']]![1]);
      }
      expect(labs.join(','), 'T1,T2,T3,F1,F2,F3');
      expect(tourComplete(t) && _po(t).length == 8, isTrue);
      final o = tourOrder(t)!, th = tourThirds(t), f = tourFinals(t);
      expect([o[2], o[0], o[1]], [th[0]['pa'], f[0]['pb'], f[0]['pa']]);
      expect([tourThirdWins(t).wa, tourFinalWins(t).wb], [2, 2]);
      final t2 = _po(t)[3];
      expect(t2['lab'], 'T2');
      tourApply(t, t2, 21, 8);
      expect(_po(t).any((g) => g['lab'] == 'T3'), isFalse);
      expect(tourComplete(t), isTrue);
      expect(tourFinals(t).length, 3);
      tourApply(t, t2, 10, 21);
      expect(_po(t).map((g) => g['lab']).join(','), 'S1,S2,T1,T2,T3,F1,F2,F3');
      expect(tourComplete(t), isFalse);
      final x = bracketReady(8, 9);
      tourMarkOut(x, 0, 'injury');
      expect([_po(x)[0]['wo'], _po(x)[0]['sb']], [true, 21]);
      tourMarkOut(x, 3, 'left');
      var kk = 0;
      while (tourNext(x) != null && kk++ < 12) {
        playNext(x, (g, t) => [21, 9]);
      }
      expect(tourComplete(x), isTrue);
    });
    test('swap marks follow the games when a game moves (_tourRemap)', () {
      // exercised through the series flow above and the golden test (swap op); here the 3rd place game joins before the final
      final t = bracketReady(9, 12);
      playNext(t, (g, t) => [21, 10]);
      playNext(t, (g, t) => [21, 10]);
      final th = tourThirds(t)[0];
      tourMarkOut(t, th['pa'], 'injury');
      expect(tourThirds(t).length, 2);
      expect(tourThirds(t).every((g) => g['wo'] == true && g['sb'] == 21), isTrue);
      var k = 0;
      while (tourNext(t) != null && k++ < 10) {
        playNext(t);
      }
      expect(tourComplete(t), isTrue);
      expect(tourOrder(t)![2], th['pb']);
    });
  });

  group('tournament-v249.test.js 6: old format 1 documents keep working', () {
    for (final n in [6, 8]) {
      test('n=$n', () {
        final t = tourNewV1(uids(n), seeded(11 + n));
        expect(t['fmt'], isNull);
        expect(tourGames(t).length, n == 6 ? 9 : 6);
        final stored = tourClone(t);
        expect([tourFmt(stored), tourQ(stored), tourKind(stored)], [1, n, n == 6 ? 'rr' : 'bracket']);
        final tt = tourTotals(stored);
        expect([tt.min, tt.max], n == 6 ? [12, 12] : [11, 12]);
        expect(tourOf({'id': 's', 'tourney': stored}), isNotNull);
        final half = tourClone(stored);
        for (var i = 0; i < 3; i++) {
          playNext(half, (g, t) => [21, 17]);
        }
        final back = tourClone(half);
        playAll(back, (g, t) => [21, 14], seeded(2));
        expect(tourComplete(back), isTrue);
        if (n == 8) {
          expect(_po(back).length, 5);
          expect(_po(back)[2]['lab'], 'T');
          expect(_po(back)[2]['th'], isNull);
          expect(_po(back).map((g) => g['lab']).toList(), ['S1', 'S2', 'T', 'F1', 'F2']);
          final seq = <String>{};
          for (var q = 0; q < 12; q++) {
            final w2 = tourClone(stored);
            playMix(w2);
            tourDraw(w2, seeded(q + 1));
            seq.add('${w2['semi']}');
          }
          expect(seq.any((x) => x != '[0, 3, 1, 2]'), isTrue, reason: 'format 1 draws the semis at random');
        } else {
          expect(_po(back).length, 3);
        }
        final done = playAll(tourClone(stored), null, seeded(3));
        final rec = hofRecord({'id': 'S$n', 'date': '2026-10-01', 'groupId': 'g1', 'createdAt': 5, 'tourney': done}, 'g1', nameOf, 'u0')!;
        expect(rec['n'], n);
        expect(rec['champion'], isNotNull);
        expect(n == 6 ? (rec['finalScore'] as String).isNotEmpty : RegExp(r'^2–').hasMatch(rec['finalScore']), isTrue);
        final o = tourNewV1(uids(n), seeded(5));
        playMix(o);
        tourDraw(o, seeded(1));
        expect(tourMarkOut(o, 0, 'injury'), isTrue);
        expect(tourMarkOut(o, n ~/ 2, 'injury'), isFalse, reason: 'pairs are n/2 in format 1');
      });
    }
    test('a literal old document and bad shapes', () {
      final lit = <String, dynamic>{'v': 1, 'n': 6, 'ids': uids(6), 'coin': [3, 1, 0, 2, 5, 4], 'games': <J>[], 'po': <J>[], 'drawn': false, 'semi': null, 'out': <J>[]};
      for (final g in tourBase[6]!) {
        (lit['games'] as List).add({'ph': 'rot', 'a': g[0], 'b': g[1], 'sa': null, 'sb': null});
      }
      expect(tourOf({'id': 'L', 'tourney': lit}), isNotNull);
      playAll(lit, null, seeded(1));
      expect(tourComplete(lit), isTrue);
      expect(_po(lit).length, 3);
      expect([lit['q'], lit['fmt']], [null, null]);
      expect(tourOf({'tourney': {'v': 1, 'fmt': 2, 'n': 3, 'ids': ['a', 'b', 'c'], 'games': [], 'po': []}}), isNull);
      expect(tourOf({'tourney': {'v': 1}}), isNull);
      expect(tourOf({'tournament': {'pairs': []}}), isNull);
      expect(tourOf({'tourney': 'oops'}), isNull);
    });
  });

  test('tournament-v249.test.js 7: stand-ins in the new format, 4 players walkover, swap (v242)', () {
    String nm(int i) => nameOf('u$i');
    final t = tourNew(uids(12), seeded(21)), g0 = tourGames(t)[0], on0 = [...sa(g0['a']), ...sa(g0['b'])], from = on0[0];
    final el = tourEligible(t, g0, from);
    expect(el.length, 8);
    for (final x in on0) {
      expect(el.contains(x), isFalse);
    }
    final pick = tourAutoPick(t, g0, from, nm);
    expect(el.contains(pick), isTrue);
    expect(tourSub(t, 0, from, pick, 'injury', 'knee', true, nm), isTrue);
    for (final g in tourGames(t)) {
      expect(_on(g).contains(from), isFalse);
    }
    expect(tourEligible(t, tourGames(t)[1], sa(tourGames(t)[1]['a'])[0]).contains(from), isFalse);
    playMix(t);
    tourDraw(t, seeded(2));
    for (final g in _po(t)) {
      expect(_on(g).contains(from), isFalse);
    }
    final s1 = _po(t)[0], gi = tourAll(t).indexWhere((x) => identical(x, s1)), pf = tourOn(s1).a[0];
    final e2 = tourEligible(t, s1, pf);
    expect(e2.length, 12 - 4 - 1);
    expect(tourSub(t, gi, pf, e2[0], 'other', '', false), isTrue);
    var k = 0;
    while (tourNext(t) != null && k++ < 20) {
      playNext(t);
    }
    expect(tourComplete(t), isTrue);
    final w = tourNew(uids(4), seeded(3));
    expect(tourEligible(w, tourGames(w)[0], sa(tourGames(w)[0]['a'])[0]), isEmpty);
    expect(tourSub(w, 0, sa(tourGames(w)[0]['a'])[0], -1, 'injury', '', false), isTrue);
    expect(tourGames(w)[0]['wo'] == true && tourGames(w)[0]['woHurt'] != null, isTrue);
    final sess = {'id': 'SS', 'date': '2026-10-26', 'createdAt': 1000, 'groupId': 'g1', 'tourney': t}, ms = tourMatches(sess, 'g1');
    expect(ms.isNotEmpty && ms.every((m) => m['tid'] == 'SS' && m['tstage'] != null), isTrue);

    final sw = tourNew(uids(7), seeded(8));
    playNext(sw);
    playNext(sw);
    expect(tourSwap(sw, 'u3', 'u9', [], nm), isTrue);
    expect(tourUid(sw, 3), 'u9');
    expect(tourUid(sw, 3, 0), 'u3');
    expect(tourUid(sw, 3, 5), 'u9');
    playMix(sw);
    tourDraw(sw, seeded(1));
    while (tourNext(sw) != null) {
      playNext(sw);
    }
    expect(tourComplete(sw), isTrue);
    final sm = tourMatches({'id': 'SW', 'date': 'd', 'createdAt': 1, 'tourney': sw}, 'g');
    expect(sm.any((m) => [...m['teamA'], ...m['teamB']].contains('u9')) && sm.any((m) => [...m['teamA'], ...m['teamB']].contains('u3')), isTrue);
  });

  test('tournament-v249.test.js 7b: a pair out in top-4 final, top-6 round robin, top-8 bracket; 3rd place series', () {
    for (final c in [[5, 4], [7, 6], [12, 8]]) {
      final n = c[0], q = c[1];
      final t = tourNew(uids(n), seeded(60 + n));
      playMix(t, (g, x) => [21, 10 + (tourGames(x).indexOf(g) * 7) % 10]);
      tourDraw(t, seeded(1));
      expect(tourMarkOut(t, q ~/ 2, 'injury'), isFalse);
      expect(tourMarkOut(t, 0, 'injury', 'ankle'), isTrue);
      var k = 0;
      while (tourNext(t) != null && k++ < 20) {
        playNext(t, (g, t) => [21, 13]);
      }
      expect(tourComplete(t), isTrue);
      final o = tourOrder(t)!;
      expect(o[0] >= 0 && o[0] != 0, isTrue);
      expect(_po(t).any((g) => g['wo'] == true), isTrue);
      if (q == 4) expect(_po(t).length, 2);
      final u = tourNew(uids(n), seeded(70 + n));
      playMix(u);
      tourDraw(u, seeded(1));
      tourMarkOut(u, 1, 'left');
      expect(tourUndoOut(u, 1), isTrue);
      expect(_po(u).any((g) => g['wo'] == true), isFalse);
    }
  });

  test('tournament-v249.test.js 8: start estimate numbers and the booked-time warning inputs', () {
    expect(tourEstimateText(tourEstimate(12)), '3h45–4h15');
    expect(tourEstimateText(tourEstimate(6)), '2h15');
    expect(tourFmtDur((tourEstimate(12)['maxMin'] as int), true), '4h15');
    expect(tourSizeOk(3) || tourSizeOk(21), isFalse);
    for (var n = 4; n <= 20; n++) {
      expect(tourSizeOk(n), isTrue);
    }
    final e = tourEstimate(12);
    expect(e['mix'], 9);
    expect(e['k'], 3);
    expect(e['rest'], 8);
  });

  group('tournament-v249.test.js 10: Hall of Fame record against the rules', () {
    for (var n = 4; n <= 20; n++) {
      test('n=$n', () {
        final t = tourNew(uids(n), seeded(80 + n));
        const w = {'T1': [21, 10], 'T2': [10, 21], 'T3': [21, 10], 'F1': [21, 10], 'F2': [10, 21], 'F3': [21, 17]};
        playAll(t, (g, x) => w[g['lab']] ?? [21, 14]);
        final rec = hofRecord({'id': 'H$n', 'date': '2026-10-26', 'groupId': 'g1', 'createdAt': 7, 'tourney': t}, 'g1', nameOf, 'u0')!;
        expect(rec['n'], n);
        const allowed = ['v', 'sid', 'gid', 'date', 'n', 'champion', 'runnerUp', 'third', 'finalScore', 'finalGames', 'outs', 'createdBy', 'createdAt'];
        expect(rec.keys.every(allowed.contains), isTrue);
        expect((rec['champion'] as Map)['uids'].length <= 2, isTrue);
        expect((rec['finalScore'] as String).length <= 8 && (rec['finalGames'] as List).length <= 3 && (rec['outs'] as List).length <= 4, isTrue);
        expect(hofClean(rec)!['n'], n);
        if (n <= 5) {
          expect(rec['third'], isNull);
          expect(RegExp(r'^2–[01]$').hasMatch(rec['finalScore']), isTrue);
        } else if (n >= 8) {
          expect(rec['third'], isNotNull);
          expect(RegExp(r'^2–[01]$').hasMatch(rec['finalScore']), isTrue);
          expect((rec['finalGames'] as List).length, 3);
        } else {
          expect(rec['third'], isNotNull);
          expect(RegExp(r'^\d–\d$').hasMatch(rec['finalScore']), isTrue);
        }
      });
    }
    test('outs up to 4, hofClean size fallback, hasFinal', () {
      final t = tourNew(uids(16), seeded(5));
      playMix(t);
      tourDraw(t, seeded(1));
      for (final p in [0, 1, 2]) {
        tourMarkOut(t, p, 'injury');
      }
      var k = 0;
      while (tourNext(t) != null && k++ < 20) {
        playNext(t);
      }
      if (tourComplete(t)) {
        final r2 = hofRecord({'id': 'O', 'date': 'd', 'groupId': 'g1', 'createdAt': 1, 'tourney': t}, 'g1', nameOf, 'u0');
        if (r2 != null) expect((r2['outs'] as List).length <= 4, isTrue);
      }
      expect(hofClean({'champion': {'uids': ['a', 'b'], 'names': ['A', 'B']}, 'n': 13})!['n'], 13);
      expect(hofClean({'champion': {'uids': ['a', 'b'], 'names': ['A', 'B']}, 'n': 99})!['n'], 8);
      expect([hofHasFinal(6), hofHasFinal(7), hofHasFinal(5), hofHasFinal(8)], [false, false, true, true]);
    });
  });

  test('tournament-v249.test.js 11: the four steps stay the same for every size (phases)', () {
    for (final n in [4, 5, 7, 12]) {
      final t = tourNew(uids(n), seeded(n));
      expect(tourPhase(t), 0);
      playMix(t);
      expect(tourPhase(t), 1);
      tourDraw(t, seeded(1));
      playNext(t);
      expect(tourPhase(t), 2);
      while (tourNext(t) != null) {
        playNext(t);
      }
      expect(tourPhase(t), 3);
    }
  });

  group('v266 / v270 / v265 / v268: series format, shorten, any order', () {
    J ready() {
      final t = tourNew(uids(10), seeded(3));
      playMix(t, (g, x) => [21, 8 + (tourGames(x).indexOf(g) * 3) % 9]);
      tourDraw(t, seeded(1));
      playNext(t);
      playNext(t);
      return t;
    }

    test('format 1 decides a series by one match; loss counts; lengthen back to best of 3', () {
      final t = ready();
      expect(tourSerFmt(t, 'fin'), 3);
      expect(tourCanShorten(t, 'fin') && tourCanShorten(t, 'th'), isTrue);
      expect(tourShorten(t, 'fin'), isTrue);
      expect(tourSerFmt(t, 'fin'), 1);
      expect(t['bo'], {'fi': 1});
      expect(tourFinals(t).length, 1);
      playNext(t);
      expect(tourLengthen(t, 'fin'), isTrue);
      expect(t.containsKey('bo'), isFalse);
    });
    test('format 2: two matches, points decide', () {
      final t = ready();
      expect(tourSetFormat(t, 'th', 2), isTrue);
      expect(t['bo'], {'th': 2});
      // T1 1-0 then T2 0-1 and unequal points -> series stops at 2 matches
      var g = tourNext(t)!;
      expect(g['lab'], 'T1');
      tourApply(t, g, 21, 10);
      g = tourNext(t)!;
      expect(g['lab'], 'T2');
      tourApply(t, g, 15, 21);
      expect(tourThirdDecided(t), isTrue);
      expect(tourSerWinner(t, 'th'), 'a');
      expect(tourThirds(t).length, 2);
    });
    test('format 2 with equal total points plays match 3', () {
      final t = ready();
      tourSetFormat(t, 'fin', 2);
      var g = tourNext(t)!;
      while (g['fin'] != true) {
        tourApply(t, g, 21, 10);
        g = tourNext(t)!;
      }
      tourApply(t, g, 21, 15);
      g = tourNext(t)!;
      tourApply(t, g, 15, 21);
      expect(tourFinals(t).length, 3, reason: '21+15 = 15+21: points equal, match 3 is needed');
    });
    test('refused: changing format of a finished tournament or the same format', () {
      final t = ready();
      expect(tourSetFormat(t, 'fin', 3), isFalse);
      expect(tourSetFormat(t, 'fin', 4), isFalse);
      expect(tourCanFormat(t, 'xx'), isFalse);
      final f = playAll(tourClone(t), null);
      expect(tourCanFormat(f, 'fin'), isFalse);
    });
    test('remove game 2 of a series = decide by game 1', () {
      final t = ready();
      var g = tourNext(t)!;
      while (g['fin'] != true) {
        tourApply(t, g, 21, 10);
        g = tourNext(t)!;
      }
      tourApply(t, g, 21, 10);
      tourApply(t, tourNext(t)!, 10, 21);
      final f = tourFinals(t);
      expect(f.length, 3);
      final gi = tourAll(t).indexWhere((x) => identical(x, f[1]));
      final r = tourRemoveGame(t, gi)!;
      expect(r['key'], 'fin');
      expect(r['lost'], 1);
      expect(tourFinals(t).length, 1);
      expect(tourRemoveGame(t, 0), isNull);
    });
    test('estimate respects series formats', () {
      final t = {'bo': {'th': 1, 'fi': 1}};
      expect(tourEstimate(10, 15, t)['poMin'], 4);
      expect(tourEstimate(10, 15, t)['poMax'], 4);
      expect(tourEstimate(10)['poMin'], 6);
    });
    test('any order: pending series games and resolve index by label', () {
      final t = ready();
      expect(tourAnyOrderCount(t), 2);
      final f1 = tourFinals(t)[0];
      expect(tourAnyOrder(t, f1), isTrue);
      final gi = tourAll(t).indexWhere((x) => identical(x, f1));
      expect(tourResolveGi(t, gi, 'F1'), gi);
      expect(tourResolveGi(t, 0, 'F1'), gi);
      tourApply(t, f1, 21, 10);
      expect(tourAnyOrder(t, f1), isFalse);
    });
    test('per match minutes from real timings; time left', () {
      final t = ready();
      final g = tourGames(t)[0];
      g['t0'] = 0;
      g['t1'] = 12 * 60000;
      final s = {'id': 'S', 'tourney': t, 'createdAt': 1};
      final pm = tourPerMatch(s);
      expect([pm.per, pm.auto, pm.n], [12, true, 1]);
      g['t1'] = 2 * 60000;
      expect(tourPerMatch(s).auto, isFalse);
      expect(tourTimeLeft(t, 10).minMin >= 0, isTrue);
    });
    test('players change on a session edit', () {
      final t = tourNew(uids(6), seeded(2));
      expect(tourPlayersChange(t, null, uids(6))['kind'], 'none');
      final sw = tourPlayersChange(t, null, [...uids(5), 'z']);
      expect([sw['kind'], sw['from'], sw['to']], ['swap', 'u5', 'z']);
      expect(tourPlayersChange(t, null, uids(4))['kind'], 'count');
    });
  });

  test('walkover and stats: tournament-stats.test.js', () {
    final t = tourNewV1(uids(8), seeded(3));
    var k = 0;
    for (final g in tourGames(t)) {
      tourApply(t, g, 21, 8 + k++);
    }
    final sess = {'id': 'S1', 'date': '2026-10-24', 'groupId': 'g', 'createdAt': 1000, 'players': uids(8), 'tourney': t};
    expect(tourMatches(sess, 'g').length, 6);
    final counts = <String, int>{};
    for (final m in tourMatches(sess, 'g')) {
      for (final u in [...m['teamA'], ...m['teamB']]) {
        counts[u] = (counts[u] ?? 0) + 1;
      }
    }
    expect(counts.values.every((c) => c == 3), isTrue);
    final first = tourMatches(sess, 'g')[0];
    final typed = <String, dynamic>{'id': 'm1', 'sessionId': 'S1', 'date': '2026-10-24', 'teamA': first['teamA'], 'teamB': first['teamB'], 'games': [first['games'][0]], 'createdBy': 'u0', 'createdAt': 5};
    expect(tourMergeMatches([typed], [sess], 'g').length, 6, reason: 'no double count');
    tourDraw(t, seeded(9));
    tourMarkOut(t, _po(t)[0]['pa'], 'injury', '');
    tourApply(t, _po(t)[1], 21, 12);
    tourApply(t, tourFinals(t)[0], 21, 17);
    tourApply(t, tourFinals(t)[1], 21, 19);
    final real = 6 + _po(t).where((g) => g['wo'] != true && g['v'] != true).length;
    final ms = tourMatches(sess, 'g');
    expect(ms.length, real);
    expect(ms.every((m) => !(m['games'][0]['a'] == 0 && m['games'][0]['b'] == 0)), isTrue);
    expect(_po(t).any((g) => g['wo'] == true), isTrue);
    expect(tourMatches({'id': 'O2', 'tourney': {'v': 1, 'n': 8}}, 'g'), isEmpty);
    expect(tourMatches({'id': 'O3', 'tourney': 'oops'}, 'g'), isEmpty);
  });
}

List<int> _on(J g) {
  final o = tourOn(g);
  return [...o.a, ...o.b];
}
