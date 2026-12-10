
import '../../core/core.dart';
import 'screens/game_create_screen.dart';
import 'screens/health_screens.dart';
import 'screens/public_screen.dart';
import 'screens/reports_screen.dart';

/// P6 places_social: the screens this package registers in `lib/app_routes.dart` (`...places.routes()`):
/// public (tabs games, buddies, market, groups, courts, restaurants), game-create, health, workout, reports.
///
/// Widgets for other packages (import 'package:godsmash/features/places_social/places_social.dart'):
///   CourtPicker, RestaurantPicker, RestaurantReviewBox   (P2 session create / edit / bill)
///   CourtsTab, RestaurantsTab, ShuttleTab                (P1 Config tabs)
///   GearCard, StoryCard, showPersonMenu, showReportSheet (P1 profile and user pages)
///   PushSettingsTile, PushService wiring                 (P1 settings, P5 shell)
RouteTable routes() => <String, GsRouteBuilder>{
      Routes.public: (context, state) => PublicScreen(initialTab: state.uri.queryParameters['tab'] ?? 'games'),
      Routes.gameCreate: (context, state) => GameCreateScreen(editing: state.extra is OpenGameDoc ? state.extra! as OpenGameDoc : null),
      Routes.health: (context, state) => HealthScreen(initialKind: state.uri.queryParameters['k']),
      Routes.workout: (context, state) => WorkoutScreen(sid: state.pathParameters['id'] ?? ''),
      Routes.reports: (context, state) => const ReportsScreen(),
    };
