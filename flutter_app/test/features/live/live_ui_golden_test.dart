// UI parity goldens of the live package at 390 x 844 dpr 2 (light = mint, dark = navy), compared by eye with the web
// screenshots of v288 (webref 10-live-*.png). Goldens are compared on macOS only (fonts rasterise per OS); elsewhere the
// test only checks that everything renders. Update: flutter test --update-goldens test/features/live/live_ui_golden_test.dart
import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:godsmash/features/live/engine/live_engine.dart';
import 'package:godsmash/features/live/ui/add_player_sheet.dart';
import 'package:godsmash/features/live/ui/live_screen.dart';
import 'package:godsmash/features/live/ui/pick_settings_view.dart';
import 'package:godsmash/features/live/ui/session_games_tab.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_fakes.dart';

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

class _NoBackend implements WriteBackend {
  @override
  String newId(String collectionPath) => 'new1';
  @override
  Future<void> commit(List<WriteOp> o) async {}
  @override
  Future<bool> createIfAbsent(String path, Map<String, dynamic> data) async => true;
}

const _webNames = {'a': 'Me', 'b': 'Ton', 'c': 'Al', 'd': 'Bo', 'e': 'John', 'f': 'Mike', 'me': 'Me'};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await _loadFonts();
    installEnglish();
  });

  final themes = {'light': GsTheme.build(AppPalettes.mint, dark: false), 'dark': GsTheme.build(AppPalettes.navy, dark: true)};
  final shots = <String, Future<void> Function(LiveEngine e)>{
    'live_scoring': (e) async {
      await e.startFromPair('s1', ['a', 'b'], ['c', 'd']);
      for (var i = 0; i < 11; i++) {
        e.tap('B', 1);
      }
      for (var i = 0; i < 14; i++) {
        e.tap('A', 1);
      }
    },
    'live_gameover': (e) async {
      await e.startFromPair('s1', ['a', 'b'], ['c', 'd']);
      for (var i = 0; i < 15; i++) {
        e.tap('B', 1);
      }
      for (var i = 0; i < 21; i++) {
        e.tap('A', 1);
      }
    },
    'live_setup': (e) async {
      await e.chooseSession('s1');
      for (final u in ['a', 'b', 'c', 'd']) {
        e.addPlayer(u);
      }
    },
    'live_setup_empty': (e) async {
      await e.chooseSession('s1');
    },
    'live_settings': (e) async {
      await e.startFromPair('s1', ['a', 'b'], ['c', 'd']);
      e.openSettings();
    },
    'live_watch': (e) async {
      e.startWatch('s_s1', {
        'id': 's_s1', 'sid': 's1', 'a': ['a', 'b'], 'b': ['c', 'd'], 'sa': 7, 'sb': 4, 'bo': 1, 'serve': 'A', 'sw': {'A': 0, 'B': 0}, 'gl': [], 'saved': 0,
        'tc': ['#0d9488', '#2dd4bf', '#ea580c', '#fb923c'], 'scorer': {'uid': 'u2', 'dev': 'x', 'name': 'Zed'}, 'updatedAt': 1, 'phase': 'count',
      });
    },
    'live_pick': (e) async {},
    'live_add_sheet': (e) async {
      await e.chooseSession('s1');
      e.addPlayer('a');
    },
    'live_menu': (e) async {
      await e.startFromPair('s1', ['a', 'b'], ['c', 'd']);
      for (var i = 0; i < 3; i++) {
        e.tap('B', 1);
      }
      for (var i = 0; i < 7; i++) {
        e.tap('A', 1);
      }
      e.menu(true);
    },
  };

  for (final mode in themes.keys) {
    for (final s in shots.entries) {
      testWidgets('golden ${s.key} $mode', (tester) async {
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = const Size(780, 1688); // 390 x 844 css px like the web shots
        addTearDown(tester.view.reset);
        final (e, _, _, _) = await makeEngine(nameMap: _webNames);
        addTearDown(e.dispose);
        final prefs = await SharedPreferences.getInstance();
        await s.value(e);
        final isPick = s.key == 'live_pick';
        await tester.runAsync(() async {
          await tester.pumpWidget(ProviderScope(
            overrides: [sharedPrefsProvider.overrideWithValue(prefs)],
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: themes[mode],
              home: isPick
                  ? PickView(
                      engine: e,
                      sessions: const [
                        LiveSession(id: 's1', date: '2026-12-05', mode: 'competition', players: ['a', 'b', 'c', 'd', 'e'], courtName: 'Sports Center'),
                        LiveSession(id: 's0', date: '2026-12-01', mode: 'competition', players: ['a', 'b'], courtName: 'Lao Hall'),
                      ],
                      onClose: () {},
                      onChoose: (_) {})
                  : LiveScreen(sid: 's1', engine: e, keepAwake: false, autoOpen: false),
            ),
          ));
          await Future<void>.delayed(const Duration(milliseconds: 300)); // flutter_svg parses off-frame
        });
        if (s.key == 'live_add_sheet') {
          unawaited(showAddPlayerSheet(tester.element(find.byType(Scaffold).first), e));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 600));
        }
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump();
        expect(tester.takeException(), isNull);
        if (Platform.isMacOS) {
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/${s.key}_$mode.png'));
        }
      });
    }
  }

  // the session Games tab (web 06-session-detail-games): launch tiles, summary bars, saved matches; and the Add score form
  for (final mode in themes.keys) {
    for (final open in [false, true]) {
      testWidgets('golden games tab ${open ? 'form' : 'list'} $mode', (tester) async {
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = const Size(780, 1688);
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        final env = AppEnv.parse(envName: 'test', testApiKey: 'k', testAppId: 'a', testSenderId: 's');
        final repos = GsRepos(env: env, db: () => throw StateError('no db'), backend: _NoBackend());
        final session = SessionDoc('s1', {'groupId': 'g1', 'date': '2026-12-07', 'players': ['me', 'a', 'b', 'c'], 'mode': 'competition', 'gameType': 'md', 'createdBy': 'me'});
        final users = {for (final e in _webNames.entries) e.key: UserDoc(e.key, {'displayName': e.value})};
        final ms = [
          MatchDoc('m1', {'groupId': 'g1', 'sessionId': 's1', 'type': 'md', 'teamA': ['a', 'b'], 'teamB': ['c', 'me'], 'games': [{'a': 21, 'b': 10}], 'createdBy': 'me', 'createdAt': 1000, 'live': true, 'minutes': 20}),
          MatchDoc('m2', {'groupId': 'g1', 'sessionId': 's1', 'type': 'md', 'teamA': ['a', 'c'], 'teamB': ['b', 'me'], 'games': [{'a': 18, 'b': 21}], 'createdBy': 'a', 'createdAt': 2000}),
        ];
        await tester.runAsync(() async {
          await tester.pumpWidget(ProviderScope(
            overrides: [
              reposProvider.overrideWithValue(repos),
              currentGroupIdProvider.overrideWithValue('g1'),
              currentUidProvider.overrideWithValue('me'),
              isSuperAdminProvider.overrideWithValue(false),
              currentGroupProvider.overrideWithValue(null),
              currentMemberProvider.overrideWithValue(MemberDoc('g1_me', {'gid': 'g1', 'uid': 'me', 'role': 'member', 'status': 'active'})),
              usersByIdProvider.overrideWithValue(users),
              sessionByIdProvider((gid: 'g1', id: 's1')).overrideWithValue(session),
              groupMatchesProvider('g1').overrideWithValue(AsyncData(ms)),
            ],
            child: MaterialApp(debugShowCheckedModeBanner: false, theme: themes[mode], home: Scaffold(appBar: GsAppBar(title: 'Godsmash', showBack: false), body: const SingleChildScrollView(padding: EdgeInsets.all(16), child: SessionGamesTab('s1')))),
          ));
          await Future<void>.delayed(const Duration(milliseconds: 300));
        });
        await tester.pump();
        if (open) {
          await tester.tap(find.byKey(const ValueKey('addScoreBtn')));
          await tester.pump();
          await tester.tap(find.byKey(const ValueKey('gfAa')));
          await tester.tap(find.byKey(const ValueKey('gfAb')));
          await tester.pump();
        }
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);
        if (Platform.isMacOS) {
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/live_games_tab_${open ? 'form' : 'list'}_$mode.png'));
        }
      });
    }
  }
}
