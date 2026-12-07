import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';
import 'routes.dart';

/// The default shell: the page plus the 5-tab bottom navigation (web nav-dashboard, games, stats, public, settings).
/// P5 replaces the look (hump indicator, FAB, header) in its own package; the active-tab rule (js navOf) is
/// [activeTabOf], use it.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  static const _tabs = <(NavTab, String, IconData, String)>[
    (NavTab.home, 'navHome', Icons.home_outlined, '/home'),
    (NavTab.games, 'navGames', Icons.sports_tennis, '/games'),
    (NavTab.stats, 'navStats', Icons.leaderboard_outlined, '/stats'),
    (NavTab.public, 'navPublic', Icons.public, '/public'),
    (NavTab.settings, 'navSettings', Icons.settings_outlined, '/settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final active = activeTabOf(location);
    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: active == null ? 0 : _tabs.indexWhere((t) => t.$1 == active),
        onDestinationSelected: (i) => context.go(_tabs[i].$4),
        destinations: [
          for (final t in _tabs) NavigationDestination(icon: Icon(t.$3), label: context.t(t.$2)),
        ],
      ),
    );
  }
}

/// js router.js navOf: which bottom tab is active on a page (null = none, shown as Home)
NavTab? activeTabOf(String location) => specForLocation(location)?.tab;
