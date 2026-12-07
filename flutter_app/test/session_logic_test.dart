import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/logic/session_logic.dart';
import 'package:godsmash/models/models.dart';

Session s({String date = '2026-12-07', String time = '18:00', double dur = 2, String status = ''}) =>
    Session.fromMap('s1', {
      'groupId': 'main',
      'date': date,
      'time': time,
      'duration': dur,
      'status': status,
      'players': ['a', 'b', 'c'],
    });

void main() {
  group('sessionWindow', () {
    test('18:00 Bangkok is 11:00 UTC', () {
      final w = sessionWindow(s())!;
      expect(DateTime.fromMillisecondsSinceEpoch(w.startMs, isUtc: true), DateTime.utc(2026, 12, 7, 11, 0));
      expect(w.endMs - w.startMs, 2 * 3600 * 1000);
      expect(w.timed, isTrue);
    });
    test('no time = whole day', () {
      final w = sessionWindow(s(time: ''))!;
      expect(w.timed, isFalse);
      expect(w.endMs - w.startMs, 24 * 3600 * 1000);
    });
    test('no date = null', () {
      expect(sessionWindow(s(date: '')), isNull);
    });
    test('missing duration defaults to 2 hours', () {
      final x = Session.fromMap('x', {'date': '2026-12-07', 'time': '18:00'});
      expect(x.durationHours, 2.0);
    });
  });

  group('sessionPhase', () {
    final start = DateTime.utc(2026, 12, 7, 11, 0);
    test('soon before start', () {
      expect(sessionPhase(s(), start.subtract(const Duration(minutes: 1))), SessionPhase.soon);
    });
    test('live inside the slot', () {
      expect(sessionPhase(s(), start.add(const Duration(minutes: 30))), SessionPhase.live);
    });
    test('over after the slot', () {
      expect(sessionPhase(s(), start.add(const Duration(hours: 2, minutes: 1))), SessionPhase.over);
    });
    test('cancelled is over', () {
      expect(sessionPhase(s(status: 'cancelled'), start.subtract(const Duration(days: 1))), SessionPhase.over);
    });
    test('untimed session is soon for the whole day', () {
      expect(sessionPhase(s(time: ''), DateTime.utc(2026, 12, 7, 15, 0)), SessionPhase.soon);
    });
  });

  group('splitSessions', () {
    final now = DateTime.utc(2026, 12, 7, 12, 0); // 19:00 Bangkok
    test('upcoming vs recent, 30-day cut, order', () {
      final list = [
        s(date: '2026-12-10'),
        s(date: '2026-12-08'),
        s(date: '2026-12-07'), // live (18:00-20:00 Bangkok)
        s(date: '2026-12-01'),
        s(date: '2026-12-05'),
        s(date: '2026-10-01'), // too old
        s(date: '2026-12-09', status: 'cancelled'),
        s(date: ''),
      ];
      final r = splitSessions(list, now);
      expect(r.upcoming.map((e) => e.date).toList(), ['2026-12-07', '2026-12-08', '2026-12-10']);
      expect(r.recent.map((e) => e.date).toList(), ['2026-12-09', '2026-12-05', '2026-12-01']);
    });
  });

  group('matchScore', () {
    test('games won, points, winner', () {
      final sc = matchScore(const [GameScore(a: 21, b: 15), GameScore(a: 18, b: 21), GameScore(a: 21, b: 19)]);
      expect(sc.a, 2);
      expect(sc.b, 1);
      expect(sc.pts, 6 - 3 + 2);
      expect(sc.games, 3);
      expect(matchWinner(sc), 'A');
    });
    test('empty and drawn games have no winner', () {
      expect(matchWinner(matchScore(const [])), isNull);
      expect(matchWinner(matchScore(const [GameScore(a: 21, b: 10), GameScore(a: 10, b: 21)])), isNull);
    });
    test('games with no score are skipped', () {
      final sc = matchScore(const [GameScore(), GameScore(a: 21, b: 5)]);
      expect(sc.games, 1);
      expect(matchWinner(sc), 'A');
    });
    test('gamesText', () {
      expect(gamesText(const [GameScore(a: 21, b: 15), GameScore(), GameScore(a: 18, b: 21)]), '21–15, 18–21');
    });
  });

  group('MatchRecord.fromMap', () {
    test('reads games and teams, tolerates bad fields', () {
      final m = MatchRecord.fromMap('m1', {
        'sessionId': 's1',
        'type': 'md',
        'teamA': ['a', 'b'],
        'teamB': ['c', 7, 'd'],
        'games': [
          {'a': 21, 'b': 15},
          'junk',
          {'a': 18.0, 'b': 21},
        ],
        'createdAt': 1700000000000,
        'confirmed': true,
      });
      expect(m.teamB, ['c', 'd']);
      expect(m.games.length, 2);
      expect(m.games[1].a, 18);
      expect(m.createdAtMs, 1700000000000);
      expect(m.confirmed, isTrue);
    });
  });
}
