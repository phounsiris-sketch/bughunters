import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/app_routes.dart';
import 'package:godsmash/app_wiring.dart';
import 'package:godsmash/features/account/routes.dart' as account;
import 'package:godsmash/features/bill/routes.dart' as bill;
import 'package:godsmash/features/live/routes.dart' as live;
import 'package:godsmash/features/places_social/routes.dart' as places;
import 'package:godsmash/features/rank_home/routes.dart' as rank_home;
import 'package:godsmash/features/tournament/routes.dart' as tournament;

void main() {
  test('the six packages do not share a route name, and featureRoutes holds all of them', () {
    final tables = [account.routes(), bill.routes(), live.routes(), tournament.routes(), rank_home.routes(), places.routes()];
    final seen = <String>{};
    for (final t in tables) {
      for (final k in t.keys) {
        expect(seen.add(k), isTrue, reason: 'route $k is defined by two packages');
      }
    }
    expect(featureRoutes().keys.toSet(), seen);
  });

  test('integrationOverrides builds without throwing', () {
    expect(integrationOverrides(), isNotEmpty);
  });
}
