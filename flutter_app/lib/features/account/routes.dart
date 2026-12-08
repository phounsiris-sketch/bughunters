import 'package:go_router/go_router.dart';

import '../../core/core.dart';
import 'screens/auth_screens.dart';
import 'screens/config_screens.dart';
import 'screens/groups_flow.dart';
import 'screens/groups_screens.dart';
import 'screens/lock_screen.dart';
import 'screens/profile_screens.dart';
import 'screens/settings_screen.dart';
import 'screens/trash_screen.dart';
import 'screens/user_screen.dart';

/// P1 account: the screens of this package keyed by the route names of core (`Routes.*`).
/// Plug in with `...account.routes()` in lib/app_routes.dart.
///
/// Also needed at integration (see the report):
///  - `MaterialApp.router(theme: themeFor(choice), builder: (c, child) => AccountAppWrap(child: child))`
///    (theme/account_theme.dart): applies the palette / special theme, draws the special effects, and shows
///    verify e-mail, profile setup, the subscription step and the app lock above the router.
///  - `showGroupSwitcher(context)` (screens/groups_flow.dart) for the header group button.
RouteTable routes() => <String, GsRouteBuilder>{
      Routes.auth: (c, GoRouterState s) => const AuthScreen(),
      Routes.lock: (c, s) => const LockScreen(),
      Routes.settings: (c, s) => const SettingsScreen(),
      Routes.user: (c, s) => UserScreen(uid: s.pathParameters['uid'] ?? ''),
      Routes.profile: (c, s) => const ProfileScreen(),
      Routes.profileSub: (c, s) => ProfileSubScreen(sub: s.pathParameters['sub'] ?? 'about'),
      Routes.config: (c, s) => ConfigScreen(tab: s.pathParameters['tab'] ?? 'players'),
      Routes.trash: (c, s) => const TrashScreen(),
      Routes.groups: (c, s) => const GroupsScreen(),
      Routes.groupCreate: (c, s) => const GroupCreateScreen(),
      Routes.groupSettings: (c, s) => const GroupSettingsScreen(),
      Routes.groupMembers: (c, s) => const GroupMembersScreen(),
      Routes.join: (c, s) => JoinLinkScreen(gidCode: s.pathParameters['gidCode'] ?? ''),
    };
