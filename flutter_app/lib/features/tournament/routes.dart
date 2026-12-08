/// Route table of the tournament package: plug into lib/app_routes.dart with `...tournament.routes()`.
library;

import 'package:godsmash/core/core.dart';

import 'tournament_screen.dart';

Map<String, GsRouteBuilder> routes() => <String, GsRouteBuilder>{
      Routes.tournament: (context, state) => TournamentScreen(
            sessionId: state.pathParameters['sid'] ?? '',
            act: state.uri.queryParameters['act'],
          ),
    };
