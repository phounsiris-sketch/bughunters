// Mirrors tests/hallfame.test.js sections 1-5 (record, clean, merge, aggregate, saving with the phone fallback) and the view.
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/tournament/engine.dart';
import 'package:godsmash/features/tournament/hof.dart';
import 'package:godsmash/features/tournament/hof_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

String nameOf(String u) => 'Player${u.substring(1)}';
J sess(String id, J t, [String date = '2026-10-24']) => {'id': id, 'date': date, 'groupId': 'g1', 'createdAt': 1000, 'tourney': t};

J finished(int n, int seed, {bool Function(J g)? fin}) {
  final t = tourNewV1(uids(n), seeded(seed));
  var i = 0;
  for (final g in tourGames(t)) {
    tourApply(t, g, 21, 8 + (i++ % 9));
  }
  tourDraw(t, seeded(seed + 7));
  var guard = 0;
  while (tourNext(t) != null && guard++ < 30) {
    final g = tourNext(t)!;
    final f = fin != null && fin(g);
    tourApply(t, g, f ? 15 : 21, f ? 21 : 14);
  }
  return t;
}

J rec(String sid, String date, List<String> champ, [List<String>? run, List<String>? third]) => hofClean({
      'sid': sid, 'date': date, 'n': 8, 'champion': {'uids': champ, 'names': champ},
      'runnerUp': run == null ? null : {'uids': run, 'names': run}, 'third': third == null ? null : {'uids': third, 'names': third},
      'finalScore': '2–0', 'finalGames': <String>[], 'outs': <Object>[],
    })!;

void main() {
  setUp(loadEn);

  test('1. a record of a finished tournament', () {
    final t8 = finished(8, 3), s8 = sess('S1', t8), r8 = hofRecord(s8, 'g1', nameOf, 'u0')!;
    expect([r8['sid'], r8['n'], r8['gid'], r8['createdBy']], ['S1', 8, 'g1', 'u0']);
    expect((r8['champion'] as Map)['uids'], hasLength(2));
    expect((r8['champion'] as Map)['names'], hasLength(2));
    expect(r8['runnerUp'], isNotNull);
    expect(r8['third'], isNotNull);
    expect(RegExp(r'^2–[01]$').hasMatch(r8['finalScore']), isTrue);
    expect((r8['finalGames'] as List).length, inInclusiveRange(2, 3));
    final o8 = tourOrder(t8)!, p8 = tourPairs(t8);
    expect((r8['champion'] as Map)['uids'], [t8['ids'][p8[o8[0]]['m'][0]], t8['ids'][p8[o8[0]]['m'][1]]]);
    expect(t8.containsKey('__P'), isFalse);
    // not finished, no tournament, old v48 value
    expect(hofRecord(sess('H', tourNewV1(uids(8), seeded(5))), 'g1', nameOf, 'u0'), isNull);
    expect(hofRecord({'id': 'o', 'tournament': {'pairs': []}}, 'g1', nameOf, 'u0'), isNull);
    expect(hofRecord({'id': 'x'}, 'g1', nameOf, 'u0'), isNull);
    // final 2-1
    final t21 = finished(8, 9, fin: (g) => g['fin'] == true && g['lab'] == 'F2');
    final r21 = hofRecord(sess('S2', t21), 'g1', nameOf, 'u0')!;
    expect(r21['finalScore'], '2–1');
    expect(r21['finalGames'], hasLength(3));
    // 6 players round robin
    final r6 = hofRecord(sess('S3', finished(6, 4)), 'g1', nameOf, 'u0')!;
    expect(r6['n'], 6);
    expect(RegExp(r'^\d–\d$').hasMatch(r6['finalScore']), isTrue);
    // a pair that was out is written
    final to = tourNewV1(uids(8), seeded(11));
    var i = 0;
    for (final g in tourGames(to)) {
      tourApply(to, g, 21, 9 + i++);
    }
    tourDraw(to, seeded(2));
    tourMarkOut(to, (to['po'] as List)[0]['pa'], 'injury', 'knee');
    var guard = 0;
    while (tourNext(to) != null && guard++ < 20) {
      tourApply(to, tourNext(to)!, 21, 10);
    }
    final rO = hofRecord(sess('S4', to), 'g1', nameOf, 'u0')!;
    expect((rO['outs'] as List).length, 1);
    expect(((rO['outs'] as List)[0] as Map)['why'], 'injury');
    expect((((rO['outs'] as List)[0] as Map)['uids'] as List).length, 2);
  });

  test('2. a record read from the database is made safe', () {
    final dirty = {
      'sid': 'X' * 200, 'gid': 'g', 'date': '2026-10-24-and-more', 'n': 99,
      'champion': {'uids': ['a', 'b', 'c', 'd'], 'names': ['<b>x</b>' * 30, 'y', 'z']}, 'runnerUp': 'nope', 'third': {'uids': [], 'names': []},
      'finalScore': '123456789012', 'finalGames': [1, 2, 3, 4, 5],
      'outs': [{'uids': ['a', 'b', 'c'], 'why': 'a-very-long-reason-word'}, null], 'createdAt': 'now',
    };
    final c = hofClean(dirty)!;
    expect([(c['sid'] as String).length, (c['date'] as String).length, c['n']], [80, 10, 8]);
    expect((c['champion'] as Map)['uids'], hasLength(2));
    expect(((c['champion'] as Map)['names'] as List).length, 2);
    expect((((c['champion'] as Map)['names'] as List)[0] as String).length, 60);
    expect([c['runnerUp'], c['third']], [null, null]);
    expect([(c['finalScore'] as String).length, (c['finalGames'] as List).length, (c['outs'] as List).length, c['createdAt']], [8, 3, 2, 0]);
    expect((((c['outs'] as List)[0] as Map)['uids'] as List).length, 2);
    expect(hofClean({'champion': {}}), isNull);
    expect(hofClean(null), isNull);
    expect(hofClean('x'), isNull);
  });

  test('3. merge: saved first, then this phone, then sessions; one per session', () {
    final a = hofClean(hofRecord(sess('S1', finished(8, 3)), 'g1', nameOf, 'u0'))!, b = hofClean(hofRecord(sess('S2', finished(8, 9), '2026-10-30'), 'g1', nameOf, 'u0'))!;
    final c = hofClean(hofRecord(sess('S3', finished(6, 4), '2026-10-01'), 'g1', nameOf, 'u0'))!;
    final m1 = hofMerge([a], [], [a, b]);
    expect(m1.list.length, 2);
    expect(m1.list.firstWhere((r) => r['sid'] == 'S1')['src'], 'stored');
    expect(m1.unsaved, 1);
    final m2 = hofMerge([a, b], [], []);
    expect([m2.list.length, m2.unsaved], [2, 0]);
    final m3 = hofMerge([], [c], []);
    expect([m3.list.length, m3.unsaved], [1, 1]);
    expect(hofMerge([a, {'sid': 'bad'}], [], []).list.length, 1);
    expect((m1.list.first['date'] as String).compareTo(m1.list.last['date'] as String) >= 0, isTrue, reason: 'newest first');
  });

  test('4. aggregate', () {
    final l = [
      rec('a', '2026-10-01', ['u1', 'u2'], ['u3', 'u4'], ['u5', 'u6']),
      rec('b', '2026-10-08', ['u2', 'u1'], ['u3', 'u4']),
      rec('c', '2026-10-15', ['u1', 'u3'], ['u2', 'u4']),
      rec('d', '2026-10-22', ['u1', 'u2'], ['u5', 'u6']),
    ];
    final a = hofAggregate(l);
    expect(a.count, 4);
    expect(a.teams[0]['titles'], 3, reason: 'u1+u2 won 3 (pair order does not matter)');
    expect(a.teams[0]['last'], '2026-10-22');
    expect(a.teams[1]['titles'], 1);
    final pl = {for (final p in a.players) p['uid'] as String: p};
    expect([pl['u1']!['titles'], pl['u2']!['titles'], pl['u3']!['titles'], pl['u3']!['runnerUps'], pl['u4']!['runnerUps'], pl['u4']!['titles']], [4, 3, 1, 2, 3, 0]);
    expect(a.players[0]['uid'], 'u1');
    expect(a.teams.every((x) => (x['titles'] as int) > 0), isTrue);
    expect(hofAggregate([]).teams, isEmpty);
  });

  test('5. saving: written once, kept on this phone when the database refuses, dropped when it works; take and restore', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = FakeStore(), local = HofLocal(prefs);
    final svc = HofService(store: store, gid: 'g1', me: 'u0', local: local);
    final s8 = sess('S1', finished(8, 3));
    await svc.save(s8, nameOf);
    expect(store.log.where((x) => x == 'hofSave').length, 1);
    expect(store.hof['S1']!['sid'], 'S1');
    await svc.save(s8, nameOf);
    expect(store.log.where((x) => x == 'hofSave').length, 1, reason: 'the same result is not written twice');
    // refused write
    final store2 = FakeStore()..failWith = Exception('permission-denied');
    final svc2 = HofService(store: store2, gid: 'g1', me: 'u0', local: local);
    await svc2.save(s8, nameOf);
    expect(local.get('g1'), hasLength(1));
    expect(svc2.denied, isTrue);
    final merged = hofMerge([], local.get('g1'), []);
    expect([merged.list.length, merged.unsaved], [1, 1]);
    store2.failWith = null;
    await svc2.save(s8, nameOf);
    expect(local.get('g1'), isEmpty, reason: 'saved: the phone copy is dropped');
    // a record saved again keeps its createdBy
    svc2.stored = [{...store2.hof['S1']!, 'createdBy': 'orig'}];
    final changed = finished(8, 3, fin: (g) => g['fin'] == true && g['lab'] == 'F2');
    await svc2.save(sess('S1', changed), nameOf);
    expect(store2.hof['S1']!['createdBy'], 'orig');
    // take + restore (clear tournament + Undo)
    final taken = await svc2.take('S1');
    expect(taken, isNotNull);
    expect(store2.hof.containsKey('S1'), isFalse);
    expect(await svc2.restore(taken!), isTrue);
    expect(store2.hof.containsKey('S1'), isTrue);
    expect(await svc2.take('nope'), isNull);
    expect(await HofService(store: FakeStore()..failWith = Exception('x'), gid: 'g1', me: 'u0').restore(taken), isFalse);
  });
}
