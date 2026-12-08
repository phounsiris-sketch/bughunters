import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/bill/_contracts.dart';
import 'package:godsmash/features/bill/bill_service.dart';

import 'helpers.dart';

class FakeBackend implements WriteBackend {
  final List<List<WriteOp>> commits = [];
  int _n = 0;
  @override
  String newId(String collectionPath) => 'id${++_n}';
  @override
  Future<void> commit(List<WriteOp> ops) async => commits.add(List.of(ops));
  @override
  Future<bool> createIfAbsent(String path, Map<String, dynamic> data) async => true;
  List<WriteOp> get all => [for (final c in commits) ...c];
}

class FakeReads implements BillReads {
  final Map<String, PollDoc> polls = {};
  final Map<String, SessionDoc> sessions = {};
  final Map<String, Map<String, dynamic>> docs = {};
  final Map<String, Map<String, dynamic>> trash = {};
  List<({String id, Map<String, dynamic> data})> matches = [];
  bool hof = false;
  @override
  Future<PollDoc?> poll(String id) async => polls[id];
  @override
  Future<SessionDoc?> session(String id) async => sessions[id];
  @override
  Future<Map<String, dynamic>?> docData(String collection, String id) async => docs['$collection/$id'];
  @override
  Future<List<({String id, Map<String, dynamic> data})>> matchesOfSession(String gid, String sid) async => matches;
  @override
  Future<bool> hofExists(String gid, String sid) async => hof;
  @override
  Future<Map<String, dynamic>?> trashEntry(String id) async => trash[id];
}

final testEnv = AppEnv.parse(envName: 'test', testApiKey: 'k', testAppId: 'a', testSenderId: 's');
final liveRead = AppEnv.parse(envName: 'live');

void main() {
  setUpAll(installTestI18n);

  late FakeBackend backend;
  late FakeReads reads;
  late BillService svc;

  setUp(() {
    backend = FakeBackend();
    reads = FakeReads();
    final repos = GsRepos(env: testEnv, db: () => throw StateError('no database in unit tests'), backend: backend);
    svc = BillService(repos: repos, reads: reads, env: 'test');
  });

  group('the single write guard', () {
    test('refuses unless GS_ENV is test', () {
      expect(() => billWriteGuard('x', env: 'live'), throwsA(isA<BillWriteRefused>()));
      expect(() => billWriteGuard('x', env: ''), throwsA(isA<BillWriteRefused>()));
      billWriteGuard('x', env: 'test');
    });
    test('a live service writes nothing, for every write method', () async {
      final repos = GsRepos(env: liveRead, db: () => throw StateError('none'), backend: backend);
      final live = BillService(repos: repos, reads: reads, env: 'live');
      final s = ses({});
      final calls = <Future<Object?> Function()>[
        () => live.createPolls('g', [{}]),
        () => live.updatePoll('p', {}),
        () => live.vote(poll({}), 'u', 0, groupMin: 4, canManage: true),
        () => live.cancelPoll('p', 'u'),
        () => live.createSessions('g', [{}]),
        () => live.updateSession('s', {}),
        () => live.settleTransfers('s', ['a__b'], true),
        () => live.answerDinner('s', 'u', true),
        () => live.deleteSessionCascade(s, uid: 'u'),
        () => live.undo('x'),
        () => live.publishBill(s, {}),
      ];
      for (final c in calls) {
        await expectLater(Future<Object?>.sync(c), throwsA(isA<BillWriteRefused>()));
      }
      expect(backend.commits, isEmpty);
    });
  });

  group('polls', () {
    test('createPolls adds the group and the server time, nothing else', () async {
      await svc.createPolls('g1', [{'createdBy': 'u', 'status': 'draft', 'answers': ['Join', 'Skip']}]);
      final op = backend.all.single as SetOp;
      expect(op.path, startsWith('polls/'));
      expect(op.data['groupId'], 'g1');
      expect(op.data['createdAt'], FieldOp.serverTimestamp);
    });

    test('vote writes the dotted answer and the log', () async {
      final p = poll({'closesAt': DateTime.now().millisecondsSinceEpoch + 100000});
      await svc.vote(p, 'u', 0, groupMin: 4, canManage: false);
      final op = backend.all.single as UpdateOp;
      expect(op.path, 'polls/p');
      expect(op.fields['responses.u'], 0);
      expect((op.fields['voteLog.u'] as Map)['by'], 'u');
    });

    test('vote after the deadline or on a closed poll is refused', () async {
      await expectLater(svc.vote(poll({'closesAt': 1}), 'u', 0, groupMin: 4, canManage: false), throwsA(isA<BillError>().having((e) => e.key, 'key', 'votingClosed')));
      await expectLater(svc.vote(poll({'status': 'confirmed'}), 'u', 0, groupMin: 4, canManage: false), throwsA(isA<BillError>().having((e) => e.key, 'key', 'pollClosed')));
      expect(backend.commits, isEmpty);
    });

    test('an old poll: a plain member cannot vote, a manager moves it to the new shape', () async {
      final old = PollDoc('o', {'groupId': 'g', 'status': 'draft', 'closesAt': DateTime.now().millisecondsSinceEpoch + 100000, 'options': [{'date': '2026-10-10'}], 'votes': {'0': ['a']}});
      await expectLater(svc.vote(old, 'u', 0, groupMin: 4, canManage: false), throwsA(isA<BillError>().having((e) => e.key, 'key', 'pollLegacyReadOnly')));
      await svc.vote(old, 'u', 0, groupMin: 4, canManage: true);
      final op = backend.all.single as UpdateOp;
      expect(op.fields['votes'], FieldOp.delete);
      expect(op.fields['responses'], {'a': 0, 'u': 0});
    });

    test('confirmPoll: one batch, a session for the Join players and the poll marked confirmed', () async {
      reads.polls['p'] = poll({'minPlayers': 2, 'responses': {'a': 0, 'b': 0, 'c': 1}});
      final id = await svc.confirmPoll('p', actingUid: 'a', canManage: true, groupMin: 4, courtOf: (_) => (court: CourtDoc('c1', {'name': 'One', 'location': 'T', 'groupId': 'g'}), price: 90000.0));
      expect(backend.commits.length, 1);
      final ops = backend.commits.single;
      final set = ops[0] as SetOp;
      final upd = ops[1] as UpdateOp;
      expect(set.path, 'sessions/$id');
      expect(set.data['players'], ['a', 'b']);
      expect(set.data['groupId'], 'g');
      expect(set.data['pollId'], 'p');
      expect(set.data['pricePerHour'], 90000);
      expect(set.data['calculated'], false);
      expect(set.data['createdAt'], FieldOp.serverTimestamp);
      expect(upd.path, 'polls/p');
      expect(upd.fields['status'], 'confirmed');
      expect(upd.fields['sessionId'], id);
      expect(upd.fields['confirmedPlayers'], ['a', 'b']);
    });

    test('confirmPoll refuses too few players, a stranger and a closed poll', () async {
      reads.polls['p'] = poll({'minPlayers': 4, 'responses': {'a': 0}});
      ({CourtDoc? court, double price}) none(String _) => (court: null, price: 0.0);
      await expectLater(svc.confirmPoll('p', actingUid: 'a', canManage: true, groupMin: 4, courtOf: none), throwsA(isA<BillError>().having((e) => e.key, 'key', 'needMinPlayers')));
      await expectLater(svc.confirmPoll('p', actingUid: 'x', canManage: false, groupMin: 4, courtOf: none), throwsA(isA<BillError>().having((e) => e.key, 'key', 'noPermission')));
      reads.polls['p'] = poll({'status': 'confirmed'});
      await expectLater(svc.confirmPoll('p', actingUid: 'a', canManage: true, groupMin: 4, courtOf: none), throwsA(isA<BillError>().having((e) => e.key, 'key', 'pollClosed')));
      expect(backend.commits, isEmpty);
    });

    test('editing a confirmed poll writes the poll and its session in one batch', () async {
      await svc.editPoll('p', {'date': '2026-10-11'}, sessionChanges: {'date': '2026-10-11'}, sessionId: 's');
      expect(backend.commits.length, 1);
      expect(backend.commits.single.map((o) => o.path), ['polls/p', 'sessions/s']);
      await svc.editPoll('p', {'note': 'x'});
      expect(backend.commits.length, 2);
    });

    test('cancel writes status, time and who', () async {
      await svc.cancelPoll('p', 'u');
      final f = (backend.all.single as UpdateOp).fields;
      expect(f['status'], 'cancelled');
      expect(f['cancelledBy'], 'u');
      expect(f.containsKey('cancelledAt'), isTrue);
    });

    test('voteForOthers uses the fresh poll and refuses a stranger', () async {
      reads.polls['p'] = poll({'minPlayers': 4, 'responses': {'a': 0}});
      await expectLater(svc.voteForOthers('p', {'a': 0}, {'a': 0, 'b': 0}, byUid: 'x', canManage: false, groupMin: 4), throwsA(isA<BillError>()));
      await svc.voteForOthers('p', {'a': 0}, {'a': 0, 'b': 0}, byUid: 'org', canManage: true, groupMin: 4);
      final f = (backend.all.single as UpdateOp).fields;
      expect(f['responses.b'], 0);
      expect(f.containsKey('responses.a'), isFalse, reason: 'unchanged rows are not written');
    });

    test('pollApplySwap moves the answer, or does nothing', () async {
      reads.polls['p'] = poll({'responses': {'mb': 0}});
      expect(await svc.pollApplySwap('p', 'mb', 'n', 'org'), isTrue);
      expect((backend.all.single as UpdateOp).fields['responses.n'], 0);
      expect(await svc.pollApplySwap('p', 'zz', 'n', 'org'), isFalse);
      expect(backend.commits.length, 1);
    });

    test('deleting a poll moves only the poll to the trash', () async {
      reads.docs['polls/p'] = {'groupId': 'g', 'status': 'confirmed'};
      final tid = await svc.deletePoll(poll({'status': 'confirmed'}), label: 'L', uid: 'u');
      final ops = backend.commits.single;
      expect(ops.length, 2);
      expect((ops[0] as SetOp).path, 'trash/$tid');
      expect((ops[0] as SetOp).data['kind'], 'poll');
      expect((ops[0] as SetOp).data['deletedBy'], 'u');
      expect((ops[0] as SetOp).data['groupId'], 'g');
      expect(ops[1], isA<DeleteOp>());
      expect(ops[1].path, 'polls/p');
    });
  });

  group('sessions and payments', () {
    test('createSessions: group, server time, ids back', () async {
      final ids = await svc.createSessions('g1', [{'date': 'a'}, {'date': 'b'}]);
      expect(ids.length, 2);
      final op = backend.all.first as SetOp;
      expect(op.data['groupId'], 'g1');
      expect(op.data['createdAt'], FieldOp.serverTimestamp);
    });

    test('updateSession with a tournament cancel deletes the field', () async {
      await svc.updateSession('s', {'players': ['a']}, ex: const PlayersEx(cancelTournament: true));
      expect((backend.all.single as UpdateOp).fields['tourney'], FieldOp.delete);
      await svc.updateSession('s', {'players': ['a']}, ex: const PlayersEx(tourney: {'v': 1}));
      expect(((backend.all.last as UpdateOp).fields['tourney'] as Map)['v'], 1);
    });

    test('settle reads the fresh session and writes only the marks', () async {
      reads.sessions['s'] = ses({'courtCost': 200000, 'courtPayer': 'a'});
      await svc.settleTransfers('s', ['b__a'], true);
      final f = (backend.all.single as UpdateOp).fields;
      expect(f.keys.toSet(), {'settled.b__a', 'settledAt.b__a', 'status'});
      await expectLater(svc.settleTransfers('gone', ['x'], true), throwsA(isA<BillError>()));
    });

    test('publishBill keeps paid marks of unchanged payments and sets calculated + billAt', () async {
      final old = ses({'courtCost': 200000, 'courtPayer': 'a', 'settled': {'b__a': true}});
      final data = {...old.toMap()}..remove('settled');
      final out = await svc.publishBill(old, data);
      final f = (backend.all.single as UpdateOp).fields;
      expect(f['calculated'], true);
      expect(f['billAt'], isA<int>());
      expect(f['settled'], {'b__a': true});
      expect(f['status'], 'active');
      expect(out['settled'], {'b__a': true});
    });

    test('details only never touches the bill', () async {
      await svc.saveDetailsOnly('s', {'date': 'd', 'time': 't', 'duration': 2, 'courtId': 'c', 'courtName': 'n', 'courtLocation': null, 'pricePerHour': 1, 'players': ['a'], 'courtCost': 99});
      final f = (backend.all.single as UpdateOp).fields;
      expect(f.containsKey('courtCost'), isFalse);
      expect(f.keys.toSet(), {'date', 'time', 'duration', 'courtId', 'courtName', 'courtLocation', 'pricePerHour', 'players'});
    });

    test('dinner answer is a dotted key', () async {
      await svc.answerDinner('s', 'u', true);
      expect((backend.all.single as UpdateOp).fields, {'dinnerPoll.u': true});
    });

    test('billChangedMeanwhile compares billAt', () async {
      reads.sessions['s'] = ses({'billAt': 5});
      expect(await svc.billChangedMeanwhile('s', 5), isFalse);
      expect(await svc.billChangedMeanwhile('s', 4), isTrue);
    });
  });

  group('the players gate (js sessionPlayersGate)', () {
    const port = NoTournamentPort();
    test('no change', () => expect(decidePlayers(ses({}), ['d', 'c', 'b', 'a'], port).ex, isNull));
    test('no tournament: a swap goes to the poll, any other change just saves', () {
      final sw = decidePlayers(ses({}), ['a', 'b', 'c', 'n'], port);
      expect(sw.ask, isFalse);
      expect(sw.ex!.swapFrom, 'd');
      expect(sw.ex!.swapTo, 'n');
      expect(sw.ex!.tourney, isNull);
      final cnt = decidePlayers(ses({}), ['a', 'b', 'c'], port);
      expect(cnt.ask, isFalse);
      expect(cnt.ex, isNull);
    });
    test('a running tournament: a count change asks first', () {
      final d = decidePlayers(ses({'tourney': {'v': 1, 'ids': ['a', 'b', 'c', 'd']}}), ['a', 'b', 'c'], port);
      expect(d.ask, isTrue);
    });
    test('a running tournament: a swap the engine cannot do asks, one it can goes along', () {
      final s = ses({'tourney': {'v': 1, 'ids': ['a', 'b', 'c', 'd']}});
      expect(decidePlayers(s, ['a', 'b', 'c', 'n'], port).ask, isTrue);
      final d = decidePlayers(s, ['a', 'b', 'c', 'n'], _SwapPort());
      expect(d.ask, isFalse);
      expect(d.ex!.tourney!['swapped'], 'n');
    });
  });

  group('delete cascade (v241) and Undo', () {
    SessionDoc session() => ses({'courtName': 'One', 'pollId': 'p'}, id: 's1');
    void seed({int games = 0, bool hof = false}) {
      reads.docs['sessions/s1'] = session().toMap();
      reads.docs['polls/p'] = poll({'status': 'confirmed', 'sessionId': 's1'}).toMap();
      reads.docs['groups/g/hallOfFame/s1'] = {'v': 1};
      reads.matches = [for (var i = 0; i < games; i++) (id: 's1_g_$i', data: <String, dynamic>{'teamA': ['a'], 'teamB': ['b']})];
      reads.hof = hof;
    }

    test('games, record, session, poll in that order, one Undo string', () async {
      seed(games: 3, hof: true);
      final ids = await svc.deleteSessionCascade(session(), uid: 'u', linkedPoll: poll({'status': 'confirmed', 'sessionId': 's1'}));
      final kinds = [for (final c in backend.commits) ((c.first as SetOp).data['kind'])];
      expect(kinds, ['matches', 'hof', 'session', 'poll']);
      final parts = ids.split(',');
      expect(parts.length, 4, reason: 'session, poll, record and one games entry');
    });

    test('the undo string starts with the session, then poll, record, games', () async {
      seed(games: 2, hof: true);
      final ids = (await svc.deleteSessionCascade(session(), uid: 'u', linkedPoll: poll({'status': 'confirmed', 'sessionId': 's1'}))).split(',');
      final sessionTrash = backend.commits[2].first.path.split('/').last;
      final pollTrash = backend.commits[3].first.path.split('/').last;
      final hofTrash = backend.commits[1].first.path.split('/').last;
      final matchTrash = backend.commits[0].first.path.split('/').last;
      expect(ids, [sessionTrash, pollTrash, hofTrash, matchTrash]);
    });

    test('the matches go in the trash entry as items and are deleted in the same batch', () async {
      seed(games: 2);
      await svc.deleteSessionCascade(session(), uid: 'u');
      final first = backend.commits.first;
      final entry = (first.first as SetOp).data;
      expect(entry['kind'], 'matches');
      expect((entry['items'] as List).length, 2);
      expect(first.whereType<DeleteOp>().map((d) => d.path), ['matches/s1_g_0', 'matches/s1_g_1']);
    });

    test('no games, no record, no poll: only the session moves', () async {
      seed();
      final ids = await svc.deleteSessionCascade(session(), uid: 'u');
      expect(backend.commits.length, 1);
      expect(ids.split(',').length, 1);
    });

    test('a poll that is not confirmed for this session stays', () async {
      seed();
      await svc.deleteSessionCascade(session(), uid: 'u', linkedPoll: poll({'status': 'draft'}));
      expect(backend.commits.length, 1);
      await svc.deleteSessionCascade(session(), uid: 'u', linkedPoll: poll({'status': 'confirmed', 'sessionId': 'other'}));
      expect(backend.commits.length, 2);
    });

    test('more than 200 games are chunked into several entries', () async {
      seed(games: 450);
      final ids = await svc.deleteSessionCascade(session(), uid: 'u');
      final matchEntries = backend.commits.where((c) => (c.first as SetOp).data['kind'] == 'matches');
      expect(matchEntries.length, 3);
      expect(ids.split(',').length, 4);
    });

    test('Undo puts the session, then its games back and removes the trash entries', () async {
      reads.trash['t1'] = {'collection': 'sessions', 'docId': 's1', 'data': {'groupId': 'g', 'date': 'd'}};
      reads.trash['t2'] = {'collection': 'matches', 'docId': 's1', 'items': [{'id': 'm1', 'data': {'teamA': ['a']}}]};
      final restored = await svc.undo('t1,t2');
      expect(restored, 's1');
      expect(backend.commits[0].map((o) => o.path), ['sessions/s1', 'trash/t1']);
      expect(backend.commits[1].map((o) => o.path), ['matches/m1', 'trash/t2']);
    });

    test('a failure half way puts back what was already moved', () async {
      seed(games: 1);
      reads.docs.remove('sessions/s1'); // the session cannot be read: stops after the games went to the trash
      reads.trash.clear();
      var thrown = false;
      try {
        await svc.deleteSessionCascade(session(), uid: 'u');
      } on BillError {
        thrown = true;
      }
      expect(thrown, isTrue);
      // the games entry was written, then restore was tried (entry unknown to the fake: no second write)
      expect(backend.commits.length, 1);
    });
  });
}

class _SwapPort implements TournamentPort {
  @override
  bool isRunning(Map<String, dynamic> session) => true;
  @override
  List<String> currentIds(Map<String, dynamic> session) => ['a', 'b', 'c', 'd'];
  @override
  Map<String, dynamic>? swap(Map<String, dynamic> session, String from, String to) => {'swapped': to};
}
