// UI parity goldens of the account package (compare with the web screenshots). Update:
//   flutter test --update-goldens test/features/account/ui_goldens_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/account/screens/auth_screens.dart';
import 'package:godsmash/features/account/screens/settings_screen.dart';

import 'golden_harness.dart';

void main() {
  setUpAll(loadGoldenFonts);

  for (final dark in [true, false]) {
    testWidgets('login ${dark ? 'dark' : 'light'}', (tester) async {
      await goldenShot(tester, 'login', const AuthScreen(), dark: dark);
    });

    testWidgets('settings ${dark ? 'dark' : 'light'}', (tester) async {
      await goldenShot(tester, 'settings', const SettingsScreen(), dark: dark, shell: true, overrides: demoOverrides());
    });
  }
}
