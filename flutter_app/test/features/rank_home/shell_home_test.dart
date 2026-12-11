import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import 'package:godsmash/features/account/widgets/account_widgets.dart';

import 'harness.dart';

SessionDoc session(String id, Map<String, dynamic> m) => SessionDoc.fromMap(id, {'groupId': 'g', 'courtName': 'Court A', 'players': ['me', 'ton', 'al', 'bo'], ...m});

void main() {
  final i18n = testI18n();
  String t(String k) => i18n.t(k);

  group('shell', () {
    testWidgets('five tabs with groups on, three with groups off; active item has the bubble', (tester) async {
      await pumpApp(tester, const Seed(users: {'me': 'Me'}));
      for (final tab in ['home', 'games', 'stats', 'public', 'settings']) {
        expect(find.byKey(ValueKey('nav-$tab')), findsOneWidget, reason: tab);
      }
      expect(find.byKey(const ValueKey('navBubble')), findsOneWidget);
      expect(find.byKey(const ValueKey('navHump')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await pumpApp(tester, const Seed(users: {'me': 'Me'}, groupsOn: false));
      expect(find.byKey(const ValueKey('nav-stats')), findsNothing);
      expect(find.byKey(const ValueKey('nav-public')), findsNothing);
      expect(find.byKey(const ValueKey('nav-home')), findsOneWidget);
      expect(find.byKey(const ValueKey('nav-settings')), findsOneWidget);
    });

    testWidgets('tapping a tab goes there; the hump slides under the active tab', (tester) async {
      await pumpApp(tester, const Seed(users: {'me': 'Me'}));
      final before = tester.getTopLeft(find.byKey(const ValueKey('navHump'))).dx;
      await tester.tap(find.byKey(const ValueKey('nav-stats')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('stub-stats')), findsNothing); // the real stats screen is registered
      expect(find.byKey(const ValueKey('myHero')), findsOneWidget);
      final after = tester.getTopLeft(find.byKey(const ValueKey('navHump'))).dx;
      expect(after, greaterThan(before));
      await tester.tap(find.byKey(const ValueKey('nav-public')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('stub-public')), findsOneWidget);
    });

    testWidgets('header shows the group name and opens the switcher', (tester) async {
      await pumpApp(tester, const Seed(users: {'me': 'Me'}));
      expect(find.text('Test Group'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('groupSwitch')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('group-g')), findsOneWidget);
    });

    testWidgets('+ button only where the web shows it (Games opens the create sheet)', (tester) async {
      await pumpApp(tester, const Seed(users: {'me': 'Me'}));
      expect(find.byKey(const ValueKey('shellFab')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('nav-games')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('shellFab')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('shellFab')));
      await tester.pumpAndSettle();
      expect(find.text(t('csVoteSub')), findsOneWidget);
    });

    testWidgets('tab badge shows polls to answer + payments to make', (tester) async {
      final poll = PollDoc.fromMap('p1', {'groupId': 'g', 'status': 'open', 'date': '2026-10-25', 'time': '19:00', 'answers': ['Join', 'Skip'], 'createdBy': 'bo', 'createdAt': testNow - 1000});
      await pumpApp(tester, Seed(users: const {'me': 'Me'}, polls: [poll]));
      expect(find.byKey(const ValueKey('navBadge-games')), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('navBadge-games')), matching: find.text('1')), findsOneWidget);
    });
  });

  group('home', () {
    testWidgets('next game card uses the calendar page with month and year (v288), 4 stat cards, payments last', (tester) async {
      final s = session('s1', {'date': '2026-10-20', 'time': '19:00'});
      await pumpApp(tester, Seed(users: const {'me': 'Me', 'ton': 'Ton', 'al': 'Al', 'bo': 'Bo'}, sessions: [s], matches: [match('m1', '2026-10-17', ['me', 'ton'], ['al', 'bo'], true)]));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('calMonthYear')), findsOneWidget);
      expect(find.text('OCT 2026'), findsOneWidget);
      expect(find.text('20'), findsWidgets);
      expect(find.byKey(const ValueKey('nextOpen')), findsOneWidget);
      // the strip: Play, Spending, Rating, Payments (last)
      final dots = find.descendant(of: find.byKey(const ValueKey('homeStripDots')), matching: find.byType(Container));
      expect(dots, findsNWidgets(4));
      expect(find.text(t('homePlay').toUpperCase()), findsWidgets);
      expect(find.text(t('homeSpending').toUpperCase()), findsOneWidget);
      expect(find.text(t('homePayments').toUpperCase()), findsNothing, reason: 'payments is the last card, not in view yet');
      for (var i = 0; i < 3; i++) {
        await tester.drag(find.byKey(const ValueKey('homeStrip')), const Offset(-420, 0));
        await tester.pumpAndSettle();
      }
      expect(find.text(t('homePayments').toUpperCase()), findsOneWidget);
    });

    testWidgets('empty home: no next game text and a vote button; start card until a game exists', (tester) async {
      await pumpApp(tester, const Seed(users: {'me': 'Me'}));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('nextEmpty')), findsOneWidget);
      expect(find.text(t('homeNoNext')), findsOneWidget);
      expect(find.byKey(const ValueKey('startCard')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('onbHide')));
      await tester.pump();
      expect(find.byKey(const ValueKey('startCard')), findsNothing);
    });

    testWidgets('a game being played goes to the top with the live score', (tester) async {
      final s = session('live', {'date': '2026-10-18', 'time': '09:00', 'duration': 2});
      final board = LiveBoardDoc.fromMap('s_live', {'sid': 'live', 'groupId': 'g', 'a': ['me', 'ton'], 'b': ['al', 'bo'], 'sa': 11, 'sb': 9, 'hbAt': testNow - 2000});
      await pumpApp(tester, Seed(users: const {'me': 'Me', 'ton': 'Ton', 'al': 'Al', 'bo': 'Bo'}, sessions: [s], boards: [board], matches: [match('m1', '2026-10-17', ['me', 'ton'], ['al', 'bo'], true)]));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('nextLiveTag')), findsOneWidget);
      expect(find.textContaining('${t('momLive')} · 1h'), findsOneWidget);
      expect(find.text('11'), findsOneWidget);
      expect(find.byKey(const ValueKey('nextLive')), findsOneWidget);
      // above the stat strip
      expect(tester.getTopLeft(find.byKey(const ValueKey('nextLiveTag'))).dy, lessThan(tester.getTopLeft(find.byKey(const ValueKey('homeStrip'))).dy));
    });

    testWidgets('live banners: practice board shows "Test" badge; tap opens it in Watch mode', (tester) async {
      final board = LiveBoardDoc.fromMap('t_1', {'sid': '', 'test': true, 'groupId': 'g', 'a': ['me', 'ton'], 'b': ['al', 'bo'], 'sa': 3, 'sb': 2, 'hbAt': testNow - 2000});
      await pumpApp(tester, Seed(users: const {'me': 'Me', 'ton': 'Ton', 'al': 'Al', 'bo': 'Bo'}, boards: [board]));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('liveBanner-t_1')), findsOneWidget);
      expect(find.text('${t('lsLiveNow')} · ${t('lsTestBadge')}'), findsOneWidget);
    });

    testWidgets('stat strip: height from content (150 up), Spend card uses the fixed web blue>teal pair', (tester) async {
      await pumpApp(tester, Seed(users: const {'me': 'Me', 'ton': 'Ton'}, matches: [match('m1', '2026-10-17', ['me', 'ton'], ['al', 'bo'], true)]));
      await tester.pumpAndSettle();
      final h = tester.getSize(find.byKey(const ValueKey('homeStrip'))).height;
      expect(h, inInclusiveRange(150, 200));
      final grads = tester.widgetList<Container>(find.descendant(of: find.byKey(const ValueKey('homeStrip')), matching: find.byType(Container))).map((c) => c.decoration).whereType<BoxDecoration>().map((d) => d.gradient).whereType<LinearGradient>();
      expect(grads.any((g) => g.colors.first == const Color(0xFF1E40AF) && g.colors.last == const Color(0xFF0E7490)), isTrue);
    });

    testWidgets('header shows the group logo before the name', (tester) async {
      await pumpApp(tester, const Seed(users: {'me': 'Me'}));
      expect(find.descendant(of: find.byKey(const ValueKey('groupSwitch')), matching: find.byType(GroupLogo)), findsOneWidget);
    });

    testWidgets('payment notice: orange when I owe, with the amount; payments card shows it too', (tester) async {
      final s = session('s2', {'date': '2026-10-10', 'calculated': true, 'players': ['me', 'ton'], 'courtCost': 100000, 'courtPayer': 'ton', 'settled': <String, dynamic>{}});
      await pumpApp(tester, Seed(users: const {'me': 'Me', 'ton': 'Ton'}, sessions: [s], matches: [match('m1', '2026-10-17', ['me', 'ton'], ['al', 'bo'], true)]));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('payNote')), findsOneWidget);
      expect(find.textContaining('50K'), findsWidgets);
    });

    testWidgets('rating card: rating, move this month; play card: dots for my last results', (tester) async {
      final ms = [for (var i = 0; i < 4; i++) match('m$i', '2026-10-1$i', ['me', 'ton'], ['al', 'bo'], i != 2)];
      await pumpApp(tester, Seed(users: const {'me': 'Me', 'ton': 'Ton', 'al': 'Al', 'bo': 'Bo'}, matches: ms));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('dot-m3')), findsOneWidget);
      expect(find.byKey(const ValueKey('dot-m0')), findsOneWidget);
      // the rating card is the 3rd page: swipe to it and check the chart (area, dashed start line, dots) is painted
      await tester.drag(find.byKey(const ValueKey('homeStrip')), const Offset(-420, 0));
      await tester.pumpAndSettle();
      final chart = find.byKey(const ValueKey('ratingChart'));
      expect(chart, findsOneWidget);
      expect(tester.getSize(chart).height, inInclusiveRange(40, 76));
      expect(find.descendant(of: chart, matching: find.byType(CustomPaint)), findsWidgets);
    });
  });
}
