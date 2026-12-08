// Icon packs gallery (3D, clay, sticker, plates, menu/nav) in light + dark. Same rules as gallery_test.dart.
// Renders every core/ui widget at 390 x 844 into goldens (light = mint, dark = navy) so the look can be compared with the
// web CSS. Goldens are compared on macOS only (font rasterising differs per OS); elsewhere the test only checks that
// everything renders without an exception. Update: flutter test --update-goldens test/core/ui/gallery_test.dart
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:godsmash/core/state/prefs.dart';
import 'package:godsmash/core/ui/gs_icon_packs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/theme/app_palettes.dart';
import 'package:godsmash/core/theme/gs_theme.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _loadFonts() async {
  Future<void> load(String family, Map<int, String> files) async {
    final l = FontLoader(family);
    for (final f in files.values) {
      l.addFont(rootBundle.load('assets/fonts/$f'));
    }
    await l.load();
  }

  await load('Montserrat', {400: 'Montserrat-Regular.ttf', 500: 'Montserrat-Medium.ttf', 600: 'Montserrat-SemiBold.ttf', 700: 'Montserrat-Bold.ttf', 800: 'Montserrat-ExtraBold.ttf'});
  await load('Noto Sans Lao', {400: 'NotoSansLao-Regular.ttf', 700: 'NotoSansLao-Bold.ttf'});
}

Widget _page(ThemeData theme, Widget body) => MaterialApp(debugShowCheckedModeBanner: false, theme: theme, home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(8), child: body)));

Widget _cell(String label, Widget icon, {double w = 58}) => SizedBox(width: w, child: Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(height: 48, child: Center(child: icon)),
      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 8)),
    ]));

Widget _grid(List<Widget> cells) => Wrap(runSpacing: 6, children: cells);
Widget _h(String t) => Padding(padding: const EdgeInsets.fromLTRB(2, 10, 0, 4), child: Text(t, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)));

const _keys3d = ['court', 'friends', 'market', 'poll', 'game', 'score', 'live', 'stats', 'calendar', 'clock', 'training', 'trophy', 'health', 'share', 'wallet'];
List<String> get _names => GsIcon.names.where((n) => !kGsIconPlain.contains(n)).toList()..sort();

Widget _sheet3d() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final v in GsIcon3DVariant.values) ...[
        _h('GsIcon3D variant ${v.name} (size 48)'),
        _grid([for (final k in _keys3d) _cell(k, GsIcon3D(k, size: 48, variant: v), w: 74)]),
      ],
    ]);

Widget _sheetClay() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _h('GsClayIcon (size 28 -> 38 px)'),
      _grid([for (final n in _names) _cell(n, GsClayIcon(n, size: 28))]),
    ]);

Widget _sheetSticker() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _h('GsStickerIcon (size 28 -> 39 px)'),
      _grid([for (final n in _names) _cell(n, GsStickerIcon(n, size: 28))]),
    ]);

Widget _sheetPlates() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final st in GsPlateStyle.values) ...[
        _h('GsPlateIcon ${st.name} (glyph 20)'),
        _grid([for (final n in _names) _cell(n, GsPlateIcon(n, size: 20, style: st), w: 52)]),
      ],
    ]);

Widget _sheetMenu() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final lk in kGsIconLooks) ...[
        _h('GsMenuIcon look $lk: nav (26) / title (30) / Home tiles + GsIcon3D'),
        _grid([
          for (final n in ['dashboard', 'sessions', 'ranking', 'globe', 'settings']) _cell(n, GsMenuIcon(n, visual: 26, look: lk)),
          for (final n in ['court', 'friends', 'market', 'poll', 'game', 'score', 'live']) _cell(n, GsMenuIcon(n, size: 40, look: lk), w: 58),
        ]),
      ],
      _h('fixed: shuttle / scoreboard in every plate style'),
      _grid([
        for (final st in GsPlateStyle.values) ...[_cell('shuttle ${st.name}', GsPlateIcon('shuttle', size: 24, style: st), w: 70), _cell('score ${st.name}', GsPlateIcon('scoreboard', size: 24, style: st), w: 70)],
        _cell('classic shuttle', const GsIcon('shuttle', size: 28), w: 70),
        _cell('classic score', const GsIcon('scoreboard', size: 28), w: 70),
      ]),
    ]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  final themes = {'light': GsTheme.build(AppPalettes.mint, dark: false), 'dark': GsTheme.build(AppPalettes.navy, dark: true)};
  final sheets = <String, (Widget Function(), double)>{
    'icons_3d_objects': (_sheet3d, 900),
    'icons_3d_clay': (_sheetClay, 900),
    'icons_3d_sticker': (_sheetSticker, 900),
    'icons_3d_plates': (_sheetPlates, 1500),
    'icons_3d_menu': (_sheetMenu, 1000),
  };

  for (final mode in themes.keys) {
    for (final p in sheets.entries) {
      testWidgets('${p.key} $mode', (tester) async {
        await tester.binding.setSurfaceSize(Size(390, p.value.$2));
        tester.view.devicePixelRatio = 2;
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.runAsync(() async {
          await tester.pumpWidget(_page(themes[mode]!, p.value.$1()));
          await Future<void>.delayed(const Duration(milliseconds: 600)); // flutter_svg parses off-frame
        });
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump();
        expect(tester.takeException(), isNull);
        if (Platform.isMacOS) {
          await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/${p.key}_$mode.png'));
        }
      });
    }
  }

  testWidgets('GsIcon.auto follows the iconStyle pref', (tester) async {
    for (final e in {'classic': GsIcon, '3d': GsPlateIcon, 'clay': GsPlateIcon, 'sticker': GsPlateIcon, 'glass': GsPlateIcon}.entries) {
      SharedPreferences.setMockInitialValues({PrefKeys.iconStyle: e.key});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(ProviderScope(overrides: [sharedPrefsProvider.overrideWithValue(prefs)], child: MaterialApp(theme: themes['light'], home: Scaffold(body: GsIcon.auto('calendar', size: 20)))));
      expect(find.byType(e.value), findsOneWidget, reason: e.key);
    }
    // no ProviderScope: classic, no exception
    await tester.pumpWidget(MaterialApp(theme: themes['light'], home: Scaffold(body: GsIcon.auto('calendar'))));
    expect(find.byType(GsPlateIcon), findsNothing);
    expect(gsIconLook('solar'), '3d');
  });

  test('pack data: every drawing composes a self-contained svg', () {
    for (final k in kGs3dBodies.keys) {
      final svg = gsComposeSvg(kGs3dBodies[k]!, vb: 64);
      for (final m in RegExp(r'(?:url\(#|href="#)([\w-]+)').allMatches(svg)) {
        expect(svg.contains('id="${m.group(1)}"'), isTrue, reason: '$k needs ${m.group(1)}');
      }
    }
    for (final n in GsIcon.names) {
      expect(kGsClayBodies.containsKey(n) && kGsStickerBodies.containsKey(n), isTrue, reason: n);
    }
  });
}
