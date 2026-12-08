// UI parity goldens of the account package (compare with the web screenshots). Update:
//   flutter test --update-goldens test/features/account/ui_goldens_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/account/screens/auth_screens.dart';
import 'package:godsmash/features/account/screens/groups_screens.dart';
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
  
    for (final e in {
      'groups': (const GroupsScreen(), false),
      'group_create': (const GroupCreateScreen(), true),
      'group_settings': (const GroupSettingsScreen(), true),
      'group_members': (const GroupMembersScreen(), true),
    }.entries) {
      testWidgets('${e.key} ${dark ? 'dark' : 'light'}', (tester) async {
        await goldenShot(tester, e.key, e.value.$1, dark: dark, shell: true, back: e.value.$2, overrides: demoOverrides());
      });
    }
  }
}
