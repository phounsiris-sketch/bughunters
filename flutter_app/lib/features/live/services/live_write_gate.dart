/// THE one function every live score write goes through (board writes, heartbeat, takeover, delete, match save).
/// It refuses unless this build was made with GS_ENV=test (the default), so testing can never touch live data,
/// on top of the core guard (`GuardedWriter`). To allow live writes from the live score one day, change [liveWritesEnabled].
library;

const String _gsEnv = String.fromEnvironment('GS_ENV', defaultValue: 'test');

/// true only for a test build
bool get liveWritesEnabled => _gsEnv == 'test';

class LiveWriteRefused implements Exception {
  const LiveWriteRefused(this.what);
  final String what;
  @override
  String toString() => 'LiveWriteRefused: $what (live score writes only run with GS_ENV=test)';
}

/// Runs [op] only when writes are enabled; otherwise a failed Future (never a sync throw).
/// [enabled] is for tests: it replaces the build-time constant.
Future<T> liveWrite<T>(String what, Future<T> Function() op, {bool? enabled}) async {
  if (!(enabled ?? liveWritesEnabled)) throw LiveWriteRefused(what);
  return op();
}
