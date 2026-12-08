/// THE one function every live score write goes through (board writes, heartbeat, takeover, delete, match save).
/// It refuses unless this build is GS_ENV=test (the default) or was made with GS_ALLOW_LIVE_WRITES=true: the same rule as
/// the core guard (`WriteGuard`), checked first so a refused board or match write fails before it reaches Firestore.
library;

import '../../../core/data/write_guard.dart' show buildWriteEnv;

/// true for a test build, or a live build made with GS_ALLOW_LIVE_WRITES=true
bool get liveWritesEnabled => buildWriteEnv == 'test';

class LiveWriteRefused implements Exception {
  const LiveWriteRefused(this.what);
  final String what;
  @override
  String toString() => 'LiveWriteRefused: $what (live score writes only run with GS_ENV=test or GS_ALLOW_LIVE_WRITES=true)';
}

/// Runs [op] only when writes are enabled; otherwise a failed Future (never a sync throw).
/// [enabled] is for tests: it replaces the build-time constant.
Future<T> liveWrite<T>(String what, Future<T> Function() op, {bool? enabled}) async {
  if (!(enabled ?? liveWritesEnabled)) throw LiveWriteRefused(what);
  return op();
}
