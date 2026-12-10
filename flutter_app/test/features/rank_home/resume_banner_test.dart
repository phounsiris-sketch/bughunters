import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/rank_home/_contracts.dart';
import 'package:godsmash/features/rank_home/screens/home_screen.dart' show HealthHomeCard;
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

SessionDoc session(String id, Map<String, dynamic> m) => SessionDoc.fromMap(id, {'groupId': 'g', 'courtName': 'Court A', 'players': ['me', 'ton', 'al', 'bo'], ...m});

String saved(String sid, {int sa = 7, int sb = 5, String? over}) => jsonEncode({
      'sid': sid, 'type': 'md', 'a': ['me', 'ton'], 'b': ['al', 'bo'], 'sa': sa, 'sb': sb, 'serve': 'A', 'hist': [], 'over': over, 'bo': 1,
    });

void main() {
  final i18n = testI18n();
  String t(String k) => i18n.t(k);
  final open = session('s1', {'date': '2026-10-18', 'time': '09:00'});
  final m = match('m1', '2026-10-17', ['me', 'ton'], ['al', 'bo'], true);
  const users = {'me': 'Me', 'ton': 'Ton', 'al': 'Al', 'bo': 'Bo'};

  group('home resume banner (web lsInProgress)', () {
    testWidgets('a saved score on the phone shows the banner with score and Continue', (tester) async {
      await pumpApp(tester, Seed(users: users, sessions: [open], matches: [m], prefs: {'godsmash_live_v1': saved('s1')}));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('resumeBanner')), findsOneWidget);
      expect(find.text(t('lsResume')), findsOneWidget);
      expect(find.text('7 – 5'), findsOneWidget);
      expect(find.text(t('lsContinue')), findsOneWidget);
    });

    testWidgets('nothing saved, 0-0, over, or session unknown: no banner', (tester) async {
      for (final p in <Map<String, Object>>[
        {},
        {'godsmash_live_v1': saved('s1', sa: 0, sb: 0)},
        {'godsmash_live_v1': saved('s1', over: 'A')},
        {'godsmash_live_v1': saved('gone')},
      ]) {
        await pumpApp(tester, Seed(users: users, sessions: [open], matches: [m], prefs: p));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('resumeBanner')), findsNothing);
      }
    });

    testWidgets('a cancelled session drops the banner', (tester) async {
      final done = session('s1', {'date': '2026-10-18', 'status': 'cancelled'});
      await pumpApp(tester, Seed(users: users, sessions: [done], matches: [m], prefs: {'godsmash_live_v1': saved('s1')}));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('resumeBanner')), findsNothing);
    });

    testWidgets('X asks first, then removes the banner', (tester) async {
      await pumpApp(tester, Seed(users: users, sessions: [open], matches: [m], prefs: {'godsmash_live_v1': saved('s1')}));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('resumeBannerX')));
      await tester.pumpAndSettle();
      expect(find.text(t('lsExitConfirm')), findsOneWidget);
      await tester.tap(find.text(t('confirm')).last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('resumeBanner')), findsNothing);
    });
  });

  group('home Health card', () {
    const hh = HomeHealth(totalMin: 125, kcal: 800, hasKcal: true, sessions: 3, weeks: [(n: 1, min: 60, now: false), (n: 2, min: 65, now: true)]);
    testWidgets('shows this month, bars and sessions; tap opens Health on month', (tester) async {
      final router = await pumpApp(tester, Seed(users: users, sessions: [open], matches: [m]), extra: [homeHealthProvider.overrideWithValue(hh)]);
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await tester.drag(find.byKey(const ValueKey('homeStrip')), const Offset(-380, 0));
        await tester.pumpAndSettle();
      }
      expect(find.byType(HealthHomeCard), findsOneWidget);
      expect(find.textContaining('2:05'), findsOneWidget);
      expect(find.textContaining('800 ${t('healthKcalUnit')} · 3 ${t('healthSessions')}'), findsOneWidget);
      await tester.tap(find.byType(HealthHomeCard));
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.toString(), '/health?k=month');
    });

    testWidgets('no data source: no Health card', (tester) async {
      await pumpApp(tester, Seed(users: users, sessions: [open], matches: [m]));
      await tester.pumpAndSettle();
      expect(find.byType(HealthHomeCard), findsNothing);
    });
  });
}
