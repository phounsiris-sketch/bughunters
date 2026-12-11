import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/tournament/my_card_health.dart';
import 'package:godsmash/features/tournament/my_card_player.dart';
import 'package:godsmash/features/tournament/my_cards_base.dart';
import 'package:godsmash/features/tournament/share_card.dart' show shareThemeIds;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('player card renders PNG in story and square', () async {
    const card = PlayerCard(
      name: 'Bob', level: 'Int', rank: 2, rating: '1520', winRate: 61, played: 40, streak: 3,
      partner: PlayerCardPartner(name: 'Ann', n: 12, ratePct: 75),
      trend: [1500, 1510, 1490, 1520], form: [true, false, true, true, false], period: 'All time', group: 'Fri crew',
    );
    for (final sq in [false, true]) {
      final b = await renderMyCard(card, 'default', sq);
      expect(b.sublist(1, 4), [0x50, 0x4E, 0x47]);
    }
  });

  test('workout card renders with and without health details', () async {
    const full = WorkoutCard(date: 'Mon 2 Nov', time: '19:00', totalMin: 115, onCourt: 80, games: 4, wins: 3, kcal: 640, avg: 130, peak: 171, zoneMin: [5, 30, 40, 30, 10], segs: [(true, false), (false, true), (true, false), (true, false)]);
    const bare = WorkoutCard(date: 'Mon 2 Nov', time: '', totalMin: 60, onCourt: 40, games: 2, wins: 1);
    for (final c in [full, bare]) {
      expect((await renderMyCard(c, 'cny', false)).length, greaterThan(1000));
      expect((await renderMyCard(c, 'default', true)).length, greaterThan(1000));
    }
  });

  test('overview card renders week and empty buckets', () async {
    const week = OverviewCard(title: '2 Nov – 8 Nov', kind: 'week', totalMin: 240, sessions: 3, games: 9, kcal: 1500, avg: 125, zoneMin: [1, 2, 3, 4, 5], active: 3, avgBucket: 34,
        buckets: [('Mon', 90), ('Tue', 0), ('Wed', 60), ('Thu', 0), ('Fri', 90), ('Sat', 0), ('Sun', 0)]);
    const none = OverviewCard(title: '2026', kind: 'year', totalMin: 0, sessions: 0, games: 0, avgBucket: 0, buckets: []);
    for (final c in [week, none]) {
      expect((await renderMyCard(c, 'pirate', false)).length, greaterThan(1000));
    }
  });

  test('every theme scene renders on the my-card frame', () async {
    const card = OverviewCard(title: 'x', kind: 'year', totalMin: 0, sessions: 0, games: 0, avgBucket: 0, buckets: []);
    for (final id in shareThemeIds.where((e) => e != 'auto')) {
      expect((await renderMyCard(card, id, true)).length, greaterThan(1000), reason: id);
    }
  });
}
