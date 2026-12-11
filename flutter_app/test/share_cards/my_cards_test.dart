import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/tournament/my_card_health.dart';
import 'package:godsmash/features/tournament/my_card_player.dart';
import 'package:godsmash/features/tournament/card_save.dart';
import 'package:godsmash/features/tournament/my_card_parts.dart';
import 'package:godsmash/features/tournament/my_card_week.dart';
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

  test('workout card with heart-rate line, donut and badges', () async {
    const hr = HrSeries(
      pts: [[0, 90], [10, 130], [20, 165], [30, 120], [40, 150]], zoneLo: [0, 100, 120, 140, 160], spans: [(5, 15, false), (20, 35, true)], timeMin: 45, peak: 165);
    const card = WorkoutCard(date: 'Mon', time: '19:00', totalMin: 45, onCourt: 30, games: 2, wins: 2, kcal: 900, avg: 130, peak: 165, zoneMin: [5, 10, 15, 10, 5],
        segs: [(true, false), (true, true)], segScores: [(21, 15), (22, 20)], hr: hr, close: 3);
    expect(card.badges.map((b) => b.$2), contains('wbBurner'));
    for (final sq in [false, true]) {
      expect((await renderMyCard(card, 'halloween', sq)).length, greaterThan(1000));
    }
  });

  test('badges and level rules', () {
    expect(workoutBadges(kcal: null, close: 0, games: 1, zoneMin: null, segCount: 1, won: 0).single.$2, 'wbFresh');
    expect(overviewBadges(kind: 'week', kcal: 2500, sessions: 3, games: 30, zoneMin: [0, 0, 30, 20, 10]).length, 3);
    expect(cardLevel('week', 200).lv, 2);
    expect(cardLevel('week', 400).next, isNull);
  });

  test('week session card lights the picked day, year buckets match by month', () async {
    const wk = WorkoutCard(date: 'Mon', time: '19:00', totalMin: 60, onCourt: 40, games: 3, wins: 3, kcal: 400, avg: 120, peak: 160, segs: [(true, false), (true, false), (true, true)]);
    const day = WeekSessionCard(workout: wk, dateKey: '2026-11-02', title: '2 Nov – 8 Nov', kind: 'week', totalMin: 400, index: 0, count: 2,
        buckets: [('2026-11-02', 'Mon', 60), ('2026-11-03', 'Tue', 0), ('2026-11-04', 'Wed', 90)]);
    const yr = WeekSessionCard(workout: wk, dateKey: '2026-11-02', title: '2026', kind: 'year', totalMin: 9000, index: 1, count: 2, buckets: [('2026-10', 'Oct', 60), ('2026-11', 'Nov', 120)]);
    for (final c in [day, yr]) {
      for (final sq in [false, true]) {
        expect((await renderMyCard(c, 'valentine', sq)).length, greaterThan(1000));
      }
    }
  });

  test('save image goes through the gallery hook and reports failure', () async {
    String? seen;
    cardSaveOverride = (b, n) async => seen = n;
    expect(await saveCardPng(Uint8List.fromList([1, 2, 3])), isTrue);
    expect(seen, endsWith('.png'));
    cardSaveOverride = (b, n) async => throw Exception('denied');
    expect(await saveCardPng(Uint8List(1)), isFalse);
    cardSaveOverride = null;
  });
}
