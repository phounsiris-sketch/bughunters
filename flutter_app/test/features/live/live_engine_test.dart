import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/data/write_ops.dart';
import 'package:godsmash/core/data/rule_keys.dart';
import 'package:godsmash/features/live/_contracts.dart';
import 'package:godsmash/features/live/engine/live_engine.dart';
import 'package:godsmash/features/live/logic/live_game.dart';
import 'package:godsmash/features/live/logic/live_rules.dart' show lsEnd;
import 'package:godsmash/features/live/services/board_data.dart';
import 'package:godsmash/features/live/services/live_store.dart';
import 'package:godsmash/features/live/services/live_write_gate.dart';

import 'live_fakes.dart';

Future<LiveEngine> ready({Map<String, Object> prefs = const {}, String type = 'md'}) async {
  final (e, _, _, _) = await makeEngine(prefs: prefs);
  await e.open('s1');
  return e;
}

void main() {
  setUpAll(installEnglish);
  group('start and count', () {
    test('open a fresh session: setup screen, teams empty, md', () async {
      final (e, _, _, _) = await makeEngine();
      final r = await e.open('s1');
      expect(r.kind, OpenKind.ready);
      expect(e.mode, LiveMode.setup);
      expect(e.game!.type, 'md');
      expect(e.game!.isReady, isFalse);
      e.addPlayer('a');
      e.addPlayer('b');
      expect(e.targetSide, 'B', reason: 'team A is full: the pool fills B');
      e.addPlayer('c');
      e.addPlayer('d');
      expect(e.targetSide, isNull);
      e.startMatch();
      expect(e.mode, LiveMode.count);
    });

    test('a tapped team gets the next pool tap, then the target resets when it is full', () async {
      final e = await ready();
      e.setTarget('B');
      e.addPlayer('a');
      expect(e.game!.b, ['a']);
      e.addPlayer('b');
      expect(e.game!.b, ['a', 'b']);
      expect(e.targetSide, 'A');
    });

    test('swapTeams swaps players, also when a team is not full', () async {
      final e = await ready();
      e.addPlayer('a');
      e.swapTeams();
      expect(e.game!.a, isEmpty);
      expect(e.game!.b, ['a']);
    });

    test('singles uses 1 per team and changing the type empties the teams', () async {
      final e = await ready();
      e.addPlayer('a');
      e.setType('singles');
      expect(e.game!.a, isEmpty);
      e.addPlayer('a');
      e.addPlayer('b');
      expect(e.game!.isReady, isTrue);
    });

    test('startFromPair opens straight on the count screen with the tour data', () async {
      final (e, _, _, _) = await makeEngine();
      await e.startFromPair('s1', ['a', 'b'], ['c', 'd'], tour: {'ph': 1}, bo: 3);
      expect(e.mode, LiveMode.count);
      expect(e.game!.tour, {'ph': 1});
      expect(e.game!.bo, 3);
    });

    test('startFromSlots with a half full team opens setup', () async {
      final (e, _, _, _) = await makeEngine();
      await e.startFromSlots('s1', a: ['a'], b: []);
      expect(e.mode, LiveMode.setup);
      expect(e.game!.a, ['a']);
    });

    test('taps, serve, undo, game point, over', () async {
      final e = await ready();
      for (final u in ['a', 'b']) {
        e.addPlayer(u);
      }
      for (final u in ['c', 'd']) {
        e.addPlayer(u);
      }
      e.startMatch();
      expect(e.tap('A', 1), isTrue);
      expect(e.game!.serve, 'A');
      e.tap('B', 1);
      expect(e.game!.serve, 'B');
      e.undo();
      expect(e.game!.serve, 'A');
      expect(e.game!.sb, 0);
      expect(e.game!.firstAt, isNotNull);
      for (var i = 0; i < 20; i++) {
        e.tap('A', 1);
      }
      expect(e.game!.sa, 21);
      expect(e.game!.over, 'A');
      expect(e.tap('B', 1), isFalse, reason: 'a finished game does not change');
    });
  });

  group('save a finished game', () {
    Future<(LiveEngine, FakeBackend, LiveStore, List<dynamic>)> counting({int bo = 1}) async {
      final r = await makeEngine();
      final e = r.$1;
      await e.startFromPair('s1', ['a', 'b'], ['c', 'd'], bo: bo);
      return r;
    }

    test('single game: saves matches/{sid}_{gid}_0 with the web fields, then the same pairs play on', () async {
      final (e, b, _, res) = await counting();
      final gid = e.game!.gid;
      playGame(e, 'A');
      final r = await e.saveGame(true);
      expect(r, isNotNull);
      expect(b.matches.keys, ['s1_${gid}_0']);
      final m = b.matches.values.single;
      expect(m['games'], [
        {'a': 21, 'b': 10}
      ]);
      expect(m['teamA'], ['a', 'b']);
      expect(m['type'], 'md');
      expect(m['groupId'], 'g1');
      expect(m['sessionId'], 's1');
      expect(m['createdBy'], 'me');
      expect(m['confirmed'], false);
      expect(m['live'], true);
      expect(m['mode'], 'competition');
      expect(m['shuttles'], 0);
      expect(m['court'], isNull);
      expect(m['minutes'], inInclusiveRange(1, 180));
      expect(m.containsKey('changes'), isFalse);
      // continues: new gid, saved + 1, serve = winner, score 0
      expect(e.game!.saved, 1);
      expect(e.game!.gid, isNot(gid));
      expect(e.game!.sa + e.game!.sb, 0);
      expect(e.game!.serve, 'A');
      expect(e.mode, LiveMode.count);
      expect(res.length, 1);
    });

    test('a double tap and a second phone write one match', () async {
      final (e, b, _, _) = await counting();
      playGame(e, 'B');
      final f1 = e.saveGame(true);
      final f2 = e.saveGame(true);
      await Future.wait([f1, f2]);
      expect(b.matches.length, 1);
    });

    test('match id already saved on the server: no second match, still continues', () async {
      final (e, b, _, _) = await counting();
      b.matches['s1_${e.game!.gid}_0'] = {'x': 1};
      playGame(e, 'A');
      final r = await e.saveGame(true) as LiveResult;
      expect(r.created, isFalse);
      expect(b.matches.length, 1);
    });

    test('finish: board is removed, screen closes, onFinish fires', () async {
      final (e, b, _, res) = await counting();
      playGame(e, 'A');
      await e.saveGame(false);
      expect(e.game, isNull);
      expect(e.mode, LiveMode.closed);
      expect(res.length, 1);
      expect(b.boards.containsKey('s_s1'), isFalse);
    });

    test('best of 3: game 1 saved goes to gl and sw, deciding game decides the match and resets to 0-0', () async {
      final (e, b, _, _) = await counting(bo: 3);
      playGame(e, 'A');
      expect(lsEndOf(e), 'game');
      await e.saveGame(true);
      expect(e.game!.sw, {'A': 1, 'B': 0});
      expect(e.game!.gl.length, 1);
      playGame(e, 'B', other: 12);
      await e.saveGame(true);
      expect(e.game!.sw, {'A': 1, 'B': 1});
      expect(e.game!.gl.length, 2);
      playGame(e, 'A', other: 15);
      expect(lsEndOf(e), 'match');
      await e.saveGame(true);
      expect(e.game!.sw, {'A': 0, 'B': 0});
      expect(e.game!.gl, isEmpty);
      expect(b.matches.length, 3);
      expect(b.matches.keys.map((k) => k.substring(k.lastIndexOf('_') + 1)).toList(), ['0', '1', '2']);
    });

    test('rematch (bo 2) 1-1 is a draw', () async {
      final (e, _, _, _) = await counting(bo: 2);
      playGame(e, 'A');
      await e.saveGame(true);
      playGame(e, 'B');
      expect(lsEndOf(e), 'draw');
    });

    test('new pair: both teams empty, series reset, np flag, suggestion counts the last game', () async {
      final (e, _, _, _) = await counting();
      playGame(e, 'A');
      await e.saveGame('pair');
      expect(e.mode, LiveMode.setup);
      expect(e.game!.a, isEmpty);
      expect(e.game!.b, isEmpty);
      expect(e.game!.np, isTrue);
      expect(e.suggestNow(), isTrue);
      final g = e.game!;
      // a,b,c,d just played; e,f never: they must be in
      expect([...g.a, ...g.b], containsAll(['e', 'f']));
      expect(g.isReady, isTrue);
      e.startMatch();
      expect(e.game!.np, isFalse);
    });

    test('practice games are never saved', () async {
      final (e, b, _, _) = await makeEngine();
      e.tryPractice();
      e.startMatch();
      playGame(e, 'A');
      expect(await e.saveGame(true), isNull);
      expect(b.matches, isEmpty);
    });

    test('tournament game: closes and returns the result with the tour data and changes', () async {
      final (e, _, _, res) = await makeEngine();
      await e.startFromPair('s1', ['a', 'b'], ['c', 'd'], tour: {'ph': 2});
      e.openPlayers('a');
      e.addPlayer('e');
      e.playersDone();
      playGame(e, 'A');
      final r = await e.saveGame(true) as LiveResult;
      expect(r.tour, {'ph': 2});
      expect(r.changes.single['out'], 'a');
      expect(r.changes.single['in'], 'e');
      expect(e.mode, LiveMode.closed);
      expect(res.single, same(r));
    });

    test('score problem: nothing is written', () async {
      final (e, b, _, _) = await counting();
      e.game!.sa = 25;
      e.game!.sb = 5;
      e.game!.over = 'A';
      expect(await e.saveGame(true), isNull);
      expect(b.matches, isEmpty);
    });

    test('changes made during the game go into the match', () async {
      final (e, b, _, _) = await counting();
      e.openPlayers('a');
      e.addPlayer('e');
      e.playersDone();
      playGame(e, 'A');
      await e.saveGame(false);
      final ch = b.matches.values.single['changes'] as List;
      expect(ch.length, 1);
      expect(ch.single['out'], 'a');
    });
  });

  group('players editor (same setup boxes on a draft)', () {
    Future<LiveEngine> playing() async {
      final (e, _, _, _) = await makeEngine();
      await e.startFromPair('s1', ['a', 'b'], ['c', 'd']);
      e.tap('A', 1);
      e.tap('A', 1);
      e.tap('B', 1);
      return e;
    }

    test('tapping a player frees his slot and selects the team; the game keeps its score', () async {
      final e = await playing();
      e.openPlayers('c');
      expect(e.mode, LiveMode.players);
      expect(e.draft!.b, ['d']);
      expect(e.targetSide, 'B');
      expect(e.draftReady, isFalse);
      e.addPlayer('e');
      expect(e.draftReady, isTrue);
      expect(e.game!.b, ['c', 'd'], reason: 'the game is not touched before Done');
      e.playersDone();
      expect(e.game!.b, ['d', 'e']);
      expect([e.game!.sa, e.game!.sb], [2, 1]);
      expect(e.game!.hist.length, 3);
      expect(e.mode, LiveMode.count);
      expect(e.changeToast, isNotNull);
      expect(e.game!.changes.single, {'out': 'c', 'in': 'e', 'at': isA<int>(), 'sa': 2, 'sb': 1});
    });

    test('Undo puts the old lineup and the old change list back', () async {
      final e = await playing();
      e.openPlayers('c');
      e.addPlayer('e');
      e.playersDone();
      e.undoChange();
      expect(e.game!.b, ['c', 'd']);
      expect(e.game!.changes, isEmpty);
      expect(e.changeToast, isNull);
    });

    test('swap teams inside the editor moves only the draft, and records swap entries', () async {
      final e = await playing();
      e.openPlayers();
      e.swapTeams();
      expect(e.game!.a, ['a', 'b']);
      expect(e.draft!.a, ['c', 'd']);
      e.playersDone();
      expect(e.game!.a, ['c', 'd']);
      expect([e.game!.sa, e.game!.sb], [2, 1], reason: 'the score belongs to the side');
      expect(e.game!.changes.every((c) => c['swap'] == 1), isTrue);
      expect(e.game!.changes.length, 4);
    });

    test('Back drops the draft; unchanged Done just closes', () async {
      final e = await playing();
      e.openPlayers('a');
      expect(e.draftDirty, isTrue);
      e.playersBack();
      expect(e.draft, isNull);
      expect(e.game!.a, ['a', 'b']);
      e.openPlayers();
      expect(e.draftDirty, isFalse);
      e.playersDone();
      expect(e.game!.changes, isEmpty);
      expect(e.changeToast, isNull);
    });

    test('suggest in the editor counts the running game as the last game', () async {
      final e = await playing();
      e.openPlayers();
      expect(e.suggestNow(), isTrue);
      expect([...e.draft!.a, ...e.draft!.b], containsAll(['e', 'f']));
    });

    test('editor is closed on a finished game', () async {
      final e = await playing();
      playGame(e, 'A');
      e.openPlayers('a');
      expect(e.draft, isNull);
    });
  });

  group('board data (exactly the fields the web writes)', () {
    LiveGame g() => LiveGame(sid: 's1', a: ['a', 'b'], b: ['c', 'd'], gid: 'gid1', startedAt: 5, sa: 3, sb: 2, hist: [for (var i = 0; i < 305; i++) const HistPoint('A', 'A')]);
    Map<String, dynamic> build(LiveGame game) => buildBoardData(
        game: game, uid: 'me', dev: 'dev1', groupId: 'g1', scorerName: 'Me', swap: true, themeIdx: 0, teamColorsHex: const ['#111111', '#222222', '#333333', '#444444'], phase: 'count', now: 99);

    test('session board', () {
      final d = build(g());
      expect(d.keys.toSet(), {
        'hostId', 'dev', 'groupId', 'sid', 'type', 'a', 'b', 'test', 'swap', 'bo', 'sw', 'gl', 'sa', 'sb', 'serve', 'over', 'saved', 'theme', 'tc',
        'startedAt', 'updatedAt', 'hb', 'phase', 'scorer', 'hist', 'firstAt', 'tour', 'gid', 'hbAt', 'changes'
      });
      expect(d['hbAt'], FieldOp.serverTimestamp, reason: 'rules: hbAt == request.time');
      expect((d['hist'] as List).length, 300);
      expect(d['scorer'], {'uid': 'me', 'dev': 'dev1', 'name': 'Me'});
      expect(d['hostId'], 'me');
      // the rules' key lists accept it
      RuleKeys.check('liveGames/s_s1', d);
    });

    test('practice board has no scorer, hist, gid or hbAt', () {
      final d = build(g()..test = true);
      expect(d.containsKey('scorer'), isFalse);
      expect(d.containsKey('hbAt'), isFalse);
      expect(d.containsKey('hist'), isFalse);
      expect(d['test'], true);
    });

    test('a scorer name is cut to 60 characters', () {
      final m = scorerMap(uid: 'u', dev: 'd', name: 'x' * 80);
      expect((m['name'] as String).length, 60);
      expect(() => RuleKeys.check('liveGames/s_s1', {'scorer': {...m, 'extra': 1}}), throwsA(isA<RuleKeyError>()));
    });

    test('takeover names the old device in tkFrom and a new scorer', () {
      final nd = takeoverData(old: {'scorer': {'uid': 'u2', 'dev': 'old', 'name': 'N'}, 'sa': 4, 'sid': 's1'}, uid: 'me', dev: 'new', name: 'Me', now: 7);
      expect(nd['tkFrom'], 'old');
      expect(nd['scorer'], {'uid': 'me', 'dev': 'new', 'name': 'Me'});
      expect(nd['hostId'], 'me');
      expect(nd['sa'], 4);
      expect(nd['hbAt'], FieldOp.serverTimestamp);
      expect(takeoverData(old: {'scorer': {'dev': 'o'}}, uid: 'me', dev: 'n', name: '', now: 1, fresh: true)['phase'], 'setup');
    });
  });

  group('writes to the board', () {
    test('first tap goes out with the board id s_{sid}; later taps update the same doc; heartbeat adds hb + server hbAt', () async {
      final (e, b, _, _) = await makeEngine();
      await e.startFromPair('s1', ['a', 'b'], ['c', 'd']);
      e.tap('A', 1);
      await e.flush();
      expect(b.boards['s_s1']!['sa'], 1);
      expect(b.boards['s_s1']!['phase'], 'count');
      e.tap('B', 1);
      await e.flush();
      expect(b.boards['s_s1']!['sb'], 1);
      await e.heartbeatOnce();
      expect(b.writes.last, 'patch s_s1');
      expect(b.boards['s_s1']!['hbAt'], FieldOp.serverTimestamp);
    });

    test('practice board is liveGames/{uid} with test: true', () async {
      final (e, b, _, _) = await makeEngine();
      e.tryPractice();
      e.startMatch();
      e.tap('A', 1);
      await e.flush();
      expect(b.boards['me']!['test'], true);
      expect(b.boards.containsKey('s_s1'), isFalse);
    });

    test('a failed write shows the "Not synced" badge but counting goes on', () async {
      final (e, b, _, _) = await makeEngine();
      await e.startFromPair('s1', ['a', 'b'], ['c', 'd']);
      b.failBoardWrites = true;
      e.tap('A', 1);
      await e.flush();
      expect(e.syncBadge().level, SyncLevel.bad);
      expect(e.game!.sa, 1);
      b.failBoardWrites = false;
      e.tap('A', 1);
      await e.flush();
      expect(e.syncBadge().level, SyncLevel.none);
    });

    test('the running game survives a restart (phone copy)', () async {
      final (e, _, store, _) = await makeEngine();
      await e.startFromPair('s1', ['a', 'b'], ['c', 'd']);
      e.tap('A', 1);
      e.tap('B', 1);
      final again = store.loadGame()!;
      expect([again.sa, again.sb, again.sid, again.a], [1, 1, 's1', ['a', 'b']]);
    });

    test('exit removes the phone copy and the board', () async {
      final (e, b, store, _) = await makeEngine();
      await e.startFromPair('s1', ['a', 'b'], ['c', 'd']);
      e.tap('A', 1);
      await e.flush();
      expect(b.boards.containsKey('s_s1'), isTrue);
      await e.exit();
      await Future<void>.delayed(Duration.zero);
      expect(store.loadGame(), isNull);
      expect(b.boards.containsKey('s_s1'), isFalse);
    });

    test('the write gate refuses when the build is not a test build', () async {
      expect(liveWritesEnabled, isTrue, reason: 'unit tests run with the default GS_ENV=test');
      await expectLater(liveWrite('x', () async => 1, enabled: false), throwsA(isA<LiveWriteRefused>()));
      expect(await liveWrite('x', () async => 1, enabled: true), 1);
    });
  });

  group('entry check: one scorer per session', () {
    Map<String, dynamic> board({String dev = 'other', int hb = 0, String phase = 'count', List<String>? a, List<String>? b}) => {
          'sid': 's1', 'groupId': 'g1', 'a': a ?? ['a', 'b'], 'b': b ?? ['c', 'd'], 'sa': 5, 'sb': 3, 'bo': 1, 'serve': 'A', 'sw': {'A': 0, 'B': 0}, 'gl': [],
          'scorer': {'uid': 'u2', 'dev': dev, 'name': 'Zed'}, 'hbAt': DateTime.fromMillisecondsSinceEpoch(hb), 'phase': phase, 'gid': 'gx', 'startedAt': 5,
          'hist': [{'s': 'A', 'serve': 'A'}], 'changes': [], 'swap': true,
        };
    const now = 1700000000000;

    test('no board: ready', () async {
      final (e, _, _, _) = await makeEngine();
      expect((await e.open('s1')).kind, OpenKind.ready);
    });

    test('active board of another phone: asks (watch or take over)', () async {
      final (e, b, _, _) = await makeEngine();
      b.boards['s_s1'] = board(hb: now - 5000);
      final r = await e.open('s1');
      expect(r.kind, OpenKind.askOther);
      expect(r.board!['scorer']['name'], 'Zed');
      expect(e.takeoverNeedsConfirm(r.board!), isTrue);
    });

    test('stale board (heartbeat older than 60 s): taken over without a question and adopted', () async {
      final (e, b, _, _) = await makeEngine();
      b.boards['s_s1'] = board(hb: now - 120000);
      final r = await e.open('s1');
      expect(r.kind, OpenKind.adopted);
      expect(e.mode, LiveMode.count);
      expect([e.game!.sa, e.game!.sb], [5, 3]);
      expect(e.game!.hist.length, 1);
      expect(e.game!.gid, 'gx');
      expect(b.boards['s_s1']!['scorer'], {'uid': 'me', 'dev': e.dev, 'name': 'Me'});
      expect(b.boards['s_s1']!['tkFrom'], 'other');
    });

    test('a setup board is claimed without adopting its content', () async {
      final (e, b, _, _) = await makeEngine();
      b.boards['s_s1'] = board(hb: now - 5000, phase: 'setup', a: [], b: []);
      final r = await e.open('s1');
      expect(r.kind, OpenKind.ready);
      expect(e.mode, LiveMode.setup);
      expect(e.game!.sa, 0);
      expect(b.boards['s_s1']!['phase'], 'setup');
      expect(b.boards['s_s1']!['scorer']['dev'], e.dev);
    });

    test('my own device board: ready (resume)', () async {
      final (e, b, store, _) = await makeEngine();
      b.boards['s_s1'] = board(dev: store.deviceId, hb: now);
      expect((await e.open('s1')).kind, OpenKind.ready);
    });

    test('take over after the question', () async {
      final (e, b, _, _) = await makeEngine();
      b.boards['s_s1'] = board(hb: now - 5000);
      await e.open('s1');
      expect(await e.takeOver('s1'), isTrue);
      expect(e.mode, LiveMode.count);
      expect(e.game!.sa, 5);
    });

    test('when another phone takes over, this phone stops writing and watches', () async {
      final (e, b, store, _) = await makeEngine();
      await e.startFromPair('s1', ['a', 'b'], ['c', 'd']);
      e.tap('A', 1);
      await e.flush();
      final toasts = <String>[];
      e.toasts.listen(toasts.add);
      b.remote('s_s1', board(dev: 'newphone', hb: now));
      await Future<void>.delayed(Duration.zero);
      expect(e.game, isNull);
      expect(e.mode, LiveMode.watch);
      expect(store.loadGame(), isNull);
      expect(e.lostSid, 's1');
      expect(toasts.single, contains('Zed'));
      expect(e.watch!['scorer']['dev'], 'newphone');
      // and a write attempt is not made any more
      final before = b.writes.length;
      e.undo();
      await e.flush();
      expect(b.writes.length, before);
    });
  });

  group('watching another phone', () {
    Map<String, dynamic> raw({int sa = 1, int sb = 0, Object? over, String sid = 's1', int updated = 1, bool swap = false, String phase = 'count'}) => {
          'sid': sid, 'a': ['a', 'b'], 'b': ['c', 'd'], 'sa': sa, 'sb': sb, 'bo': 1, 'serve': 'A', 'over': over, 'updatedAt': updated, 'swap': swap, 'phase': phase,
          'scorer': {'uid': 'u2', 'dev': 'x', 'name': 'Z'}, 'hb': 1,
        };

    test('follows score updates, ignores a late older one, honours scorer swap xor mirror', () async {
      final (e, b, store, _) = await makeEngine();
      b.boards['s_s1'] = raw();
      e.startWatch('s_s1', {...raw(), 'id': 's_s1', 'sa': 1, 'sb': 0});
      b.remote('s_s1', raw(sa: 5, updated: 5));
      await Future<void>.delayed(Duration.zero);
      expect(e.watch!['sa'], 5);
      b.remote('s_s1', raw(sa: 3, updated: 3));
      await Future<void>.delayed(Duration.zero);
      expect(e.watch!['sa'], 5, reason: 'older update does not roll the score back');
      b.remote('s_s1', raw(sa: 6, updated: 6, swap: true));
      await Future<void>.delayed(Duration.zero);
      expect(e.swapped, isTrue);
      expect(e.leftSide, 'B');
      await e.swapSides(); // viewer mirror
      expect(e.swapped, isFalse);
      expect(store.mirror, isTrue);
    });

    test('game over then board removed: waits for the next game of the same session, then follows it', () async {
      final (e, b, _, _) = await makeEngine();
      final toasts = <String>[];
      e.toasts.listen(toasts.add);
      e.startWatch('s_s1', {...raw(sa: 21, over: 'A'), 'id': 's_s1', 'over': 'A'});
      b.remote('s_s1', null);
      await Future<void>.delayed(Duration.zero);
      expect(e.watchWaiting, isTrue);
      expect(e.mode, LiveMode.watch);
      b.remote('s_s1', raw(sa: 0, sb: 0, over: null, updated: 9));
      await Future<void>.delayed(Duration.zero);
      expect(e.watchWaiting, isFalse);
      expect(e.watch!['sa'], 0);
      expect(toasts.single, contains('Ann + Bob vs Cat + Dan'));
    });

    test('board removed while counting: the match has ended, watch closes', () async {
      final (e, b, _, _) = await makeEngine();
      e.startWatch('s_s1', {...raw(), 'id': 's_s1'});
      b.remote('s_s1', null);
      await Future<void>.delayed(Duration.zero);
      expect(e.mode, LiveMode.closed);
    });

    test('another session on the same board id: not followed', () async {
      final (e, b, _, _) = await makeEngine();
      e.startWatch('s_s1', {...raw(), 'id': 's_s1'});
      b.remote('s_s1', raw(sid: 'other', updated: 2));
      await Future<void>.delayed(Duration.zero);
      expect(e.mode, LiveMode.closed);
    });
  });

  group('swap sides (display only)', () {
    test('kept for the session, travels in the board, changes ends answer', () async {
      final (e, b, store, _) = await makeEngine();
      await e.startFromPair('s1', ['a', 'b'], ['c', 'd'], bo: 3);
      expect(e.sideOrder, ['A', 'B']);
      await e.swapSides();
      expect(e.sideOrder, ['B', 'A']);
      expect(store.swapOn('s1'), isTrue);
      expect(store.swapOn('other'), isFalse);
      await e.flush();
      expect(b.boards['s_s1']!['swap'], true);
      expect(e.game!.sa, 0, reason: 'data untouched');
    });

    test('"Change ends?" shows after game 1 of a match and is answered by the swap button', () async {
      final (e, _, _, _) = await makeEngine();
      await e.startFromPair('s1', ['a', 'b'], ['c', 'd'], bo: 3);
      expect(e.endsPrompt, isFalse);
      playGame(e, 'A');
      await e.saveGame(true);
      expect(e.endsCode, 'start-1');
      expect(e.endsPrompt, isTrue);
      await e.swapSides();
      expect(e.endsPrompt, isFalse);
    });
  });

  test('practice players have names', () {
    expect(lsMockName('__p3__'), isNotNull);
    expect(lsMockName('abc'), isNull);
  });
}

String? lsEndOf(LiveEngine e) => lsEnd(e.game!);
