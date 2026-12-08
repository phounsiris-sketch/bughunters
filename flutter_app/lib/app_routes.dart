import 'core/core.dart';
import 'features/account/routes.dart' as account;
import 'features/bill/routes.dart' as bill;
import 'features/live/routes.dart' as live;
import 'features/places_social/routes.dart' as places;
import 'features/rank_home/routes.dart' as rank_home;
import 'features/tournament/routes.dart' as tournament;

// Integration seam: the ONLY place the feature packages plug their screens into the router.
// A route with no entry shows a placeholder with its name and "coming in Pn" (see test/integration/wiring_test.dart).

/// The routes of all feature packages. Later entries win, and the packages do not share a route name
/// (checked by test/integration/wiring_test.dart).
RouteTable featureRoutes() => <String, GsRouteBuilder>{
      ...account.routes(),
      ...bill.routes(),
      ...live.routes(),
      ...tournament.routes(),
      ...rank_home.routes(),
      ...places.routes(),
    };
