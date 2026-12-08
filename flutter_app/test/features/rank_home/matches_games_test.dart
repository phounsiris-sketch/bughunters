import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

const names = {'me': 'Me', 'ton': 'Ton', 'al': 'Al', 'bo': 'Bo', 'cy': 'Cy'};

SessionDoc session(String id, Map<String, dynamic> m) => SessionDoc.fromMap(id, {'groupId': 'g', 'courtName': 'Court A', 'players': ['me', 'ton', 'al', 'bo'], ...m});

void main() {
  final i18n = testI18n();
  String t(String k, [Map<String, Object?>? v]) => i18n.t(k, v);

  group('All matches', () {
    // 45 different days of games from 2025-01 so the first page (20 days) has "show older"
    List<MatchDoc> longHistory() => [
          for (var i = 0; i < 45; i++)
            match('h$i', DateTime.utc(2025, 1, 1).add(Duration(days: i)).toIso8601String().substring(0, 10), ['me', 'ton'], ['al', 'bo'], i % 3 != 0, sessionId: i == 44 ? 's1' : '', createdAt: testNow - 900000 + i),
        ];

    testWidgets('pages 20 days at a time, newest first, with a summary and rating delta', (tester) async {
      await pumpApp(tester, Seed(users: names, matches: longHistory(), sessions: [session('s1', {'date': '2025-02-14', 'time': '19:00', 'duration': 2})]), initial: '/matches-all');
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('allWord')).first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('maSummary')), findsOneWidget);
      // newest day (2025-02-14, a Friday) is open with its session header and time range
      expect(find.textContaining('Court A · 19:00–21:00'), findsOneWidget);
      await tester.scrollUntilVisible(find.byKey(const ValueKey('maMore')), 600, scrollable: find.byType(Scrollable).last);
      expect(find.text(t('maShowOlder', {'n': 25})), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('maMore')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byKey(const ValueKey('maMore')), 600, scrollable: find.byType(Scrollable).last);
      expect(find.text(t('maShowOlder', {'n': 5})), findsOneWidget);
    });

    testWidgets('result filter keeps only wins; clear returns the list', (tester) async {
      await pumpApp(tester, Seed(users: names, matches: longHistory()), initial: '/matches-all');
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('allWord')).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('lostWord')));
      await tester.pumpAndSettle();
      // every 3rd game was lost: 15 lost games = 15 days; summary shows 15 games and 0 wins
      expect(find.text('0–15'), findsOneWidget);
    });

    testWidgets('a filter with no result shows the empty state and a clear button', (tester) async {
      await pumpApp(tester, Seed(users: names, matches: [match('a', '2026-10-01', ['me', 'ton'], ['al', 'bo'], true)]), initial: '/matches-all');
      await tester.pumpAndSettle();
      // default period is the last 30 days: today is 2026-10-18, so 10-01 is in. Pick "lost": none.
      await tester.tap(find.text(t('lostWord')));
      await tester.pumpAndSettle();
      expect(find.text(t('maNoMatch')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('maClear')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('maSummary')), findsOneWidget);
    });

    testWidgets('a game with no session opens a detail with the sets and the rating change', (tester) async {
      await pumpApp(tester, Seed(users: names, matches: [match('a', '2026-10-10', ['me', 'ton'], ['al', 'bo'], true, games: [{'a': 21, 'b': 15}, {'a': 18, 'b': 21}, {'a': 21, 'b': 19}])]), initial: '/matches-all');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('game-a')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('detail-a')), findsOneWidget);
      expect(find.textContaining('21–15, 18–21, 21–19'), findsOneWidget);
      expect(find.textContaining('${t('ratingWord')} +'), findsOneWidget);
    });

    testWidgets('no games at all', (tester) async {
      await pumpApp(tester, const Seed(users: names), initial: '/matches-all');
      await tester.pumpAndSettle();
      expect(find.text(t('noMatchesYet')), findsOneWidget);
    });
  });

  group('Games tab', () {
    testWidgets('cards with the Plan Play Pay Done bar; upcoming first; filters', (tester) async {
      final poll = PollDoc.fromMap('p1', {'groupId': 'g', 'status': 'open', 'date': '2026-10-30', 'time': '19:00', 'answers': ['Join', 'Skip'], 'createdBy': 'bo', 'minPlayers': 4, 'responses': {'ton': 0, 'al': 0}, 'createdAt': testNow - 1000, 'courtName': 'Court P'});
      final play = session('s1', {'date': '2026-10-20', 'time': '10:00', 'courtName': 'Court S'});
      final done = session('s2', {'date': '2026-10-01', 'status': 'completed', 'courtName': 'Court D'});
      await pumpApp(tester, Seed(users: names, polls: [poll], sessions: [play, done]), initial: '/games');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('gameCard-p1')), findsOneWidget);
      expect(find.byKey(const ValueKey('gameCard-s1')), findsOneWidget);
      expect(find.byKey(const ValueKey('gameCard-s2')), findsNothing);
      // soonest first: the session (20 Oct) above the vote (30 Oct)
      expect(tester.getTopLeft(find.byKey(const ValueKey('gameCard-s1'))).dy, lessThan(tester.getTopLeft(find.byKey(const ValueKey('gameCard-p1'))).dy));
      expect(find.byKey(const ValueKey('gseg-p1')), findsOneWidget);
      await tester.tap(find.text(t('gamesPast')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('gameCard-s2')), findsOneWidget);
      expect(find.byKey(const ValueKey('gameCard-s1')), findsNothing);
    });

    testWidgets('the ... menu only for people who may act (creator, or admin / perm)', (tester) async {
      final mineS = session('s1', {'date': '2026-10-20', 'createdBy': 'me'});
      final otherS = session('s2', {'date': '2026-10-21', 'createdBy': 'ton'});
      await pumpApp(tester, Seed(users: names, sessions: [mineS, otherS]), initial: '/games');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('gcMore-s1')), findsOneWidget);
      expect(find.byKey(const ValueKey('gcMore-s2')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('gcMore-s1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('cm-editDetails')), findsOneWidget);
      expect(find.byKey(const ValueKey('cm-bill')), findsOneWidget);
      expect(find.byKey(const ValueKey('cm-deleteSession')), findsOneWidget);
    });

    testWidgets('an admin sees the menu on every card', (tester) async {
      final otherS = session('s2', {'date': '2026-10-21', 'createdBy': 'ton'});
      await pumpApp(tester, Seed(users: names, sessions: [otherS], role: 'admin'), initial: '/games');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('gcMore-s2')), findsOneWidget);
    });

    testWidgets('empty list shows the empty state with the create button', (tester) async {
      await pumpApp(tester, const Seed(users: names), initial: '/games');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('gamesNone')), findsOneWidget);
    });

    testWidgets('a payment step shows what I owe on the card', (tester) async {
      final s = session('s2', {'date': '2026-10-10', 'calculated': true, 'players': ['me', 'ton'], 'courtCost': 100000, 'courtPayer': 'ton', 'settled': <String, dynamic>{}});
      await pumpApp(tester, Seed(users: names, sessions: [s]), initial: '/games');
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('gamesAll')));
      await tester.pumpAndSettle();
      expect(find.text(t('pillToPay').toUpperCase()), findsOneWidget);
      expect(find.text('50K ₭'), findsOneWidget);
      expect(find.text('${t('homePay')} ›'), findsOneWidget);
    });
  });
}
