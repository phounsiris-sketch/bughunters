/// Screens of the bill package, keyed by the route names of core `Routes` (the seam of lib/app_routes.dart):
///   ...bill.routes()
/// P2 owns: sessions, session-create, session-detail, polls, poll-create, payments, dashboard.
library;

import 'package:godsmash/core/core.dart';

import 'screens/dashboard_screen.dart';
import 'screens/payments_screen.dart';
import 'screens/poll_create_screen.dart';
import 'screens/polls_screen.dart';
import 'screens/session_create_screen.dart';
import 'screens/session_detail_screen.dart';
import 'screens/sessions_screen.dart';

RouteTable routes() => <String, GsRouteBuilder>{
      Routes.sessions: (context, state) => const SessionsScreen(),
      Routes.sessionCreate: (context, state) => const SessionCreateScreen(),
      Routes.sessionDetail: (context, state) => SessionDetailScreen(
            id: state.pathParameters['id'] ?? '',
            tab: state.uri.queryParameters['tab'],
            startEditing: state.uri.queryParameters['edit'] == '1',
          ),
      Routes.polls: (context, state) => const PollsScreen(),
      Routes.pollCreate: (context, state) => const PollCreateScreen(),
      Routes.payments: (context, state) => const PaymentsScreen(),
      Routes.dashboard: (context, state) => DashboardScreen(initialTab: state.uri.queryParameters['tab']),
    };
