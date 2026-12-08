/// Every tournament write goes through [TournamentStore]. The Firestore implementation calls [tournamentWriteGuard]
/// first, which refuses unless this build is a test build (`GS_ENV` = test, the default). On top of that the writes go
/// through core's GuardedWriter (env + hasOnly key lists), so a live build is read only twice over.
///
/// Fields written (exactly what the web writes):
///  - sessions/{sid}: `tourney` only (set, or deleted with FieldOp.delete)
///  - groups/{gid}/hallOfFame/{sid}: the record of hofRecord (rules hofOk, strict hasOnly)
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';

import 'engine.dart';

const String _gsEnv = buildWriteEnv; // 'test' = this build may write (core/data/write_guard.dart)

/// Pure rule: tournament writes are allowed only when the env is `test`.
bool tournamentWritesAllowedFor(String env) => env.trim().toLowerCase() == 'test';

class TournamentWriteRefused implements Exception {
  const TournamentWriteRefused(this.operation);
  final String operation;
  @override
  String toString() => 'TournamentWriteRefused: $operation (GS_ENV is not test)';
}

/// THE guard of this package. [env] is only for tests; the app uses the build's GS_ENV.
void tournamentWriteGuard(String operation, {String env = _gsEnv}) {
  if (!tournamentWritesAllowedFor(env)) throw TournamentWriteRefused(operation);
}

abstract class TournamentStore {
  Future<void> saveTourney(String sid, J tourney);
  Future<void> clearTourney(String sid);
  Future<void> saveHof(String gid, J record);
  Future<J?> getHof(String gid, String sid);
  Future<void> deleteHof(String gid, String sid);
}

class FirestoreTournamentStore implements TournamentStore {
  FirestoreTournamentStore(this.repos, {this.env = _gsEnv});
  final GsRepos repos;
  final String env;

  @override
  Future<void> saveTourney(String sid, J tourney) async {
    tournamentWriteGuard('save tourney $sid', env: env);
    await repos.sessions.patch(sid, {'tourney': tourClone(tourney)});
  }

  @override
  Future<void> clearTourney(String sid) async {
    tournamentWriteGuard('clear tourney $sid', env: env);
    await repos.sessions.patch(sid, {'tourney': FieldOp.delete});
  }

  @override
  Future<void> saveHof(String gid, J record) async {
    tournamentWriteGuard('save hallOfFame $gid/${record['sid']}', env: env);
    await repos.hallOfFame(gid).putMap(record['sid'] as String, record);
  }

  @override
  Future<J?> getHof(String gid, String sid) async {
    final d = await repos.hallOfFame(gid).getDoc(sid);
    return d == null ? null : <String, dynamic>{...d.toMap(), 'sid': sid};
  }

  @override
  Future<void> deleteHof(String gid, String sid) async {
    tournamentWriteGuard('delete hallOfFame $gid/$sid', env: env);
    await repos.hallOfFame(gid).remove(sid);
  }
}

/// The store the screens use. Tests override it with a fake.
final tournamentStoreProvider = Provider<TournamentStore>((ref) => FirestoreTournamentStore(ref.read(reposProvider)));
