// The (i) rules text (tournament-v249 section 8), and the write guard + exact fields of the store.
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/tournament/engine.dart';
import 'package:godsmash/features/tournament/info_model.dart';
import 'package:godsmash/features/tournament/store.dart';

import 'support.dart';

String all(InfoModel m) => m.secs.map((x) => x.p.join(' ')).join(' | ');

void main() {
  setUp(loadEn);

  group('info sheet text (real English strings)', () {
    test('12 players', () {
      final txt = all(tourInfoModel(12, null));
      expect(txt, contains('Everyone plays 3 matches. 9 mix matches in all.'));
      expect(txt, contains('Players resting in each match: 8.'));
      expect(txt, contains('The top 8 play. Pairs, best with worst: #1+#8, #2+#7, #3+#6, #4+#5.'));
      expect(txt, contains('3rd place and the final'));
      expect(txt, contains('Best of 3: the first pair to 2 wins. Match 3 is played only if it is 1–1.'));
      expect(txt, contains('Most wins first, then point difference, then points scored'));
      expect(txt, contains('About 3h45–4h15 in all (15–17 matches, 15 minutes each'));
      expect(txt, contains('Change player'));
      expect(txt, contains('Players below the line are done'));
    });
    test('5, 7 and 4 players', () {
      final t5 = all(tourInfoModel(5, null));
      expect(t5, contains('Everyone plays 4 matches. 5 mix matches'));
      expect(t5, contains('resting in each match: 1.'));
      expect(t5, contains('The top 4 play. Pairs, best with worst: #1+#4, #2+#3.'));
      expect(t5, contains('final: #1+#4 against #2+#3'));
      final t7 = all(tourInfoModel(7, null));
      expect(t7, contains('#1+#6, #2+#5, #3+#4'));
      expect(t7, contains('play each other once (3 matches)'));
      expect(t7.contains('Best of 3'), isFalse);
      final t4 = all(tourInfoModel(4, null));
      expect(t4.contains('below the line'), isFalse);
      expect(t4, contains('resting in each match: 0.'));
    });
    test('out of range, format 1, and no holes for any size', () {
      expect(tourInfoModel(25, null).secs[0].p[0], 'Up to 20 players (now 25)');
      expect(tourInfoModel(8, tourNewV1(uids(8), seeded(1))).secs[0].p[0], t('tourRule8'));
      expect(tourInfoModel(6, tourNewV1(uids(6), seeded(1))).secs[0].p[0], t('tourRule6'));
      for (var n = 4; n <= 20; n++) {
        for (final s in tourInfoModel(n, null).secs) {
          for (final q in [...s.p, s.h]) {
            expect(RegExp(r'undefined|NaN|\{\w+\}').hasMatch(q), isFalse, reason: 'n=$n: $q');
          }
        }
      }
    });
  });

  group('write guard', () {
    test('only a test build may write', () {
      expect(tournamentWritesAllowedFor('test'), isTrue);
      expect(tournamentWritesAllowedFor('live'), isFalse);
      expect(tournamentWritesAllowedFor(''), isFalse);
      expect(() => tournamentWriteGuard('x', env: 'live'), throwsA(isA<TournamentWriteRefused>()));
      tournamentWriteGuard('x', env: 'test');
    });

    test('a live build refuses every write and nothing reaches the backend (even with live writes allowed in core)', () async {
      final b = FakeBackend();
      final s = FirestoreTournamentStore(reposFor(liveWrite, b), env: 'live');
      await expectLater(s.saveTourney('S1', {'v': 1}), throwsA(isA<TournamentWriteRefused>()));
      await expectLater(s.clearTourney('S1'), throwsA(isA<TournamentWriteRefused>()));
      await expectLater(s.saveHof('g1', {'sid': 'S1'}), throwsA(isA<TournamentWriteRefused>()));
      await expectLater(s.deleteHof('g1', 'S1'), throwsA(isA<TournamentWriteRefused>()));
      expect(b.opCount, 0);
      final r = FirestoreTournamentStore(reposFor(liveRead, b), env: 'test');
      await expectLater(r.saveTourney('S1', {'v': 1}), throwsA(isA<LiveWriteBlocked>()), reason: 'core guard is the second lock');
      expect(b.opCount, 0);
    });

    test('a test build writes exactly: sessions/{sid} {tourney} and groups/{gid}/hallOfFame/{sid}', () async {
      final b = FakeBackend();
      final s = FirestoreTournamentStore(reposFor(testEnv, b), env: 'test');
      final t = tourNew(uids(5), seeded(2));
      await s.saveTourney('S1', t);
      await s.clearTourney('S1');
      final rec = {'v': 1, 'sid': 'S1', 'gid': 'g1', 'date': '2026-10-24', 'n': 5, 'champion': {'uids': ['u0', 'u1'], 'names': ['A', 'B']}, 'runnerUp': null, 'third': null, 'finalScore': '2–0', 'finalGames': ['21–10'], 'outs': <Object>[], 'createdBy': 'u0', 'createdAt': 1};
      await s.saveHof('g1', rec);
      await s.deleteHof('g1', 'S1');
      final ops = b.commits.expand((c) => c).toList();
      expect(ops[0], isA<UpdateOp>());
      expect((ops[0] as UpdateOp).path, 'sessions/S1');
      expect((ops[0] as UpdateOp).fields.keys, ['tourney']);
      expect(((ops[0] as UpdateOp).fields['tourney'] as Map)['n'], 5);
      expect((ops[1] as UpdateOp).fields, {'tourney': FieldOp.delete});
      expect((ops[2] as SetOp).path, 'groups/g1/hallOfFame/S1');
      expect((ops[3] as DeleteOp).path, 'groups/g1/hallOfFame/S1');
    });

    test('a hall of fame record with a key outside the rules list is refused by core before the network', () async {
      final b = FakeBackend();
      final s = FirestoreTournamentStore(reposFor(testEnv, b), env: 'test');
      await expectLater(s.saveHof('g1', {'sid': 'S1', 'extra': 1}), throwsA(isA<RuleKeyError>()));
      expect(b.opCount, 0);
    });
  });
}
