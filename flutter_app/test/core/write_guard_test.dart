import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/data/collection_repo.dart';
import 'package:godsmash/core/data/guarded_writer.dart';
import 'package:godsmash/core/data/repos.dart';
import 'package:godsmash/core/data/rule_keys.dart';
import 'package:godsmash/core/data/write_guard.dart';
import 'package:godsmash/core/data/write_ops.dart';
import 'package:godsmash/core/env/app_env.dart';
import 'package:godsmash/core/models/core_models.dart';

/// Records what reaches the "database". Nothing here talks to Firebase.
class FakeBackend implements WriteBackend {
  final List<List<WriteOp>> commits = [];
  final List<String> created = [];
  final Set<String> existing = {};
  int _n = 0;

  int get opCount => commits.fold(0, (a, c) => a + c.length) + created.length;

  @override
  String newId(String collectionPath) => 'id${++_n}';

  @override
  Future<void> commit(List<WriteOp> ops) async => commits.add(List.of(ops));

  @override
  Future<bool> createIfAbsent(String path, Map<String, dynamic> data) async {
    if (existing.contains(path)) return false;
    existing.add(path);
    created.add(path);
    return true;
  }
}

GsRepos reposFor(AppEnv env, FakeBackend backend) =>
    GsRepos(env: env, db: () => throw StateError('no database in unit tests'), backend: backend);

final testEnv = AppEnv.parse(envName: 'test', testApiKey: 'k', testAppId: 'a', testSenderId: 's');
final liveRead = AppEnv.parse(envName: 'live');
final liveWrite = AppEnv.parse(envName: 'live', allowLiveWrites: true);

void main() {
  group('WriteGuard: the one rule', () {
    test('env=test: allowed', () => expect(WriteGuard(testEnv).allowed, isTrue));
    test('env=live, default: refused', () => expect(WriteGuard(liveRead).allowed, isFalse));
    test('env=live + GS_ALLOW_LIVE_WRITES=true: allowed', () => expect(WriteGuard(liveWrite).allowed, isTrue));

    test('check throws LiveWriteBlocked with a clear message', () {
      expect(
        () => WriteGuard(liveRead).check('set', 'sessions/s1'),
        throwsA(isA<LiveWriteBlocked>().having((e) => e.toString(), 'message', allOf(contains('sessions/s1'), contains('GS_ALLOW_LIVE_WRITES')))),
      );
      WriteGuard(testEnv).check('set', 'sessions/s1');
      WriteGuard(liveWrite).check('set', 'sessions/s1');
    });
  });

  group('GuardedWriter: a refused write never reaches the backend', () {
    test('live read-only: every write method fails and nothing is committed', () async {
      final b = FakeBackend();
      final w = GuardedWriter(WriteGuard(liveRead), b);
      await expectLater(w.setDoc('sessions/s1', {'a': 1}), throwsA(isA<LiveWriteBlocked>()));
      await expectLater(w.setDoc('sessions/s1', {'a': 1}, merge: true), throwsA(isA<LiveWriteBlocked>()));
      await expectLater(w.updateDoc('sessions/s1', {'a': 1}), throwsA(isA<LiveWriteBlocked>()));
      await expectLater(w.deleteDoc('sessions/s1'), throwsA(isA<LiveWriteBlocked>()));
      await expectLater(w.addDoc('sessions', {'a': 1}), throwsA(isA<LiveWriteBlocked>()));
      await expectLater(w.commitBatch([const DeleteOp('a/b'), const SetOp('c/d', {'x': 1})]), throwsA(isA<LiveWriteBlocked>()));
      await expectLater(w.createIfAbsent('matches/m1', {'x': 1}), throwsA(isA<LiveWriteBlocked>()));
      expect(b.opCount, 0);
    });

    test('env=test: writes reach the backend, in order', () async {
      final b = FakeBackend();
      final w = GuardedWriter(WriteGuard(testEnv), b);
      await w.setDoc('sessions/s1', {'a': 1});
      await w.updateDoc('sessions/s1', {'settled': {'x__y': true}, 'settledAt': FieldOp.serverTimestamp});
      await w.deleteDoc('sessions/s1');
      final id = await w.addDoc('polls', {'status': 'draft'});
      expect(id, 'id1');
      expect(b.commits.length, 4);
      expect(b.commits[0].single, isA<SetOp>());
      expect(b.commits[1].single, isA<UpdateOp>());
      expect(b.commits[2].single, isA<DeleteOp>());
      expect((b.commits[3].single as SetOp).path, 'polls/id1');
      expect(await w.createIfAbsent('matches/m1', {'x': 1}), isTrue);
      expect(await w.createIfAbsent('matches/m1', {'x': 1}), isFalse, reason: 'a game saved twice is one match');
    });

    test('env=live with GS_ALLOW_LIVE_WRITES=true: writes reach the backend', () async {
      final b = FakeBackend();
      final w = GuardedWriter(WriteGuard(liveWrite), b);
      await w.setDoc('sessions/s1', {'a': 1});
      expect(b.opCount, 1);
    });

    test('a batch with one refused op is refused as a whole', () async {
      final b = FakeBackend();
      await GuardedWriter(WriteGuard(testEnv), b).commitBatch(const [DeleteOp('a/b'), DeleteOp('c/d')]);
      expect(b.commits.single.length, 2);
    });
  });

  group('Repositories write only through the guard', () {
    test('live read-only: put, putMap, patch, remove, create, createIfFree, createLiveMatchIfFree all refuse', () async {
      final b = FakeBackend();
      final r = reposFor(liveRead, b);
      await expectLater(r.sessions.put(SessionDoc.fromMap('s1', {'groupId': 'main'})), throwsA(isA<LiveWriteBlocked>()));
      await expectLater(r.sessions.putMap('s1', {'groupId': 'main'}, merge: true), throwsA(isA<LiveWriteBlocked>()));
      await expectLater(r.polls.patch('p1', {'responses.u1': 0}), throwsA(isA<LiveWriteBlocked>()));
      await expectLater(r.polls.remove('p1'), throwsA(isA<LiveWriteBlocked>()));
      await expectLater(r.gear.create({'uid': 'u1', 'kind': 'racket'}), throwsA(isA<LiveWriteBlocked>()));
      await expectLater(r.matches.createIfFree('s1_g1_0', {'groupId': 'main'}), throwsA(isA<LiveWriteBlocked>()));
      await expectLater(r.matches.createLiveMatchIfFree('s1', 'g1', 0, {'groupId': 'main'}), throwsA(isA<LiveWriteBlocked>()));
      await expectLater(
        r.trashDoc(kind: 'session', collection: 'sessions', docId: 's1', label: 'x', deletedBy: 'u1'),
        throwsA(anything), // it reads the doc first, which this unit test has no database for; it never commits
      );
      expect(b.opCount, 0);
    });

    test('env=test: the same calls are written to the right paths', () async {
      final b = FakeBackend();
      final r = reposFor(testEnv, b);
      await r.sessions.put(SessionDoc.fromMap('s1', {'groupId': 'main', 'date': '2026-12-07'}));
      await r.members.patch(MemberDoc.idFor('main', 'u1'), {'nick': 'Jo'});
      await r.hallOfFame('main').putMap('s1', {'v': 1, 'sid': 's1', 'gid': 'main', 'n': 8, 'champion': {'uids': ['a', 'b'], 'names': ['A', 'B']}, 'createdBy': 'u1', 'createdAt': 1});
      await r.userPrivate.putMap('u1', {'health': {'weightKg': 70}}, merge: true);
      expect(await r.matches.createLiveMatchIfFree('s1', 'g1', 2, {'groupId': 'main'}), isTrue);
      expect(await r.matches.createLiveMatchIfFree('s1', 'g1', 2, {'groupId': 'main'}), isFalse);
      final paths = [for (final c in b.commits) (c.single).path];
      expect(paths, ['sessions/s1', 'members/main_u1', 'groups/main/hallOfFame/s1', 'userPrivate/u1']);
      expect(b.created, ['matches/s1_g1_2']);
      expect(GsRepos.withGroup({'a': 1}, 'main'), {'a': 1, 'groupId': 'main'});
    });
  });

  group('RuleKeys: the strict hasOnly lists of firestore.rules', () {
    test('hallOfFame refuses an extra key, also inside champion', () {
      final ok = {'v': 1, 'sid': 's', 'gid': 'g', 'date': 'x', 'n': 4, 'champion': {'uids': [], 'names': []}, 'createdBy': 'u', 'createdAt': 1};
      RuleKeys.check('groups/g/hallOfFame/s', ok);
      expect(() => RuleKeys.check('groups/g/hallOfFame/s', {...ok, 'extra': 1}), throwsA(isA<RuleKeyError>()));
      expect(() => RuleKeys.check('groups/g/hallOfFame/s', {...ok, 'champion': {'uids': [], 'names': [], 'score': 3}}), throwsA(isA<RuleKeyError>()));
    });

    test('userPrivate: health, mine and mine.about key lists', () {
      RuleKeys.check('userPrivate/u1', {'health': {'weightKg': 70, 'notes': 'x'}, 'mine': {'phone': '1', 'about': {'gender': 'm', 'daysFree': []}}, 'dob': '1990'});
      expect(() => RuleKeys.check('userPrivate/u1', {'health': {'bmi': 22}}), throwsA(isA<RuleKeyError>()));
      expect(() => RuleKeys.check('userPrivate/u1', {'mine': {'email': 'x'}}), throwsA(isA<RuleKeyError>()));
      expect(() => RuleKeys.check('userPrivate/u1', {'mine': {'about': {'birthYear': 1990}}}), throwsA(isA<RuleKeyError>()));
      RuleKeys.checkUpdate('userPrivate/u1', {'health.weightKg': 71});
      expect(() => RuleKeys.checkUpdate('userPrivate/u1', {'health.bmi': 22}), throwsA(isA<RuleKeyError>()));
    });

    test('liveGames session board: scorer is {uid, dev, name} only', () {
      RuleKeys.check('liveGames/s_s1', {'scorer': {'uid': 'u', 'dev': 'd', 'name': 'n'}});
      expect(() => RuleKeys.check('liveGames/s_s1', {'scorer': {'uid': 'u', 'dev': 'd', 'name': 'n', 'photo': 'p'}}), throwsA(isA<RuleKeyError>()));
      // other collections are not limited
      RuleKeys.check('sessions/s1', {'anything': 1});
    });

    test('the writer applies RuleKeys before the backend', () async {
      final b = FakeBackend();
      final w = GuardedWriter(WriteGuard(testEnv), b);
      await expectLater(w.setDoc('userPrivate/u1', {'health': {'bmi': 22}}), throwsA(isA<RuleKeyError>()));
      await expectLater(w.updateDoc('userPrivate/u1', {'health.bmi': 22}), throwsA(isA<RuleKeyError>()));
      expect(b.opCount, 0);
    });
  });

  test('Timestamp stays out of models: plainValue turns it into DateTime, deep', () {
    // Timestamp is a plain value class, usable without Firebase.initializeApp
    final ts = Timestamp.fromMillisecondsSinceEpoch(1764000000000);
    expect(plainValue({'a': [ts], 'b': {'c': ts}, 'd': 5}), {'a': [ts.toDate()], 'b': {'c': ts.toDate()}, 'd': 5});
    final doc = CourtDoc.fromMap('c', plainMap({'name': 'x', 'createdAt': ts}));
    expect(doc.createdAtMs, 1764000000000);
  });
}
