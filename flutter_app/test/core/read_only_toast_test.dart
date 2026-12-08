import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';

/// The live read-only APK: a write that nobody caught must show "Read-only test build" and never crash.
void main() {
  late ErrorCallback? saved;
  setUp(() => saved = PlatformDispatcher.instance.onError);
  tearDown(() => PlatformDispatcher.instance.onError = saved);

  Future<void> pumpApp(WidgetTester tester) async {
    I18n(en: const {'fl_readOnlyBuild': 'Read-only test build'}, la: const {}).install();
    await tester.pumpWidget(MaterialApp(
      scaffoldMessengerKey: gsMessengerKey,
      home: const Scaffold(body: Text('home')),
    ));
    installWriteRefusedNet();
  }

  testWidgets('a refused write shows the read-only toast and is handled (no crash)', (tester) async {
    await pumpApp(tester);
    final handled = PlatformDispatcher.instance.onError!(const LiveWriteBlocked('set', 'sessions/s1'), StackTrace.empty);
    await tester.pump();
    expect(handled, isTrue);
    expect(find.text('Read-only test build'), findsOneWidget);
  });

  testWidgets('a real GuardedWriter refusal on a live read-only env reaches the same toast', (tester) async {
    await pumpApp(tester);
    final guard = WriteGuard(AppEnv.parse(envName: 'live'));
    Object? caught;
    try {
      guard.check('set', 'sessions/s1');
    } catch (e) {
      caught = e;
    }
    expect(caught, isNotNull);
    expect(isWriteRefused(caught!), isTrue);
    PlatformDispatcher.instance.onError!(caught, StackTrace.empty);
    await tester.pump();
    expect(find.text('Read-only test build'), findsOneWidget);
  });

  testWidgets('other errors are not swallowed by the net', (tester) async {
    await pumpApp(tester);
    final handled = PlatformDispatcher.instance.onError?.call(StateError('boom'), StackTrace.empty) ?? false;
    expect(handled, isFalse);
    expect(find.text('Read-only test build'), findsNothing);
  });
}
