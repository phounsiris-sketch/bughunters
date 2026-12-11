import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/rank_home/_contracts.dart' show shareMyCardProvider;
import 'package:godsmash/features/rank_home/logic/stat_match.dart';
import 'package:godsmash/features/rank_home/logic/stats_core.dart';
import 'package:material_ui/material_ui.dart';

import 'package:godsmash/features/rank_home/screens/stats_screen.dart';

import 'harness.dart';

const names = {'me': 'Me', 'ton': 'Ton', 'al': 'Al', 'bo': 'Bo', 'cy': 'Cy'};

/// me+ton beat al+bo 9 times and lose 3; 12 games = settled, best partner Ton
List<MatchDoc> doubles() => [
      for (var i = 0; i < 12; i++) match('d$i', '2026-10-${(i + 1).toString().padLeft(2, '0')}', ['me', 'ton'], ['al', 'bo'], i < 9, createdAt: testNow - 100000 + i),
    ];

/// 14 more players for a long list
List<MatchDoc> manyPlayers() {
  final out = <MatchDoc>[];
  for (var p = 0; p < 14; p++) {
    out.add(match('x$p', '2026-09-${(p + 1).toString().padLeft(2, '0')}', ['q$p'], ['r$p'], true, createdAt: testNow - 900000 + p));
  }
  return out;
}

void main() {
  final i18n = testI18n();
  String t(String k, [Map<String, Object?>? v]) => i18n.t(k, v);

  testWidgets('hero: rank, rating, win rate, insight (best partner), form strip, scope chips', (tester) async {
    final ms = doubles();
    await pumpApp(tester, Seed(users: names, matches: ms), initial: '/stats');
    await tester.pumpAndSettle();
    final e = StatsEngine([for (final m in ms) StatMatch.fromDoc(m)], today: '2026-10-18');
    expect(find.byKey(const ValueKey('heroRating')), findsOneWidget);
    expect((tester.widget(find.byKey(const ValueKey('heroRating'))) as Text).data, e.elo.ratingText('me'));
    expect((tester.widget(find.byKey(const ValueKey('heroRank'))) as Text).data, '#${e.rankOf('me', 'all')}');
    expect(find.byKey(const ValueKey('insight-insLineBest')), findsOneWidget);
    expect(find.textContaining('75%'), findsWidgets);
    expect(find.byKey(const ValueKey('formStrip')), findsOneWidget);
    // switching the scope changes the numbers the same way for the whole page
    await tester.tap(find.text(t('thisMonth')).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('myHero')), findsOneWidget);
  });

  testWidgets('provisional rating shows "n/10 games" until 10 counted games', (tester) async {
    await pumpApp(tester, Seed(users: names, matches: [match('a', '2026-10-01', ['me', 'ton'], ['al', 'bo'], true)]), initial: '/stats');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('heroProv')), findsOneWidget);
    expect(find.text(t('provisionalN', {'n': 1, 'min': 10})), findsOneWidget);
  });

  testWidgets('pair rank lists top 3 + last 3 with a gap row and See all expands it', (tester) async {
    // 12 different pairs
    final ms = <MatchDoc>[
      for (var p = 0; p < 12; p++) match('p$p', '2026-10-${(p + 1).toString().padLeft(2, '0')}', ['a$p', 'b$p'], ['c$p', 'd$p'], true, createdAt: testNow - 5000 + p),
      ...doubles(),
    ];
    await pumpApp(tester, Seed(users: names, matches: ms), initial: '/stats');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('seeAll-pairs')), findsOneWidget);
    expect(find.textContaining('· · ·'), findsWidgets);
    final before = find.descendant(of: find.byKey(const ValueKey('pairRank')), matching: find.byType(RankRow)).evaluate().length;
    await tester.ensureVisible(find.byKey(const ValueKey('seeAll-pairs')));
    await tester.tap(find.byKey(const ValueKey('seeAll-pairs')));
    await tester.pumpAndSettle();
    final after = find.descendant(of: find.byKey(const ValueKey('pairRank')), matching: find.byType(RankRow)).evaluate().length;
    expect(after, greaterThan(before));
    expect(find.text(t('seeLess')), findsWidgets);
  });

  testWidgets('player rank: provisional rows are faded and the note is shown; tap opens Progress', (tester) async {
    await pumpApp(tester, Seed(users: names, matches: [...doubles(), match('z', '2026-10-14', ['cy', 'ton'], ['al', 'bo'], true)]), initial: '/stats');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('playerRank')));
    expect(find.text(t('provFadedNote', {'min': 10})), findsWidgets);
    final row = find.descendant(of: find.byKey(const ValueKey('playerRank')), matching: find.text('Ton'));
    await tester.tap(row.first);
    await tester.pumpAndSettle();
    expect(find.text(t('progress')), findsOneWidget);
    expect(find.byKey(const ValueKey('progressRating')), findsOneWidget);
    expect(find.byKey(const ValueKey('pairInsights')), findsOneWidget);
  });

  testWidgets('badges sheet lists all 8 badges with progress', (tester) async {
    await pumpApp(tester, Seed(users: names, matches: doubles()), initial: '/stats');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('badgeBtn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('badgeGrid')), findsOneWidget);
    expect(find.byKey(const ValueKey('badge-first')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('badge-first')), matching: find.text(t('badgeEarned'))), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('badge-m50')), matching: find.text('12/50')), findsOneWidget);
  });

  testWidgets('hero share button calls the share-my-card opener (web openShareCard); hidden when none is wired', (tester) async {
    await pumpApp(tester, Seed(users: names, matches: doubles()), initial: '/stats');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shareBtn')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    var opened = 0;
    await pumpApp(tester, Seed(users: names, matches: doubles()), initial: '/stats', extra: [shareMyCardProvider.overrideWithValue((c, r) async => opened++)]);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shareBtn')));
    await tester.pump();
    expect(opened, 1);
  });

  testWidgets('help sheet explains the rating with the real constants', (tester) async {
    await pumpApp(tester, Seed(users: names, matches: doubles()), initial: '/stats');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('helpBtn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1500'), findsWidgets);
    expect(find.textContaining('{start}'), findsNothing);
  });

  testWidgets('Rivals tab: best partners, toughest, easiest, See all, row opens All matches filtered', (tester) async {
    // me+ton vs al+bo: me wins 9-3 against the pair al+bo -> easiest; me+cy lose to ton+bo 3 times -> toughest
    final ms = [
      ...doubles(),
      for (var i = 0; i < 3; i++) match('c$i', '2026-10-1${i + 3}', ['me', 'cy'], ['ton', 'bo'], false, createdAt: testNow - 3000 + i),
    ];
    await pumpApp(tester, Seed(users: names, matches: ms), initial: '/stats');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('statsTab-h2h')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('allWord')).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('h2hCard-partners')), findsOneWidget);
    expect(find.byKey(const ValueKey('h2hRow-ton')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('h2hRow-ton')), matching: find.text('9–3')), findsOneWidget);
    expect(find.byKey(const ValueKey('h2hRow-al+bo')), findsOneWidget); // easiest pair
    expect(find.byKey(const ValueKey('h2hRow-bo+ton')), findsOneWidget); // toughest pair
    await tester.tap(find.byKey(const ValueKey('h2hRow-ton')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('maFilters')), findsOneWidget);
  });

  testWidgets('Hall of Fame tab shows the slot of P4 (placeholder until it lands)', (tester) async {
    await pumpApp(tester, Seed(users: names, matches: doubles()), initial: '/stats');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('statsTab-hof')));
    await tester.pumpAndSettle();
    expect(find.text(t('hofTab')), findsWidgets);
  });

  testWidgets('a group with no games: no rank yet text, empty hints', (tester) async {
    await pumpApp(tester, const Seed(users: names), initial: '/stats');
    await tester.pumpAndSettle();
    expect(find.text(t('notRankedYet')), findsOneWidget);
    expect(find.byKey(const ValueKey('pairRank')), findsOneWidget);
    expect(find.text(t('noPairsYet', {'n': 5})), findsWidgets);
    expect(find.byKey(const ValueKey('insight-insLineStart')), findsOneWidget);
  });
}
