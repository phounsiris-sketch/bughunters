import 'dart:convert';
import 'dart:io';

import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/tournament/_contracts.dart';
import 'package:godsmash/features/tournament/controller.dart';
import 'package:godsmash/features/tournament/engine.dart';
import 'package:godsmash/features/tournament/hof_service.dart';
import 'package:godsmash/features/tournament/store.dart';

/// The real English strings of the web (assets/i18n), so tests read what the user reads
I18n loadEn() {
  Map<String, String> read(String n) => (jsonDecode(File('assets/i18n/$n.json').readAsStringSync()) as Map<String, dynamic>).map((k, v) => MapEntry(k, '$v'));
  final i = I18n(en: {...read('en'), ...read('fl_en')}, la: {...read('la'), ...read('fl_la')}, lang: 'en');
  i.install();
  return i;
}

List<String> uids(int n) => [for (var i = 0; i < n; i++) 'u$i'];

class FakeStore implements TournamentStore {
  final List<J> tourneys = [];
  final List<String> cleared = [];
  final Map<String, J> hof = {};
  final List<String> log = [];
  Object? failWith;
  void Function(J? tourney)? onChange;

  @override
  Future<void> saveTourney(String sid, J tourney) async {
    log.add('save');
    if (failWith != null) throw failWith!;
    tourneys.add(tourClone(tourney));
    onChange?.call(tourClone(tourney));
  }

  @override
  Future<void> clearTourney(String sid) async {
    log.add('clear');
    if (failWith != null) throw failWith!;
    cleared.add(sid);
    onChange?.call(null);
  }

  @override
  Future<void> saveHof(String gid, J record) async {
    log.add('hofSave');
    if (failWith != null) throw failWith!;
    hof[record['sid'] as String] = {...record};
  }

  @override
  Future<J?> getHof(String gid, String sid) async => hof[sid];

  @override
  Future<void> deleteHof(String gid, String sid) async {
    log.add('hofDelete');
    hof.remove(sid);
  }
}

Map<String, UserDoc> usersOf(int n) => {for (var i = 0; i < n; i++) 'u$i': UserDoc('u$i', {'displayName': 'Player $i'})};

/// A session map as the controller gets it from the provider
Map<String, dynamic> sessionMap({int players = 8, J? tourney, String createdBy = 'u0'}) => {
      'id': 'S1', 'groupId': 'g1', 'date': '2026-10-24', 'courtName': 'AP', 'createdBy': createdBy, 'duration': 4, 'createdAt': 1000,
      'players': uids(players), 'tourney': ?tourney,
    };

TnController makeController(FakeStore store, {int players = 8, J? tourney, bool canRun = true, LiveBridge live = const NoLiveBridge(), bool autoYes = true, List<TnAsk>? asked}) {
  final c = TnController(sid: 'S1', store: store, hof: HofService(store: store, gid: 'g1', me: 'u0'), live: live);
  c.reducedMotion = true;
  c.users = usersOf(players + 2);
  c.groupName = 'Club';
  c.ask = (a) async {
    asked?.add(a);
    return autoYes;
  };
  c.onSession(sessionMap(players: players, tourney: tourney), canRun: canRun);
  return c;
}

/// What the stream would deliver after a write: feed the saved tournament back
void feedBack(TnController c, FakeStore s) {
  final last = s.tourneys.isEmpty ? null : s.tourneys.last;
  c.onSession(sessionMap(players: (c.session['players'] as List).length, tourney: last), canRun: c.canRun);
}

/// Records what reaches the "database" (a copy of core's test double, so this package does not depend on core's tests)
class FakeBackend implements WriteBackend {
  final List<List<WriteOp>> commits = [];
  final List<String> created = [];
  int _n = 0;
  int get opCount => commits.fold(0, (a, c) => a + c.length) + created.length;
  @override
  String newId(String collectionPath) => 'id${++_n}';
  @override
  Future<void> commit(List<WriteOp> ops) async => commits.add(List.of(ops));
  @override
  Future<bool> createIfAbsent(String path, Map<String, dynamic> data) async {
    created.add(path);
    return true;
  }
}

GsRepos reposFor(AppEnv env, FakeBackend backend) => GsRepos(env: env, db: () => throw StateError('no database in unit tests'), backend: backend);

final testEnv = AppEnv.parse(envName: 'test', testApiKey: 'k', testAppId: 'a', testSenderId: 's');
final liveRead = AppEnv.parse(envName: 'live');
final liveWrite = AppEnv.parse(envName: 'live', allowLiveWrites: true);
