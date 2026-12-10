import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/rank_home/logic/stat_match.dart';
import 'package:godsmash/features/rank_home/logic/stats_core.dart';
import 'package:godsmash/features/rank_home/widgets/profile_stats.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

Future<void> pumpStats(WidgetTester tester, String uid, List<MatchDoc> ms) async {
  final overrides = await seedOverrides(Seed(users: const {'me': 'Me', 'ton': 'Ton'}, matches: ms));
  await tester.pumpWidget(ProviderScope(
    overrides: overrides.cast(),
    child: I18nScope(i18n: testI18n(), child: MaterialApp(home: Scaffold(body: SingleChildScrollView(child: ProfileStats(uid: uid))))),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

String txt(WidgetTester tester, String key) {
  final w = tester.widget(find.byKey(ValueKey(key)));
  if (w is Text) return w.data!;
  return (tester.widget(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(Text)).first) as Text).data!;
}

void main() {
  final ms = [
    for (var i = 0; i < 12; i++) match('d$i', '2026-10-${(i + 1).toString().padLeft(2, '0')}', ['me', 'ton'], ['al', 'bo'], i < 9, createdAt: testNow - 100000 + i),
  ];
  final e = StatsEngine([for (final m in ms) StatMatch.fromDoc(m)], today: '2026-10-18');

  testWidgets('my profile: rating / games / win rate tiles equal the engine, all badges shown', (tester) async {
    await pumpStats(tester, 'me', ms);
    final sf = e.statsFor('me', 'all');
    expect(txt(tester, 'pfTileRating'), e.elo.ratingText('me'));
    expect(txt(tester, 'pfTileGames'), '${sf.played}');
    expect(txt(tester, 'pfTileWinRate'), pct(sf.wins, sf.decided));
    expect(txt(tester, 'pfTileWinRate'), '75%');
    expect(find.byKey(const ValueKey('profileBadges')), findsOneWidget);
    expect(find.byKey(const ValueKey('pfbadge-first')), findsOneWidget);
    expect(find.byKey(const ValueKey('pfbadge-m100')), findsOneWidget); // locked badges too
    expect(txt(tester, 'profileBadgeCount'), '2/8');
  });

  testWidgets("another player's page: no tiles, only earned badges", (tester) async {
    await pumpStats(tester, 'ton', ms);
    expect(find.byKey(const ValueKey('pfTileRating')), findsNothing);
    expect(find.byKey(const ValueKey('pfbadge-first')), findsOneWidget);
    expect(find.byKey(const ValueKey('pfbadge-m100')), findsNothing);
  });

  testWidgets('a player with no games and no badges shows dashes and no card on their page', (tester) async {
    await pumpStats(tester, 'me', const []);
    expect(txt(tester, 'pfTileWinRate'), '–');
    await pumpStats(tester, 'zed', const []);
    expect(find.byKey(const ValueKey('profileBadges')), findsNothing);
  });
}
