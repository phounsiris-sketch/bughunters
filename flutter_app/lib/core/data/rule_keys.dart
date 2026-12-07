import '../models/account_models.dart';
import '../models/field_utils.dart';

/// Thrown when a write would put a key into a map that firestore.rules limit with `hasOnly`.
class RuleKeyError implements Exception {
  const RuleKeyError(this.path, this.detail);
  final String path;
  final String detail;

  @override
  String toString() => 'RuleKeyError: $path: $detail (firestore.rules allow only a fixed key list here)';
}

/// Checks the strict `hasOnly` key lists of firestore.rules before a write, so a typo fails in the app with a
/// clear message instead of as "permission-denied" from the server. Only the maps the rules limit are checked:
///  - groups/{gid}/hallOfFame/{sid}: top level keys and champion/runnerUp/third keys
///  - userPrivate/{uid}: `health`, `mine`, `mine.about`
///  - liveGames/s_{sid}: `scorer`
class RuleKeys {
  RuleKeys._();

  /// Throws [RuleKeyError] when [data] (a full or merge write to [path]) breaks a key list.
  static void check(String path, Map<String, dynamic> data) {
    final parts = path.split('/');
    if (parts.length == 4 && parts[0] == 'groups' && parts[2] == 'hallOfFame') {
      _only(path, 'hallOfFame doc', data, PrivateKeys.hof);
      for (final t in ['champion', 'runnerUp', 'third']) {
        final v = data[t];
        if (v is Map) _only(path, t, v, PrivateKeys.hofTeam);
      }
    } else if (parts.length == 2 && parts[0] == 'userPrivate') {
      final h = data['health'];
      if (h is Map) _only(path, 'health', h, PrivateKeys.health);
      final m = data['mine'];
      if (m is Map) {
        _only(path, 'mine', m, PrivateKeys.mine);
        final a = m['about'];
        if (a is Map) _only(path, 'mine.about', a, PrivateKeys.mineAbout);
      }
    } else if (parts.length == 2 && parts[0] == 'liveGames' && parts[1].startsWith('s_')) {
      final s = data['scorer'];
      if (s is Map) _only(path, 'scorer', s, PrivateKeys.scorer);
    }
  }

  static void _only(String path, String what, Map<dynamic, dynamic> map, List<String> allowed) {
    final extra = [for (final k in map.keys) if (!allowed.contains(k.toString())) k.toString()];
    if (extra.isNotEmpty) throw RuleKeyError(path, '$what has keys not in ${allowed.join(', ')}: ${extra.join(', ')}');
  }

  /// Same check for an update() map: dotted keys of the limited maps are checked too
  /// ("health.weightKg", "mine.phone").
  static void checkUpdate(String path, Map<String, dynamic> fields) {
    final parts = path.split('/');
    if (parts.length == 2 && parts[0] == 'userPrivate') {
      for (final k in fields.keys) {
        if (k.startsWith('health.')) _only(path, 'health', {k.substring(7).split('.').first: 1}, PrivateKeys.health);
        if (k.startsWith('mine.')) _only(path, 'mine', {k.substring(5).split('.').first: 1}, PrivateKeys.mine);
      }
    }
    final plain = <String, dynamic>{for (final e in fields.entries) if (!e.key.contains('.')) e.key: e.value};
    check(path, deepCopy(plain) as Map<String, dynamic>);
  }
}
