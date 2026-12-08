// UI parity goldens of the account package (compare with the web screenshots). Update:
//   flutter test --update-goldens test/features/account/ui_goldens_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Widget;
import 'package:godsmash/features/account/screens/auth_screens.dart';
import 'package:godsmash/features/account/screens/config_screens.dart';
import 'package:godsmash/features/account/screens/groups_screens.dart';
import 'package:godsmash/features/account/screens/lock_screen.dart';
import 'package:godsmash/features/account/screens/profile_screens.dart';
import 'package:godsmash/features/account/screens/settings_screen.dart';
import 'package:godsmash/features/account/screens/trash_screen.dart';
import 'package:godsmash/features/account/screens/user_screen.dart';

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
  
    testWidgets('profile ${dark ? 'dark' : 'light'}', (tester) async {
      await goldenShot(tester, 'profile', const ProfileScreen(), dark: dark, shell: true, overrides: demoOverrides());
    });

    testWidgets('profile personal ${dark ? 'dark' : 'light'}', (tester) async {
      await goldenShot(tester, 'profile_personal', const ProfileSubScreen(sub: 'about'), dark: dark, shell: true, back: true, overrides: demoOverrides());
    });
  
    testWidgets('user ${dark ? 'dark' : 'light'}', (tester) async {
      await goldenShot(tester, 'user', const UserScreen(uid: 'u2'), dark: dark, shell: true, back: true, overrides: demoOverrides());
    });

    testWidgets('trash ${dark ? 'dark' : 'light'}', (tester) async {
      await goldenShot(tester, 'trash', const TrashScreen(), dark: dark, shell: true, back: true, overrides: demoOverrides());
    });
  
    for (final e in <String, (Widget, bool?)>{
      'groups': (const GroupsScreen(), false),
      'group_create': (const GroupCreateScreen(), true),
      'group_settings': (const GroupSettingsScreen(), true),
      'group_members': (const GroupMembersScreen(), true),
      'config_players': (const ConfigScreen(tab: 'players'), true),
      'config_general': (const ConfigScreen(tab: 'general'), true),
      'verify': (const VerifyScreen(email: 'me@example.com'), null),
      'profile_setup': (const ProfileSetupScreen(uid: 'u1', email: 'me@example.com'), null),
      'lock': (const LockScreen(auto: false), null),
    }.entries) {
      testWidgets('${e.key} ${dark ? 'dark' : 'light'}', (tester) async {
        await goldenShot(tester, e.key, e.value.$1, dark: dark, shell: e.value.$2 != null, back: e.value.$2 ?? false, overrides: demoOverrides());
      });
    }
  
    testWidgets('settings lao ${dark ? 'dark' : 'light'}', (tester) async {
      await goldenShot(tester, 'settings_lao', const SettingsScreen(), dark: dark, shell: true, lang: 'la', overrides: demoOverrides());
    });
  }
}
