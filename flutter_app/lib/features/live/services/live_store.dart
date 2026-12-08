import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../logic/live_game.dart';

/// What stays on the phone (web localStorage): the running game, this device id, the Swap-sides choice, the
/// viewer's mirror flip and the ids of the games this phone saved.
class LiveStore {
  LiveStore(this._p);
  final SharedPreferences _p;

  static const gameKey = 'godsmash_live_v1';
  static const devKey = 'godsmash_dev';
  static const swapKey = 'godsmash_ls_swap';
  static const mirrorKey = 'godsmash_ls_mirror';
  static const savedKey = 'godsmash_ls_saved';
  static const remoteKey = 'godsmash_ls_remote';

  /// The game being counted, or null (a copy without a session id is ignored, bo is capped at 3)
  LiveGame? loadGame() {
    try {
      final s = _p.getString(gameKey);
      if (s == null) return null;
      final j = jsonDecode(s);
      if (j is! Map<String, dynamic>) return null;
      final g = LiveGame.fromJson(j);
      return g.sid.isEmpty ? null : g;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveGame(LiveGame? g) async {
    if (g == null) {
      await _p.remove(gameKey);
    } else {
      await _p.setString(gameKey, jsonEncode(g.toJson()));
    }
  }

  /// A random id kept on this device (web _lsDev): the scorer of a board is a DEVICE, not only a person
  String get deviceId {
    var d = _p.getString(devKey);
    if (d == null || d.isEmpty) {
      final r = Random();
      d = List.generate(8, (_) => r.nextInt(36).toRadixString(36)).join();
      _p.setString(devKey, d);
    }
    return d;
  }

  /// Swap sides is kept for the whole SESSION (v277): another session starts normal
  bool swapOn(String sid) {
    try {
      final j = jsonDecode(_p.getString('${swapKey}_s') ?? 'null');
      return j is Map && j['k'] == sid && j['v'] == 1;
    } catch (_) {
      return false;
    }
  }

  Future<void> setSwap(String sid, bool on) => _p.setString('${swapKey}_s', jsonEncode({'k': sid, 'v': on ? 1 : 0}));

  /// The viewer's own "mirror this screen" flip (kept per device)
  bool get mirror => _p.getString(mirrorKey) == '1';
  Future<void> setMirror(bool v) => _p.setString(mirrorKey, v ? '1' : '0');

  List<String> get savedIds {
    try {
      final l = jsonDecode(_p.getString(savedKey) ?? '[]');
      return l is List ? l.whereType<String>().toList() : <String>[];
    } catch (_) {
      return <String>[];
    }
  }

  bool hasSaved(String mid) => savedIds.contains(mid);

  /// Last 30 saved game ids: a client guard on top of the one-id rule
  Future<void> addSaved(String mid) {
    final l = savedIds.where((x) => x != mid).toList()..add(mid);
    return _p.setString(savedKey, jsonEncode(l.length > 30 ? l.sublist(l.length - 30) : l));
  }
}
