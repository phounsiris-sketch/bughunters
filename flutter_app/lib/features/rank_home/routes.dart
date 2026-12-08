import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import 'screens/games_screen.dart';
import 'screens/home_screen.dart';
import 'screens/matches_all_screen.dart';
import 'screens/stats_screen.dart';
import 'state/providers.dart';

export 'shell/app_shell.dart' show AppShell;

/// P5 rank_home screens. Integration: `...rank_home.routes()` in lib/app_routes.dart, and use this package's
/// `AppShell` in the router's ShellRoute (it accepts the same `location` argument as the core shell).
RouteTable routes() => <String, GsRouteBuilder>{
      Routes.home: (context, state) => const HomeScreen(),
      Routes.games: (context, state) => const GamesScreen(),
      Routes.stats: (context, state) => _Stats(tab: state.uri.queryParameters['tab']),
      Routes.matchesAll: (context, state) => const MatchesAllScreen(),
      // matches / match-record only redirect to the session Games tab on the web (js loadMatchesPage): P2 owns that page
    };

/// /stats?tab=ranking|h2h|hof sets the tab once when the route opens
class _Stats extends ConsumerStatefulWidget {
  const _Stats({required this.tab});
  final String? tab;
  @override
  ConsumerState<_Stats> createState() => _StatsState();
}

class _StatsState extends ConsumerState<_Stats> {
  @override
  void initState() {
    super.initState();
    final t = widget.tab;
    if (t == 'ranking' || t == 'h2h' || t == 'hof') {
      Future.microtask(() => ref.read(statsTabProvider.notifier).set(t!));
    }
  }

  @override
  Widget build(BuildContext context) => const StatsScreen();
}
