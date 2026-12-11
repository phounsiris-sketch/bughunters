import '../../core/core.dart';
import 'ui/live_screen.dart';

/// The live score route (full screen, outside the shell). `lib/app_routes.dart` spreads this into the route table:
///   import 'features/live/routes.dart' as live;   ...live.routes(),
///
/// A caller that needs the result of a game (the tournament) pushes [LiveScreen] itself with `onFinish` / `preset`
/// instead of going to the route (see README.md).
RouteTable routes() => <String, GsRouteBuilder>{
      // /live/_ = no session yet: the screen starts on the "which session" list (web showLiveScore() without an id)
      Routes.live: (context, state) {
        final sid = state.pathParameters['sid'];
        final x = state.extra;
        return LiveScreen(sid: sid == null || sid == '_' ? null : sid, watchBoard: x is Map<String, dynamic> ? x : null);
      },
    };
