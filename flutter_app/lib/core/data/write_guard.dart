import '../env/app_env.dart';
import '../i18n/i18n.dart';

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

const String _gsEnv = String.fromEnvironment('GS_ENV', defaultValue: 'test');
const bool _allowLiveWrites = bool.fromEnvironment('GS_ALLOW_LIVE_WRITES', defaultValue: false);

/// The build's write rule as the env name the package guards compare with: 'test' when this build may write
/// (GS_ENV=test, or a live build made with GS_ALLOW_LIVE_WRITES=true), 'live' when it is read only. The package guards
/// (bill, account, tournament, live score) use this, so one switch decides for all of them.
const String buildWriteEnv = (_gsEnv == 'test' || _allowLiveWrites) ? 'test' : 'live';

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

/// Names of the "this build may not write" exceptions of the packages (core guard, live score gate, account, bill).
/// Matched by type name so core does not import the packages.
bool isWriteRefused(Object e) {
  if (e is LiveWriteBlocked) return true;
  final n = e.runtimeType.toString();
  return n == 'LiveWriteRefused' || n == 'TournamentWriteRefused' || n == 'AccountWriteRefused' || n == 'BillWriteRefused';
}

/// The one toast text of a refused write: "Read-only test build"
String writeRefusedText() => t('fl_readOnlyBuild');
