// Goldens of the rank_home screens at 390 x 844, dpr 2, light (mint) + dark (navy), to compare with the web PNGs.
// Compared on macOS only (font rasterising differs per OS). Update: flutter test --update-goldens test/features/rank_home/goldens_test.dart
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/theme/app_palettes.dart';
import 'package:godsmash/core/theme/gs_theme.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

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

/// Mock like the web uimatrix: Me, John, Ton, Mike, Al, Bo; one upcoming session; matches this month.
final int _now = DateTime.utc(2026, 12, 8, 3).millisecondsSinceEpoch;
const _names = {'me': 'Me', 'john': 'John', 'ton': 'Ton', 'mike': 'Mike', 'al': 'Al', 'bo': 'Bo'};

Seed mockSeed() {
  final results = [true, false, true, true, false, true, true, false, true, true, false, false, true];
  return Seed(
    now: _now,
    groupName: 'Godsmash',
    users: _names,
    sessions: [
      SessionDoc.fromMap('s1', {'groupId': 'g', 'date': '2026-12-10', 'time': '18:00', 'courtName': 'Lao Badminton Hall', 'players': ['me', 'john', 'ton', 'mike', 'al', 'bo']}),
    ],
    matches: [
      for (var i = 0; i < results.length; i++)
        match('m$i', '2026-12-0${1 + i % 7}', i.isEven ? ['me', 'john'] : ['me', 'ton'], i.isEven ? ['mike', 'al'] : ['bo', 'al'], results[i], createdAt: _now - (results.length - i) * 3600000),
    ],
  );
}

/// Extra shots: bell panel, Progress sheet, create sheet (tap a key, then settle)
const _taps = {
  'bell': ('/home', 'bellBtn'),
  'progress': ('/stats', 'progressBtn'),
  'create': ('/games', 'shellFab'),
  'groups': ('/home', 'groupSwitch'),
};

final _themes = {'light': GsTheme.build(AppPalettes.mint, dark: false), 'dark': GsTheme.build(AppPalettes.navy, dark: true)};

void main() {
  setUpAll(_loadFonts);
  for (final mode in _themes.keys) {
    final screens = {'home': '/home', 'games': '/games', 'stats': '/stats', 'rivals': '/stats?tab=h2h', 'matches': '/matches-all'};
    for (final e in _taps.entries) {
      testWidgets('golden ${e.key} $mode', (tester) async {
        await pumpApp(tester, mockSeed(), initial: e.value.$1, theme: _themes[mode], size: const Size(780, 1688), dpr: 2);
        await tester.tap(find.byKey(ValueKey(e.value.$2)));
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 150));
        }
        if (Platform.isMacOS) await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/${e.key}_$mode.png'));
      });
    }
    for (final e in screens.entries) {
      testWidgets('golden ${e.key} $mode', (tester) async {
        await pumpApp(tester, mockSeed(), initial: e.value, theme: _themes[mode], size: const Size(780, 1688), dpr: 2);
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 150));
        }
        if (Platform.isMacOS) await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/${e.key}_$mode.png'));
      });
    }
  }
}
