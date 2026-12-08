// Differential test: replays the steps of test/features/tournament/tool/gen_tournament_golden.js (made by the REAL web engine, v288) and compares
// a hash of the whole state after every step. Same seed = same draw, same tables, same playoff, same walkovers.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/tournament/engine.dart';
import 'package:godsmash/features/tournament/hof.dart';

String canon(Object? x) {
  if (x == null) return 'null';
  if (x is List) return '[${x.map(canon).join(',')}]';
  if (x is Map) {
    final keys = x.keys.map((k) => k.toString()).toList()..sort();
    return '{${keys.map((k) => '${jsonEncode(k)}:${canon(x[k])}').join(',')}}';
  }
  if (x is double && x == x.truncateToDouble()) return x.toInt().toString();
  return jsonEncode(x);
}

int fnv(String s) {
  var h = 0x811c9dc5;
  for (final u in s.codeUnits) {
    h ^= u;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return h;
}

List<String> uids(int n) => [for (var i = 0; i < n; i++) 'u$i'];
String nameOf(int i) => 'N${(i * 7 + 3) % 23}';

String snapshot(J t) {
  final games = tourAll(t);
  final nx = tourNext(t);
  final o = <String, dynamic>{
    'T': t,
    'table': tourStats(t),
    'phase': tourPhase(t),
    'complete': tourComplete(t),
    'order': tourOrder(t),
    'next': nx == null ? -1 : games.indexWhere((g) => identical(g, nx)),
    'pairs': tourRotDone(t) ? tourPairs(t) : null,
    'matches': tourMatches({'id': 'S', 'date': '2026-10-24', 'groupId': 'g', 'createdAt': 1000, 'courtName': 'AP', 'tourney': t}, 'g'),
    'hof': hofRecord({'id': 'S', 'date': '2026-10-24', 'groupId': 'g', 'createdAt': 1000, 'courtName': 'AP', 'tourney': t}, 'g', (u) => 'P$u', 'u0'),
    'totals': () {
      final x = tourTotals(t);
      return {'min': x.min, 'max': x.max};
    }(),
    'anyOrder': tourAnyOrderCount(t),
  };
  if (tourKind(t) == 'rr' && tourRotDone(t) && t['drawn'] == true) o['pairTable'] = tourPairTable(t);
  return canon(o);
}

Object? run(List<J?> box, J op) {
  switch (op['op']) {
    case 'new':
      box[0] = op['kind'] == 'v1' ? tourNewV1(uids(op['n']), seeded(op['seed'])) : tourNew(uids(op['n']), seeded(op['seed']));
      return true;
    case 'playNext':
      final g = tourNext(box[0]!);
      return g == null ? null : tourApply(box[0]!, g, op['sa'], op['sb']);
    case 'apply':
      final all = tourAll(box[0]!);
      final gi = op['gi'] as int;
      if (gi >= all.length) return null;
      final impact = tourImpact(box[0]!, all[gi], op['sa'], op['sb']);
      return {'impact': impact, 'apply': tourApply(box[0]!, all[gi], op['sa'], op['sb'])};
    case 'draw':
      return tourDraw(box[0]!, seeded(op['seed']));
    case 'markOut':
      return tourMarkOut(box[0]!, op['p'], op['why'], op['note']);
    case 'undoOut':
      return {'impact': tourUndoImpact(box[0]!, op['p']), 'undo': tourUndoOut(box[0]!, op['p'])};
    case 'sub':
      return tourSub(box[0]!, op['gi'], op['from'], op['to'], op['why'], op['note'], op['all'] == true, nameOf);
    case 'backIn':
      return tourBackIn(box[0]!, op['i'], nameOf);
    case 'setFormat':
      return {'loss': tourFormatLoss(box[0]!, op['key'], op['fmt']), 'set': tourSetFormat(box[0]!, op['key'], op['fmt'])};
    case 'removeGame':
      return tourRemoveGame(box[0]!, op['gi']);
    case 'swap':
      return tourSwap(box[0]!, op['from'], op['to'], [for (final k in op['keep'] as List) k as int], nameOf);
    case 'liveApply':
      final t = box[0]!;
      final all = tourAll(t);
      final gi = op['gi'] as int;
      if (gi >= all.length) return null;
      final gg = all[gi];
      final on = tourOn(gg);
      String id(int p) => tourUid(t, p, gi);
      final a = on.a.map(id).toList(), b = on.b.map(id).toList();
      final tour = <String, dynamic>{'sid': 'S', 'gi': gi, 'lab': gg['lab'], 'a': a, 'b': b, 'subs': op['subs'] ?? []};
      final swap = op['swapSides'] == true;
      return tourLiveApply(t, tour, op['sa'], op['sb'], swap ? b : a, swap ? a : b, nameOf, op['win'] as J?);
  }
  throw StateError('unknown op ${op['op']}');
}

void main() {
  final golden = jsonDecode(File('test/features/tournament/fixtures/tournament_golden.json').readAsStringSync()) as Map<String, dynamic>;

  test('same seed gives the same schedule as the web engine (n 4-20 x 12 seeds, format 1 x 40 seeds)', () {
    var count = 0;
    for (final d in golden['draws'] as List) {
      final n = d['n'] as int, seed = d['seed'] as int;
      final t = d['v1'] == true ? tourNewV1(uids(n), seeded(seed)) : tourNew(uids(n), seeded(seed));
      expect(tourGames(t).length, d['games'], reason: 'games n=$n seed=$seed');
      expect(fnv(canon(t)), d['hash'], reason: 'schedule differs for n=$n seed=$seed');
      count++;
    }
    expect(count, greaterThan(200));
  });

  test('estimate text per size equals the web table', () {
    for (final e in golden['estimates'] as List) {
      expect(tourEstimateText(tourEstimate(e['n'] as int)), e['text'], reason: 'n=${e['n']}');
    }
  });

  final scenarios = (golden['scenarios'] as List).cast<Map<String, dynamic>>();
  for (var si = 0; si < scenarios.length; si++) {
    final sc = scenarios[si];
    test('scenario $si ${sc['name']}: every step equals the web engine', () {
      final box = <J?>[null];
      final ops = (sc['ops'] as List).cast<J>();
      final hashes = (sc['hashes'] as List).cast<int>();
      for (var i = 0; i < ops.length; i++) {
        final res = run(box, ops[i]);
        final got = fnv('${snapshot(box[0]!)}|${canon(res)}');
        if (got != hashes[i]) {
          fail('scenario $si (${sc['name']}) step $i ${jsonEncode(ops[i])} differs.\nstate: ${snapshot(box[0]!)}\nresult: ${canon(res)}\n'
              'Run: node test/features/tournament/tool/gen_tournament_golden.js <web tournament.js> /dev/null --dump $si $i  to see the web state');
        }
      }
    });
  }
}
