import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/env/app_env.dart';
import 'package:godsmash/core/env/env_banner.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('the default build (no dart-define) is TEST, read from the real defines', () {
    // `flutter test` runs without --dart-define=GS_ENV, so this is the default of the build switch.
    final env = AppEnv.fromDefines();
    expect(env.env, GsEnv.test);
    expect(env.isTest, isTrue);
    expect(env.allowLiveWrites, isFalse);
    expect(env.projectId, 'godsmash-test');
  });

  test('parse: test, live, case and spaces; unknown name fails clearly', () {
    expect(AppEnv.parse().env, GsEnv.test);
    expect(AppEnv.parse(envName: ' LIVE ').env, GsEnv.live);
    expect(AppEnv.parse(envName: 'test').env, GsEnv.test);
    expect(
      () => AppEnv.parse(envName: 'prod'),
      throwsA(isA<EnvConfigError>().having((e) => e.message, 'message', contains("GS_ENV must be 'test' or 'live'"))),
    );
  });

  test('writesAllowed: test always; live only with GS_ALLOW_LIVE_WRITES', () {
    expect(AppEnv.parse(envName: 'test').writesAllowed, isTrue);
    expect(AppEnv.parse(envName: 'test', allowLiveWrites: true).writesAllowed, isTrue);
    expect(AppEnv.parse(envName: 'live').writesAllowed, isFalse);
    expect(AppEnv.parse(envName: 'live', allowLiveWrites: false).writesAllowed, isFalse);
    expect(AppEnv.parse(envName: 'live', allowLiveWrites: true).writesAllowed, isTrue);
  });

  test('test env reads its web config from GS_TEST_* and fails clearly when they are missing', () {
    final bare = AppEnv.parse(envName: 'test');
    expect(bare.missingDefines, ['GS_TEST_API_KEY', 'GS_TEST_APP_ID', 'GS_TEST_SENDER_ID']);
    expect(
      bare.validate,
      throwsA(isA<EnvConfigError>().having((e) => e.message, 'message', allOf(contains('GS_TEST_API_KEY'), contains('GS_TEST_APP_ID'), contains('GS_TEST_SENDER_ID'), contains('godsmash-test')))),
    );
    expect(bare.firebaseOptions, throwsA(isA<EnvConfigError>()));

    final partial = AppEnv.parse(envName: 'test', testApiKey: 'k');
    expect(partial.missingDefines, ['GS_TEST_APP_ID', 'GS_TEST_SENDER_ID']);

    final ok = AppEnv.parse(envName: 'test', testApiKey: 'AIzaTEST', testAppId: '1:111:web:abc', testSenderId: '111');
    expect(ok.missingDefines, isEmpty);
    final o = ok.firebaseOptions();
    expect(o.projectId, 'godsmash-test');
    expect(o.apiKey, 'AIzaTEST');
    expect(o.appId, '1:111:web:abc');
    expect(o.messagingSenderId, '111');
  });

  test('live env is the public web config of godsmash-badminton and needs no extra define', () {
    final live = AppEnv.parse(envName: 'live');
    expect(live.missingDefines, isEmpty);
    live.validate();
    final o = live.firebaseOptions(TargetPlatform.android);
    expect(o.projectId, 'godsmash-badminton');
    expect(o.messagingSenderId, '433540643983');
    expect(o.appId, '1:433540643983:android:4f4c01f6cfc8a1a58204fa'); // the live Android app
    expect(live.firebaseOptions(TargetPlatform.macOS).appId, '1:433540643983:web:7447507a2075f7838204fa');
    expect(o.iosBundleId, isNull);
    final ios = live.firebaseOptions(TargetPlatform.iOS);
    expect(ios.iosBundleId, 'app.godsmash.badminton');
    // a native app id can replace the web one at build time
    final native = AppEnv.parse(envName: 'live', liveAndroidAppId: '1:433540643983:android:xyz').firebaseOptions(TargetPlatform.android);
    expect(native.appId, '1:433540643983:android:xyz');
  });

  test('labels say which environment', () {
    expect(AppEnv.parse().label, 'TEST DATA');
    expect(AppEnv.parse(envName: 'live').label, 'LIVE - read only');
    expect(AppEnv.parse(envName: 'live', allowLiveWrites: true).label, 'LIVE - writes ON');
  });

  testWidgets('the banner shows TEST DATA on a test build and LIVE read only on a live build', (tester) async {
    Future<void> pump(AppEnv env) => tester.pumpWidget(
          MaterialApp(builder: envBannerBuilder(env), home: const Scaffold(body: Text('screen'))),
        );

    await pump(AppEnv.parse(envName: 'test', testApiKey: 'k', testAppId: 'a', testSenderId: 's'));
    expect(find.textContaining('TEST DATA'), findsOneWidget);
    expect(find.textContaining('godsmash-test'), findsOneWidget);
    expect(find.text('screen'), findsOneWidget);

    await pump(AppEnv.parse(envName: 'live'));
    expect(find.textContaining('TEST DATA'), findsNothing);
    expect(find.text('LIVE - read only'), findsOneWidget);

    await pump(AppEnv.parse(envName: 'live', allowLiveWrites: true));
    expect(find.text('LIVE - writes ON'), findsOneWidget);
  });

  testWidgets('the config error screen names the missing defines', (tester) async {
    await tester.pumpWidget(const ConfigErrorApp(message: 'GS_TEST_API_KEY is not set'));
    expect(find.text('Build configuration missing'), findsOneWidget);
    expect(find.textContaining('GS_TEST_API_KEY'), findsOneWidget);
  });
}
