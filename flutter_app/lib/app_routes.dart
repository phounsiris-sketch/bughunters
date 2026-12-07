import 'core/core.dart';

// Integration seam: the ONLY place a feature package plugs its screens into the router.
// Each package adds its own import and its own line (nothing in core changes). A route that has no entry
// shows a placeholder with its name and "coming in Pn".
//
//   P1 account        import 'features/account/routes.dart' as account;        ...account.routes(),
//   P2 bill           import 'features/bill/routes.dart' as bill;              ...bill.routes(),
//   P3 live           import 'features/live/routes.dart' as live;              ...live.routes(),
//   P4 tournament     import 'features/tournament/routes.dart' as tournament;  ...tournament.routes(),
//   P5 rank_home      import 'features/rank_home/routes.dart' as rank_home;    ...rank_home.routes(),
//   P6 places_social  import 'features/places_social/routes.dart' as places;   ...places.routes(),
//
// A feature's `routes()` returns Map<String, GsRouteBuilder> keyed by the names in Routes (core/router/routes.dart).

/// The routes of all feature packages that have landed
RouteTable featureRoutes() => <String, GsRouteBuilder>{
      // ...account.routes(),
      // ...bill.routes(),
      // ...live.routes(),
      // ...tournament.routes(),
      // ...rank_home.routes(),
      // ...places.routes(),
    };
