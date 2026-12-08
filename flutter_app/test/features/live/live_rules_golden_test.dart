import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/live/logic/live_game.dart';
import 'package:godsmash/features/live/logic/live_rules.dart';

/// Answers of the REAL web functions (js/livescore.js, js/stats.js) over grids and seeded random scripts,
/// made by fixtures/gen_live_fixtures.js. The Dart port must return the same.
const names = {'a': 'Ann', 'b': 'bob', 'c': 'Cat', 'd': 'dan', 'e': 'Eve', 'f': 'Fay', 'g': 'Gus', 'h': 'hal', 'i': 'Ivy', 'j': 'Jon'};
String nm(String u) => names[u] ?? u;

LiveGame blank() => LiveGame(sid: 's', a: ['a', 'b'], b: ['c', 'd'], startedAt: 1, gid: 'g');

void main() {
  final G = jsonDecode(File('test/features/live/fixtures/live_golden.json').readAsStringSync()) as Map<String, dynamic>;
  List<dynamic> L(String k) => G[k] as List<dynamic>;

  test('lsOver and lsGamePoint over the whole grid (cap 30 and 31)', () {
    for (final r in L('over')) {
      final cap = r[0] as int, a = r[1] as int, b = r[2] as int;
      final o = lsOver(a, b, cap);
      expect([o.done, o.winner, lsGamePoint(a, b, cap)], [r[3], r[4], r[5]], reason: 'cap $cap $a-$b');
    }
  });

  test('scoreProblem key over the grid', () {
    for (final r in L('problem')) {
      final p = scoreProblem(r[1] as int, r[2] as int, r[0] as int);
      expect(p?.key, r[3], reason: 'cap ${r[0]} ${r[1]}-${r[2]}');
    }
  });

  test('scoreProblem placeholders', () {
    expect(scoreProblem(20, 22, 30), isNull, reason: '22-20 is a valid finish');
    expect(scoreProblem(25, 20, 30)!.key, 'scoreLead2');
    expect(scoreProblem(25, 20, 30)!.args, {'w': 22, 'l': 20});
    expect(scoreProblem(21, 20, 31)!.args, {'w': 22, 'l': 20});
    expect(scoreProblem(40, 3, 31)!.args, {'cap': 31});
    expect(scoreProblem(23, 12, 31)!.args, {'lo': 12});
  });

  test('lsApply / lsUndoLast: seeded random scripts equal the web step by step', () {
    for (final sc in L('scripts')) {
      final cap = sc['cap'] as int;
      var st = blank();
      final ops = sc['ops'] as List, steps = sc['steps'] as List;
      for (var i = 0; i < ops.length; i++) {
        final op = ops[i] as List;
        st = op[0] == 'u' ? lsUndoLast(st) : lsApply(st, op[0] as String, op[1] as int, cap);
        final s = steps[i] as List;
        expect([st.sa, st.sb, st.serve, st.over, st.hist.length], s, reason: 'script cap $cap step $i');
      }
      expect([for (final h in st.hist) h.toJson()], sc['finalHist']);
    }
  });

  test('series helpers', () {
    for (final r in L('series')) {
      final st = blank()
        ..bo = r['bo'] as int
        ..sw = {'A': r['wa'] as int, 'B': r['wb'] as int}
        ..over = r['w'] as String
        ..sa = 21
        ..sb = 15
        ..gl = [const GameScore(1, 2)];
      final w = r['w'] as String;
      final after = lsSeriesAfter(st, w);
      expect(lsNeed(st), r['need']);
      expect({'A': after.A, 'B': after.B}, r['after']);
      expect(lsMatchDecided(st, w), r['decided']);
      expect(lsEnd(st), r['end']);
      final sh = lsShown(st);
      expect({'A': sh.A, 'B': sh.B}, r['shown']['sw']);
      expect([for (final g in sh.gl) g.toJson()], r['shown']['gl']);
    }
  });

  test('"Change ends?" question', () {
    for (final r in L('ends')) {
      final s = r['st'] as Map<String, dynamic>;
      final st = blank()
        ..bo = s['bo'] as int
        ..sw = {'A': s['sw']['A'] as int, 'B': s['sw']['B'] as int}
        ..sa = s['sa'] as int
        ..sb = s['sb'] as int
        ..over = s['over'] as String?;
      expect(lsEndsCode(st), r['code'], reason: '$s');
    }
  });

  test('lsGameWindow', () {
    for (final r in L('window')) {
      final w = lsGameWindow(startedAt: r['startedAt'] as int?, firstAt: r['firstAt'] as int?, now: r['now'] as int);
      expect({'startAt': w.startAt, 'endAt': w.endAt, 'minutes': w.minutes}, r['res']);
    }
  });

  test('lsSuggestPair: 160 seeded scenarios', () {
    for (final r in L('suggest')) {
      final games = [for (final g in r['games'] as List) PlayedGame(List<String>.from(g['a']), List<String>.from(g['b']))];
      final res = lsSuggestPair(List<String>.from(r['players']), games, r['type'] as String, nm);
      final want = r['res'];
      if (want == null) {
        expect(res, isNull);
      } else {
        expect({'a': res!.a, 'b': res.b}, want, reason: '${r['players']} ${r['games']} ${r['type']}');
      }
    }
  });

  test('lsChangeRank and lsAddLists', () {
    for (final r in L('rank')) {
      final counts = {for (final e in (r['counts'] as Map).entries) e.key as String: e.value as int};
      expect(lsChangeRank(List<String>.from(r['pool']), List<String>.from(r['taken']), counts, nm), r['res']);
    }
    for (final r in L('addLists')) {
      final res = lsAddLists(List<String>.from(r['players']), List<String>.from(r['taken']), List<String>.from(r['roster']), r['q'] as String, nm);
      expect({'inSession': res.inSession, 'group': res.group}, r['res'], reason: '$r');
    }
  });

  test('liveBoardActive, lsFollowKind, view swap', () {
    for (final r in L('active')) {
      expect(liveBoardActive(r['g'] as Map<String, dynamic>?, 1700000000000), r['res'], reason: '${r['g']}');
    }
    for (final r in L('follow')) {
      expect(lsFollowKind(r['prev'] as Map<String, dynamic>?, r['next'] as Map<String, dynamic>?), r['res']);
    }
    for (final r in L('viewSwap')) {
      expect(lsViewSwapped(r['remote'] as bool, r['mirror'] as bool), r['res']);
    }
  });

  test('cleanBoard keeps only plain numbers, ids and known words', () {
    for (final r in L('clean')) {
      final got = cleanBoard(Map<String, dynamic>.from(r['input'] as Map));
      final want = r['res'] as Map<String, dynamic>;
      for (final k in ['sa', 'sb', 'bo', 'a', 'b', 'sw', 'gl', 'serve', 'over', 'theme', 'tc', 'test', 'swap', 'scorer', 'hbMs', 'phase']) {
        expect(got[k], want[k], reason: 'field $k of ${r['input']}');
      }
    }
  });
}
