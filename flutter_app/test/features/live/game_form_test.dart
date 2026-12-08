import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/live/logic/game_form.dart';

/// Mirrors the behaviour of the web "Add score" form (js/stats.js gameForm*)
void main() {
  GameForm form() => GameForm.blank('s1', 'any');

  test('blank: type md unless the session has one', () {
    expect(form().type, 'md');
    expect(GameForm.blank('s1', 'wd').type, 'wd');
    expect(GameForm.blank('s1', '').type, 'md');
  });

  test('pick: toggle, add, and a full team drops the oldest', () {
    final f = form();
    f.pick('A', 'a');
    f.pick('A', 'b');
    expect(f.teamA, ['a', 'b']);
    f.pick('A', 'c');
    expect(f.teamA, ['b', 'c']);
    f.pick('A', 'b');
    expect(f.teamA, ['c']);
    f.pick('B', 'd');
    expect(f.isTaken('A', 'd'), isTrue);
    expect(f.isTaken('A', 'c'), isFalse);
  });

  test('changing to singles trims the teams', () {
    final f = form()..teamA = ['a', 'b']..teamB = ['c', 'd'];
    f.setType('singles');
    expect(f.teamA, ['a']);
    expect(f.teamB, ['c']);
  });

  test('typing keeps digits, 2 at most, capped at 99', () {
    final f = form();
    expect(f.setScore('a', '2x1'), '21');
    expect(f.setScore('a', '123'), '12');
    expect(f.setScore('a', ''), '');
    expect(f.setScore('b', 'ab'), '');
  });

  test('step: empty starts at 20 (+) or 22 (-), stays within 0..cap', () {
    final f = form();
    f.step('a', 1, 30);
    expect(f.a, '21');
    f.step('b', -1, 30);
    expect(f.b, '21');
    f.a = '30';
    f.step('a', 1, 30);
    expect(f.a, '30');
    f.a = '0';
    f.step('a', -1, 30);
    expect(f.a, '0');
  });

  test('message: type both, bad, ok with the winner', () {
    final f = form();
    expect(f.message(31).kind, 'type');
    f.a = '21';
    f.b = '25';
    expect(f.message(31).kind, 'bad');
    f.a = '21';
    f.b = '18';
    final m = f.message(31);
    expect([m.kind, m.winner, m.score], ['ok', 'A', '21–18']);
    f.a = '19';
    f.b = '21';
    expect(f.message(31).winner, 'B');
  });

  test('blocker order: teams, scores, score problem, minutes', () {
    final f = form();
    expect(f.blocker(31)!.key, 'pickTeams');
    expect(f.blocker(31)!.args, {'n': 2});
    f.teamA = ['a', 'b'];
    f.teamB = ['c', 'd'];
    expect(f.blocker(31)!.key, 'scoreTypeBoth');
    f.a = '30';
    f.b = '20';
    expect(f.blocker(31)!.key, 'scoreLead2');
    f.a = '21';
    f.b = '19';
    expect(f.blocker(31), isNull);
    f.minutes = '200';
    expect(f.blocker(31)!.key, 'minutesRange');
    f.minutes = '25';
    expect(f.blocker(31), isNull);
  });

  test('cap 30 vs 31: 31-30 is only valid with cap 31... 30-29 with cap 30', () {
    final f = form()..teamA = ['a', 'b']..teamB = ['c', 'd'];
    f.a = '30';
    f.b = '29';
    expect(f.blocker(30), isNull);
    expect(f.blocker(31)!.key, 'scoreLead2');
    f.a = '31';
    f.b = '30';
    expect(f.blocker(31), isNull);
    expect(f.blocker(30)!.key, 'scoreMaxCap');
  });

  test('new match fields are what the rules and the web expect', () {
    final f = form()..teamA = ['a', 'b']..teamB = ['c', 'd']..a = '21'..b = '15'..minutes = '';
    final m = f.newMatch(groupId: 'g', date: '2026-12-07', mode: '', uid: 'me', now: 5);
    expect(m, {
      'type': 'md', 'teamA': ['a', 'b'], 'teamB': ['c', 'd'], 'games': [{'a': 21, 'b': 15}], 'minutes': null,
      'groupId': 'g', 'sessionId': 's1', 'date': '2026-12-07', 'mode': 'competition', 'court': null, 'shuttles': 0,
      'createdBy': 'me', 'createdAt': 5, 'confirmed': false,
    });
    f.minutes = '30';
    expect(f.update(uid: 'u', now: 9), {'type': 'md', 'teamA': ['a', 'b'], 'teamB': ['c', 'd'], 'games': [{'a': 21, 'b': 15}], 'minutes': 30, 'updatedBy': 'u', 'updatedAt': 9});
  });

  test('edit: one game fills the form, several games are refused', () {
    final f = GameForm.edit('s1', 'm1', type: 'xd', teamA: ['a', 'b'], teamB: ['c', 'd'], games: [(a: 21, b: 12)], minutes: 18)!;
    expect([f.id, f.type, f.a, f.b, f.minutes], ['m1', 'xd', '21', '12', '18']);
    expect(GameForm.edit('s1', 'm1', type: 'md', teamA: [], teamB: [], games: [(a: 21, b: 1), (a: 21, b: 2)]), isNull);
  });
}
