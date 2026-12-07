import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/core.dart' show CoreSplashScreen, GsRouteBuilder, RouteTable, Routes;
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/session_detail_screen.dart';
import 'state/providers.dart' as legacy;

/// The F0 prototype screens (login, home, session detail) behind the new router, until P1 / P2 / P5 replace them.
RouteTable legacyRoutes() => <String, GsRouteBuilder>{
      Routes.splash: (context, state) => const CoreSplashScreen(),
      Routes.auth: (context, state) => const LoginScreen(),
      Routes.home: (context, state) => const HomeScreen(),
      Routes.sessionDetail: (context, state) => _LegacySession(id: state.pathParameters['id'] ?? ''),
    };

/// Finds the session by id in the current group and shows the F0 detail screen.
class _LegacySession extends ConsumerWidget {
  const _LegacySession({required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final group = ref.watch(legacy.currentGroupProvider);
    if (group == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final sessions = ref.watch(legacy.sessionsProvider(group.id));
    return sessions.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(appBar: AppBar(), body: Center(child: Text('$e'))),
      data: (list) {
        for (final s in list) {
          if (s.id == id) return SessionDetailScreen(session: s);
        }
        return Scaffold(appBar: AppBar(), body: const Center(child: Text('Session not found')));
      },
    );
  }
}
