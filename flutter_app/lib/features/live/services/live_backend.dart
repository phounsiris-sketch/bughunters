import '../../../core/core.dart';
import 'live_write_gate.dart';

/// What the engine needs from the database. The real one is [RepoLiveBackend]; tests use a fake.
abstract class LiveBackend {
  Future<Map<String, dynamic>?> getBoard(String id);
  Stream<Map<String, dynamic>?> watchBoard(String id);

  /// Whole-document write of a board
  Future<void> setBoard(String id, Map<String, dynamic> data);

  /// Partial write (the heartbeat)
  Future<void> patchBoard(String id, Map<String, dynamic> fields);
  Future<void> deleteBoard(String id);

  /// Create the match only if its id is free. true = written, false = it was already saved.
  Future<bool> saveMatch(String id, Map<String, dynamic> data);
}

/// Board and match access through the core repositories (GuardedWriter) behind the one live write gate.
class RepoLiveBackend implements LiveBackend {
  RepoLiveBackend(this._repos, {this.writesEnabled});
  final GsRepos _repos;

  /// null = the build constant (GS_ENV=test); tests set it
  final bool? writesEnabled;

  @override
  Future<Map<String, dynamic>?> getBoard(String id) async => (await _repos.liveGames.getDoc(id))?.toMap();

  @override
  Stream<Map<String, dynamic>?> watchBoard(String id) => _repos.liveGames.watchDoc(id).map((d) => d?.toMap());

  @override
  Future<void> setBoard(String id, Map<String, dynamic> data) =>
      liveWrite('set liveGames/$id', () => _repos.liveGames.putMap(id, data), enabled: writesEnabled);

  @override
  Future<void> patchBoard(String id, Map<String, dynamic> fields) =>
      liveWrite('update liveGames/$id', () => _repos.liveGames.patch(id, fields), enabled: writesEnabled);

  @override
  Future<void> deleteBoard(String id) => liveWrite('delete liveGames/$id', () => _repos.liveGames.remove(id), enabled: writesEnabled);

  @override
  Future<bool> saveMatch(String id, Map<String, dynamic> data) => liveWrite('create matches/$id', () async {
        try {
          return await _repos.matches.createIfFree(id, data);
        } catch (e) {
          // offline: the transaction cannot run. Queue a plain write like the web does (the id is fixed, so a second
          // write of the same game is the same document).
          final s = e.toString();
          if (e is LiveWriteBlocked || e is RuleKeyError || !(s.contains('unavailable') || s.contains('offline'))) rethrow;
          await _repos.matches.putMap(id, data);
          return true;
        }
      }, enabled: writesEnabled);
}
