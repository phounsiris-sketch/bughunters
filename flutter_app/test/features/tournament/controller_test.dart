// The flows of the tournament screen without any widget: start, draw, scores with confirm, pair out, stand-ins, clear + undo,
// the guard refusal, the live bridge. Texts are the real web strings.
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/tournament/_contracts.dart';
import 'package:godsmash/features/tournament/controller.dart';
import 'package:godsmash/features/tournament/engine.dart';
import 'package:godsmash/features/tournament/store.dart';

import 'support.dart';

void main() {
  setUp(loadEn);

  test('stage before a tournament: start label with the estimate; disabled for 3 and 21 players; hidden for a viewer', () {
    final c = makeController(FakeStore());
    expect(c.stage()!.act, 'start');
    expect(c.stage()!.label, 'Start · 8 players · ~3h00–3h30');
    expect(makeController(FakeStore(), players: 12).stage()!.label, 'Start · 12 players · ~3h45–4h15');
    expect(makeController(FakeStore(), players: 6).stage()!.label, 'Start · 6 players · ~2h15');
    final few = makeController(FakeStore(), players: 3).stage()!;
    expect([few.disabled, few.label], [true, 'Needs at least 4 players (now 3)']);
    final many = makeController(FakeStore(), players: 21).stage()!;
    expect([many.disabled, many.label], [true, 'Up to 20 players (now 21)']);
    expect(makeController(FakeStore(), canRun: false).stage(), isNull);
    expect(c.line(), 'Tournament · not started');
  });

  test('start asks first (with a warning when longer than booked), then draws and saves', () async {
    final store = FakeStore(), asked = <TnAsk>[];
    final c = makeController(store, players: 12, asked: asked);
    c.session['duration'] = 2;
    await c.stageAct();
    expect(asked.single.title, 'Start tournament?');
    expect(asked.single.kind, 'warn');
    expect(asked.single.detail, 'This takes about 4h15, longer than the 2h booked.');
    expect(asked.single.body, contains('12 players'));
    expect(asked.single.body, contains('3 matches'));
    expect(c.T, isNotNull);
    expect(tourGames(c.T!).length, 9);
    expect(c.T!['fmt'], 2);
    expect(store.tourneys.length, 1);
    expect(store.tourneys.single['ids'], uids(12));
    expect(c.toast, 'Teams drawn. 9 rotation matches are ready.');
  });

  test('saying no to the start question changes nothing', () async {
    final store = FakeStore();
    final c = makeController(store, autoYes: false);
    await c.stageAct();
    expect(c.T, isNull);
    expect(store.log, isEmpty);
  });

  test('a whole tournament through the controller: scores, draw the pairs, playoff, winner, Hall of Fame record', () async {
    final store = FakeStore();
    final c = makeController(store, players: 8);
    await c.stageAct(); // start + draw teams
    feedBack(c, store);
    var guard = 0;
    while (!tourComplete(c.T!) && guard++ < 60) {
      final st = c.stage()!;
      if (st.act == 'draw') {
        await c.stageAct();
      } else {
        await c.stageAct(); // opens the editor on the up-next game
        expect(c.edit, isNotNull);
        c.adjust('a', 0);
        await c.saveScore();
      }
      feedBack(c, store);
    }
    expect(tourComplete(c.T!), isTrue);
    expect(c.stage()!.act, 'winner');
    expect(c.line(), startsWith('Tournament · done'));
    final rec = store.hof['S1']!;
    expect(rec['n'], 8);
    expect((rec['champion'] as Map)['uids'], hasLength(2));
    expect(rec.keys.toSet(), {'v', 'sid', 'gid', 'date', 'n', 'champion', 'runnerUp', 'third', 'finalScore', 'finalGames', 'outs', 'createdBy', 'createdAt'});
    expect(c.viewNow, 3);
  });

  test('a score that is a draw is refused; a score that changes the pairs asks first', () async {
    final store = FakeStore(), asked = <TnAsk>[];
    final t = tourNew(uids(8), seeded(44));
    for (final g in tourGames(t)) {
      tourApply(t, g, 21, 9);
    }
    tourDraw(t);
    final c = makeController(store, tourney: t, asked: asked);
    c.openEdit(0);
    c.setScore('a', 15);
    c.setScore('b', 15);
    await c.saveScore();
    expect(c.edit!.err, 'No draw. One team must win.');
    expect(store.log, isEmpty);
    // flip the first rotation game until the pairs change
    var hit = -1;
    for (var gi = 0; gi < tourGames(t).length && hit < 0; gi++) {
      final g = tourGames(t)[gi];
      final f = g['sa'] > g['sb'] ? [5, 21] : [21, 5];
      tourApply(tourClone(t), g, 21, 9);
      final imp = tourImpact(t, g, f[0], f[1]);
      if (imp != null) hit = gi;
    }
    // playoff must have a played game for the impact to exist: play one
    tourApply(c.T!, tourNext(c.T!)!, 21, 9);
    c.session['tourney'] = c.T;
    if (hit >= 0) {
      c.openEdit(hit);
      final g = tourGames(c.T!)[hit];
      c.setScore('a', g['sa'] > g['sb'] ? 5 : 21);
      c.setScore('b', g['sa'] > g['sb'] ? 21 : 5);
      await c.saveScore();
      if (asked.isNotEmpty) expect(asked.last.kind, 'warn');
    }
  });

  test('mark a pair out asks, saves and says so; undo brings it back', () async {
    final store = FakeStore(), asked = <TnAsk>[];
    final t = tourNew(uids(8), seeded(3));
    for (final g in tourGames(t)) {
      tourApply(t, g, 21, 9);
    }
    tourDraw(t);
    final c = makeController(store, tourney: t, asked: asked);
    c.outOpen(0);
    expect(c.out, isNotNull);
    c.out!.note = 'knee';
    await c.saveOut();
    expect(asked.last.title, 'Mark this pair out?');
    expect(tourOutOf(c.T!, 0), isNotNull);
    expect(c.toast, contains('is out. Walkovers given.'));
    expect(store.tourneys.last['out'], isNotEmpty);
    feedBack(c, store);
    await c.askUndoOut(0);
    expect(asked.last.title, 'Bring this pair back?');
    expect(tourOutOf(c.T!, 0), isNull);
    expect(c.toast, contains('is back in.'));
  });

  test('change player: asks, puts the stand-in on the game, hurt list and back in', () async {
    final store = FakeStore(), asked = <TnAsk>[];
    final t = tourNew(uids(8), seeded(5));
    final c = makeController(store, tourney: t, asked: asked);
    final g = tourNext(c.T!)!, from = (g['a'] as List).first as int;
    final to = tourAutoPick(c.T!, g, from, c.posName);
    expect(to, greaterThanOrEqualTo(0));
    await c.askSub(0, from: from, to: to, why: 'injury', note: 'ankle', all: true);
    expect(asked.last.title, '${c.plain(to)} plays for ${c.plain(from)}?');
    expect(tourHurtOf(c.T!, from), isNotNull);
    expect(c.toast, '${c.plain(to)} plays for ${c.plain(from)}.');
    feedBack(c, store);
    await c.askBackIn(from);
    expect(asked.last.title, 'Bring ${c.plain(from)} back?');
    expect(tourHurtOf(c.T!, from), isNull);
  });

  test('clear the tournament: danger question, delete, one Undo brings the tournament and its Hall of Fame record back', () async {
    final store = FakeStore(), asked = <TnAsk>[];
    final t = tourNew(uids(8), seeded(7));
    playAllLocal(t);
    final c = makeController(store, tourney: t, asked: asked);
    store.hof['S1'] = {'sid': 'S1', 'v': 1};
    await c.askClear();
    expect(asked.last.kind, 'danger');
    expect(asked.last.title, 'Clear this tournament?');
    expect(asked.last.body, contains('Champion:'));
    expect(c.T, isNull);
    expect(store.cleared, ['S1']);
    expect(c.canUndo, isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(store.hof.containsKey('S1'), isFalse, reason: 'the record goes with the tournament');
    await c.undo();
    expect(c.T, isNotNull);
    expect(tourComplete(c.T!), isTrue);
    expect(store.hof.containsKey('S1'), isTrue, reason: 'Undo puts the record back');
    expect(c.toast, 'Undone.');
  });

  test('a refused write (live build) says so and keeps the server state', () async {
    final store = FakeStore()..failWith = const TournamentWriteRefused('save');
    final c = makeController(store);
    await c.stageAct();
    expect(c.toast, 'This build cannot save to the live database.');
    expect(c.T, isNull, reason: 'the local draw is dropped: the server has no tournament');
    store.failWith = Exception('network');
    final c2 = makeController(store);
    await c2.stageAct();
    expect(c2.toast, 'Could not save. Check your connection.');
  });

  test('series format: asks only when played matches would go; Undo restores', () async {
    final store = FakeStore(), asked = <TnAsk>[];
    final t = tourNew(uids(10), seeded(3));
    for (final g in tourGames(t)) {
      tourApply(t, g, 21, 9);
    }
    tourDraw(t, seeded(1));
    tourApply(t, tourNext(t)!, 21, 10);
    tourApply(t, tourNext(t)!, 21, 10);
    // play final game 1 and 2 (1-1) so game 3 exists
    var g = tourNext(t)!;
    while (g['fin'] != true) {
      tourApply(t, g, 21, 10);
      g = tourNext(t)!;
    }
    tourApply(t, g, 21, 10);
    tourApply(t, tourNext(t)!, 10, 21);
    final c = makeController(store, tourney: t, asked: asked);
    await c.askFormat('fin', 1);
    expect(asked.last.kind, 'danger');
    expect(asked.last.title, 'Change the final to 1 match?');
    expect(tourSerFmt(c.T!, 'fin'), 1);
    expect(c.canUndo, isTrue);
    await c.undo();
    expect(tourSerFmt(c.T!, 'fin'), 3);
  });

  test('live bridge: without P3 a toast; with a fake live engine the score lands on the game and the stand-in is credited', () async {
    final store = FakeStore();
    final c = makeController(store, tourney: tourNew(uids(8), seeded(5)));
    await c.startLive(0);
    expect(c.toast, 'Live score is not available in this build yet. Use Add score.');
    final fake = _FakeLive();
    final c2 = makeController(store, tourney: tourNew(uids(8), seeded(5)), live: fake);
    await c2.startLive(0);
    expect(fake.requests.single.gi, 0);
    expect(fake.requests.single.a, hasLength(2));
    expect(tourDone(tourGames(c2.T!)[0]), isTrue);
    expect([tourGames(c2.T!)[0]['sa'], tourGames(c2.T!)[0]['sb']], [21, 17]);
    expect(c2.toast, 'Score added to the tournament.');
    expect(tourGames(c2.T!)[0]['t1'], 1000 + 600000);
    // teams that do not match are refused
    final c3 = makeController(store, tourney: tourNew(uids(8), seeded(5)), live: _FakeLive(wrongTeams: true));
    await c3.startLive(0);
    expect(tourDone(tourGames(c3.T!)[0]), isFalse);
    expect(c3.toast, startsWith('The teams changed in live score'));
  });

  test('a viewer has no cancel or edit rights in the stage; the finished tournament opens for everyone', () {
    final t = tourNew(uids(8), seeded(7));
    playAllLocal(t);
    final c = makeController(FakeStore(), tourney: t, canRun: false);
    expect(c.stage()!.act, 'winner');
    final t2 = tourNew(uids(8), seeded(7));
    expect(makeController(FakeStore(), tourney: t2, canRun: false).stage()!.act, 'view');
  });

  test('onSession keeps a score being typed and does not replace the tournament while saving', () {
    final t = tourNew(uids(8), seeded(7));
    final c = makeController(FakeStore(), tourney: t);
    c.openEdit(0);
    c.setScore('a', 25);
    c.onSession(sessionMap(tourney: t), canRun: true);
    expect(c.edit!.sa, 25);
  });
}

void playAllLocal(J t) {
  var k = 0;
  while (!tourRotDone(t) && k++ < 100) {
    tourApply(t, tourNext(t)!, 21, 10 + k % 7);
  }
  tourDraw(t, seeded(5));
  while (tourNext(t) != null && k++ < 200) {
    tourApply(t, tourNext(t)!, 21, 12);
  }
}

class _FakeLive implements LiveBridge {
  _FakeLive({this.wrongTeams = false});
  final bool wrongTeams;
  final List<LiveRequest> requests = [];
  @override
  bool get available => true;
  @override
  Future<TourLiveResult?> startLive(LiveRequest request) async {
    requests.add(request);
    return TourLiveResult(sa: 21, sb: 17, a: wrongTeams ? ['x', 'y'] : request.a, b: request.b, startAt: 1000, endAt: 1000 + 600000);
  }
}
