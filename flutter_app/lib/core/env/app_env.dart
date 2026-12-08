import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Which Firebase project the app talks to.
///
/// Build switch (dart-define):
///   --dart-define=GS_ENV=test|live          default **test** (godsmash-test)
///   --dart-define=GS_ALLOW_LIVE_WRITES=true only with GS_ENV=live; default false = live is read only
///   --dart-define=GS_TEST_API_KEY=...       web config of the godsmash-test project (required when GS_ENV=test)
///   --dart-define=GS_TEST_APP_ID=...
///   --dart-define=GS_TEST_SENDER_ID=...
enum GsEnv { test, live }

/// Thrown at start-up when the build configuration is wrong. The message says exactly what to fix.
class EnvConfigError implements Exception {
  const EnvConfigError(this.message);
  final String message;

  @override
  String toString() => 'EnvConfigError: $message';
}

/// The resolved environment of this build. Create it once with [AppEnv.fromDefines] and hand it to the
/// app through `appEnvProvider`. Tests build their own with the constructor.
@immutable
class AppEnv {
  const AppEnv({
    required this.env,
    this.allowLiveWrites = false,
    this.testApiKey = '',
    this.testAppId = '',
    this.testSenderId = '',
    this.liveAndroidAppId = '',
    this.liveIosAppId = '',
  });

  // String.fromEnvironment must be const, so the defines are read here.
  static const String _gsEnv = String.fromEnvironment('GS_ENV', defaultValue: 'test');
  static const bool _allowLive = bool.fromEnvironment('GS_ALLOW_LIVE_WRITES', defaultValue: false);
  static const String _testKey = String.fromEnvironment('GS_TEST_API_KEY');
  static const String _testApp = String.fromEnvironment('GS_TEST_APP_ID');
  static const String _testSender = String.fromEnvironment('GS_TEST_SENDER_ID');
  static const String _liveAndroid = String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
  static const String _liveIos = String.fromEnvironment('FIREBASE_IOS_APP_ID');

  /// The build's own environment, from the dart-defines. Throws [EnvConfigError] for an unknown GS_ENV.
  factory AppEnv.fromDefines() => AppEnv.parse(
        envName: _gsEnv,
        allowLiveWrites: _allowLive,
        testApiKey: _testKey,
        testAppId: _testApp,
        testSenderId: _testSender,
        liveAndroidAppId: _liveAndroid,
        liveIosAppId: _liveIos,
      );

  /// Same as [fromDefines] with explicit values (used by tests). Unknown name -> [EnvConfigError].
  factory AppEnv.parse({
    String envName = 'test',
    bool allowLiveWrites = false,
    String testApiKey = '',
    String testAppId = '',
    String testSenderId = '',
    String liveAndroidAppId = '',
    String liveIosAppId = '',
  }) {
    final GsEnv env;
    switch (envName.trim().toLowerCase()) {
      case 'test':
        env = GsEnv.test;
      case 'live':
        env = GsEnv.live;
      default:
        throw EnvConfigError("GS_ENV must be 'test' or 'live', got '$envName'.");
    }
    return AppEnv(
      env: env,
      allowLiveWrites: allowLiveWrites,
      testApiKey: testApiKey,
      testAppId: testAppId,
      testSenderId: testSenderId,
      liveAndroidAppId: liveAndroidAppId,
      liveIosAppId: liveIosAppId,
    );
  }

  final GsEnv env;

  /// GS_ALLOW_LIVE_WRITES. Has no effect when env is test.
  final bool allowLiveWrites;
  final String testApiKey;
  final String testAppId;
  final String testSenderId;
  final String liveAndroidAppId;
  final String liveIosAppId;

  bool get isTest => env == GsEnv.test;
  bool get isLive => env == GsEnv.live;

  /// The ONE rule for writes: allowed when env=test, or when live writes were switched on at build time.
  /// `WriteGuard` is the only place that reads it.
  bool get writesAllowed => isTest || allowLiveWrites;

  String get projectId => isTest ? testProjectId : liveProjectId;

  static const String testProjectId = 'godsmash-test';
  static const String liveProjectId = 'godsmash-badminton';

  /// Words shown on screen
  String get label => isTest
      ? 'TEST DATA'
      : (allowLiveWrites ? 'LIVE - writes ON' : 'LIVE - read only');

  /// Defines that are missing for this build, empty when the config is complete.
  List<String> get missingDefines => isTest
      ? [
          if (testApiKey.isEmpty) 'GS_TEST_API_KEY',
          if (testAppId.isEmpty) 'GS_TEST_APP_ID',
          if (testSenderId.isEmpty) 'GS_TEST_SENDER_ID',
        ]
      : const <String>[];

  /// Throws [EnvConfigError] with a clear message when the build cannot start (env=test without its web config).
  void validate() {
    final missing = missingDefines;
    if (missing.isNotEmpty) {
      throw EnvConfigError(
        'This is a TEST build (GS_ENV=test, project $testProjectId) but ${missing.join(', ')} '
        '${missing.length == 1 ? 'is' : 'are'} not set. Register a Web app in the $testProjectId Firebase '
        'project (Project settings > Your apps) and pass its config: '
        '--dart-define=GS_TEST_API_KEY=... --dart-define=GS_TEST_APP_ID=... --dart-define=GS_TEST_SENDER_ID=...',
      );
    }
  }

  /// Firebase options for this environment. Test comes from the GS_TEST_* defines (fails clearly when missing);
  /// live is the public web config of the web app (js/firebase-config.js, public by design: no secret here).
  FirebaseOptions firebaseOptions([TargetPlatform? platform]) {
    validate();
    if (isTest) {
      return FirebaseOptions(
        apiKey: testApiKey,
        appId: testAppId,
        messagingSenderId: testSenderId,
        projectId: testProjectId,
        authDomain: '$testProjectId.firebaseapp.com',
        storageBucket: '$testProjectId.firebasestorage.app',
      );
    }
    final ios = (platform ?? defaultTargetPlatform) == TargetPlatform.iOS;
    const webAppId = '1:433540643983:web:7447507a2075f7838204fa';
    // The Android app of the live project (public id, not a secret): needed so FCM tokens work on a phone.
    const androidAppId = '1:433540643983:android:4f4c01f6cfc8a1a58204fa';
    final isAndroid = (platform ?? defaultTargetPlatform) == TargetPlatform.android;
    final appId = ios
        ? (liveIosAppId.isNotEmpty ? liveIosAppId : webAppId)
        : (liveAndroidAppId.isNotEmpty ? liveAndroidAppId : (isAndroid ? androidAppId : webAppId));
    return FirebaseOptions(
      apiKey: 'AIzaSyC09Xv4oCPmQ4YLOFx7GW_FUDYJ7Qis5nI',
      appId: appId,
      messagingSenderId: '433540643983',
      projectId: liveProjectId,
      authDomain: '$liveProjectId.firebaseapp.com',
      storageBucket: '$liveProjectId.firebasestorage.app',
      iosBundleId: ios ? 'app.godsmash.badminton' : null,
    );
  }
}
