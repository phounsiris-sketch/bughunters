// UI parity goldens of the bill package at 390 x 844 dpr 2 (light = mint, dark = navy), compared by eye with the web
// reference PNGs. Compared on macOS only (font rasterising differs per OS). Update:
//   flutter test --update-goldens test/features/bill/ui_golden_test.dart
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import 'package:godsmash/features/bill/screens/dashboard_screen.dart';
import 'package:godsmash/features/bill/screens/payments_screen.dart';
import 'package:godsmash/features/bill/screens/poll_create_screen.dart';
import 'package:godsmash/features/bill/screens/polls_screen.dart';

import 'harness.dart';
import 'helpers.dart';

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final l = FontLoader(family);
    for (final f in files) {
      l.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await l.load();
  }

  await load('Montserrat', ['Montserrat-Regular.ttf', 'Montserrat-Medium.ttf', 'Montserrat-SemiBold.ttf', 'Montserrat-Bold.ttf', 'Montserrat-ExtraBold.ttf']);
  await load('Noto Sans Lao', ['NotoSansLao-Regular.ttf', 'NotoSansLao-Bold.ttf']);
}

String _iso(int daysFromNow) {
  final d = DateTime.now().add(Duration(days: daysFromNow));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

final _users = [user('a', 'Me'), user('b', 'John'), user('c', 'Ton'), user('d', 'Mike'), user('e', 'Al'), user('f', 'Bo')];

List<SessionDoc> _sessions() => [
      ses({'date': _iso(2), 'time': '18:00', 'duration': 2, 'calculated': false, 'courtName': 'Lao Badminton Hall', 'players': ['a', 'b', 'c', 'd', 'e', 'f'], 'createdBy': 'a'}, id: 's1'),
      ses({'date': _iso(-3), 'time': '19:00', 'duration': 3, 'calculated': false, 'courtName': 'Sports Center', 'players': ['a', 'b', 'c', 'd'], 'createdBy': 'a'}, id: 's2'),
    ];

List<PollDoc> _polls() => [
      poll({'date': _iso(3), 'time': '18:00', 'duration': 2, 'courtName': 'Lao Badminton Hall', 'minPlayers': 4, 'createdBy': 'a', 'responses': {'a': 0, 'b': 0}}, id: 'p1'),
    ];

void main() {
  setUpAll(_loadFonts);
  final themes = {'light': GsTheme.build(AppPalettes.mint, dark: false), 'dark': GsTheme.build(AppPalettes.navy, dark: true)};

  Future<void> shot(WidgetTester tester, String name, String mode, {String path = '/', Widget? screen, List<SessionDoc>? sessions, List<PollDoc>? polls, Future<void> Function(WidgetTester)? before}) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final h = BillHarness(users: _users, sessions: sessions ?? _sessions(), polls: polls ?? _polls());
    await h.pump(tester, screen ?? const SizedBox(), initial: path, theme: themes[mode]);
    if (before != null) await before(tester);
    if (Platform.isMacOS) {
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/${name}_$mode.png'));
    }
  }

  for (final mode in ['light', 'dark']) {
    testWidgets('sessions list $mode', (t) => shot(t, 'sessions_list', mode, path: '/sessions'));
    testWidgets('session detail games $mode', (t) => shot(t, 'session_detail_games', mode, path: '/session/s2'));
    testWidgets('session create step 1 $mode', (t) => shot(t, 'session_create', mode, path: '/session-create'));
    testWidgets('session create step 2 $mode', (t) async {
      await shot(t, 'session_create_step2', mode, path: '/session-create', before: (t) async {
        // the step 1 form is taller than the screen: scroll the list until the button is built
        await t.scrollUntilVisible(find.byKey(const ValueKey('wizNext')), 200, scrollable: find.byType(Scrollable).first);
        await t.tap(find.byKey(const ValueKey('wizNext')));
        await t.pumpAndSettle();
      });
    });
    testWidgets('polls $mode', (t) => shot(t, 'polls', mode, screen: const PollsScreen()));
    testWidgets('poll create $mode', (t) => shot(t, 'poll_create', mode, screen: const PollCreateScreen()));
    testWidgets('payments $mode', (t) => shot(t, 'payments', mode, screen: const PaymentsScreen(), sessions: [
          ses({'courtCost': 90000, 'courtPayer': 'b', 'date': _iso(-3), 'courtName': 'Sports Center', 'players': ['a', 'b']}, id: 's1'),
          ses({'shuttleTotal': 30000, 'shuttlePayer': 'c', 'date': _iso(-3), 'courtName': 'Sports Center', 'players': ['a', 'c']}, id: 's2'),
        ]));
    for (final tab in ['leaders', 'activity', 'spending']) {
      testWidgets('dashboard $tab $mode', (t) => shot(t, 'dashboard_$tab', mode, screen: DashboardScreen(initialTab: tab), sessions: [
            ses({'courtCost': 200000, 'courtPayer': 'a', 'shuttleTotal': 60000, 'shuttlePayer': 'b', 'date': _iso(-1), 'courtName': 'Sports Center', 'players': ['a', 'b', 'c', 'd']}, id: 's1'),
            ses({'courtCost': 150000, 'courtPayer': 'b', 'otherCosts': [{'name': 'Water', 'amount': 20000}], 'date': _iso(-2), 'courtName': 'Lao Badminton Hall', 'players': ['a', 'b', 'c']}, id: 's2'),
          ]));
    }
    testWidgets('session detail bill calculated $mode', (t) => shot(t, 'session_detail_bill_calculated', mode, path: '/session/s3?tab=bill', sessions: [
          ses({'courtCost': 135000, 'courtPayer': 'b', 'shuttleTotal': 45000, 'shuttlePayer': 'c', 'date': _iso(-3), 'time': '19:00', 'duration': 3, 'courtName': 'Sports Center', 'players': ['a', 'b', 'c'], 'createdBy': 'a'}, id: 's3'),
        ]));
    testWidgets('confirm sheet $mode', (t) => shot(t, 'confirm_sheet', mode, path: '/sessions', before: (t) async {
          await t.tap(find.byKey(const ValueKey('delete_s1')));
          await t.pumpAndSettle();
        }));
    testWidgets('bill edit form $mode', (t) => shot(t, 'bill_edit_form', mode, path: '/session/s2?tab=bill&edit=1'));
    testWidgets('session detail bill $mode', (t) => shot(t, 'session_detail_bill', mode, path: '/session/s1?tab=bill'));
  }
}
