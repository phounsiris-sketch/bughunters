import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:godsmash/core/i18n/i18n.dart';
import 'package:godsmash/core/live/live_result.dart';
import 'package:godsmash/core/models/play_models.dart';
import 'package:godsmash/features/live/tour_port.dart';
import 'package:godsmash/features/live/engine/live_engine.dart';
import 'package:godsmash/features/live/logic/live_rules.dart';
import 'package:godsmash/features/live/services/live_backend.dart';
import 'package:godsmash/features/live/services/live_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

const names = {'a': 'Ann', 'b': 'Bob', 'c': 'Cat', 'd': 'Dan', 'e': 'Eve', 'f': 'Fay', 'me': 'Me'};

/// In-memory boards and matches. Records every write so tests can check the exact fields.
class FakeBackend implements LiveBackend {
  final boards = <String, Map<String, dynamic>>{};
  final matches = <String, Map<String, dynamic>>{};
  final writes = <String>[];
  final _ctl = <String, StreamController<Map<String, dynamic>?>>{};
  bool failBoardWrites = false;
  bool offlineTx = false;

  StreamController<Map<String, dynamic>?> _c(String id) => _ctl.putIfAbsent(id, () => StreamController<Map<String, dynamic>?>.broadcast());

  /// Another phone writes the board
  void remote(String id, Map<String, dynamic>? data) {
    if (data == null) {
      boards.remove(id);
    } else {
      boards[id] = data;
    }
    _c(id).add(data);
  }

  @override
  Future<Map<String, dynamic>?> getBoard(String id) async => boards[id] == null ? null : {...boards[id]!};

  @override
  Stream<Map<String, dynamic>?> watchBoard(String id) => _c(id).stream;

  @override
  Future<void> setBoard(String id, Map<String, dynamic> data) async {
    writes.add('set $id');
    if (failBoardWrites) throw Exception('permission-denied');
    boards[id] = {...data};
  }

  @override
  Future<void> patchBoard(String id, Map<String, dynamic> fields) async {
    writes.add('patch $id');
    boards[id] = {...?boards[id], ...fields};
  }

  @override
  Future<void> deleteBoard(String id) async {
    writes.add('delete $id');
    boards.remove(id);
  }

  @override
  Future<bool> saveMatch(String id, Map<String, dynamic> data) async {
    writes.add('match $id');
    if (matches.containsKey(id)) return false;
    matches[id] = data;
    return true;
  }
}

class Rig {
  Rig._(this.engine, this.backend, this.store, this.results);
  final LiveEngine engine;
  final FakeBackend backend;
  final LiveStore store;
  final List<LiveResult> results;
}

Future<(LiveEngine, FakeBackend, LiveStore, List<dynamic>)> makeEngine({
  Map<String, LiveSession>? sessions,
  List<MatchDoc> Function(String)? matches,
  int now = 1700000000000,
  bool canTake = true,
  Map<String, Object> prefs = const {},
  Map<String, String>? nameMap,
  LiveTourPort? tourPort,
  bool Function(String sid)? tourRunning,
  bool Function()? canAddGuest,
  Future<({AddGuestResult result, String? uid})> Function(String name)? addGuest,
  Future<bool> Function(String sid, String uid)? joinSession,
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  final store = LiveStore(p);
  final backend = FakeBackend();
  final results = <dynamic>[];
  final ses = sessions ??
      {
        's1': const LiveSession(id: 's1', date: '2026-12-07', mode: 'competition', players: ['a', 'b', 'c', 'd', 'e', 'f'], createdBy: 'me', courtName: 'Court 1'),
      };
  var clock = now;
  final engine = LiveEngine(
    inputs: LiveInputs(
      uid: 'me',
      groupId: 'g1',
      meName: () => 'Me',
      cap: () => 31,
      session: (sid) => ses[sid],
      nameOf: (u) => (nameMap ?? names)[u] ?? u,
      sessionMatches: matches ?? (_) => const [],
      canAddPlayers: (_) => true,
      canTake: (_) => canTake,
      teamColors: () => const ['#0d9488', '#2dd4bf', '#ea580c', '#fb923c'],
      tourRunning: tourRunning,
      canAddGuest: canAddGuest,
      addGuest: addGuest,
      joinSession: joinSession,
    ),
    backend: backend,
    store: store,
    onFinish: results.add,
    tourPort: tourPort,
    clock: () => DateTime.fromMillisecondsSinceEpoch(clock += 1000),
    shareDelay: Duration.zero,
    heartbeat: const Duration(hours: 1),
  );
  return (engine, backend, store, results);
}

/// Play one game to 21-x for [side]
void playGame(LiveEngine e, String side, {int other = 10}) {
  final o = side == 'A' ? 'B' : 'A';
  for (var i = 0; i < other; i++) {
    e.tap(o, 1);
  }
  for (var i = 0; i < 21; i++) {
    e.tap(side, 1);
  }
}

int capOf() => capFromGroup(31);

/// The real English strings (assets/i18n), so widget tests read real texts like "GAME POINT"
void installEnglish() {
  Map<String, String> read(String n) => (jsonDecode(File('assets/i18n/$n.json').readAsStringSync()) as Map<String, dynamic>).map((k, v) => MapEntry(k, '$v'));
  I18n(en: {...read('en'), ...read('fl_en')}, la: const {}, lang: 'en').install();
}
