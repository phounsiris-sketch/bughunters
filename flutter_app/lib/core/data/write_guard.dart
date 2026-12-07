import '../env/app_env.dart';

/// Thrown when something tries to write to the live database from a build that may not.
class LiveWriteBlocked implements Exception {
  const LiveWriteBlocked(this.operation, this.path);
  final String operation;
  final String path;

  @override
  String toString() =>
      'LiveWriteBlocked: $operation $path refused. This build is read only on the live project '
      '(GS_ENV=live without GS_ALLOW_LIVE_WRITES=true). Use a GS_ENV=test build to write.';
}

/// THE place that decides if a write may happen. Writes are allowed only when env=test, or when the build
/// was made with `--dart-define=GS_ALLOW_LIVE_WRITES=true` (default false).
///
/// Every write in the app goes through `GuardedWriter`, which calls [check] first. A unit test
/// (test/core/no_raw_writes_test.dart) fails if any Firestore write call exists outside the one file
/// that sits behind the guard.
class WriteGuard {
  const WriteGuard(this.env);
  final AppEnv env;

  bool get allowed => env.writesAllowed;

  /// Throws [LiveWriteBlocked] when writes are not allowed in this build.
  void check(String operation, String path) {
    if (!allowed) throw LiveWriteBlocked(operation, path);
  }
}
