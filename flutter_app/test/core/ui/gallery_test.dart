// Renders every core/ui widget at 390 x 844 into goldens (light = mint, dark = navy) so the look can be compared with the
// web CSS. Goldens are compared on macOS only (font rasterising differs per OS); elsewhere the test only checks that
// everything renders without an exception. Update: flutter test --update-goldens test/core/ui/gallery_test.dart
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/theme/app_palettes.dart';
import 'package:godsmash/core/theme/app_tokens.dart';
import 'package:godsmash/core/theme/gs_theme.dart';
import 'package:godsmash/core/theme/type_scale.dart';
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

Widget _page(ThemeData theme, Widget Function(BuildContext) body, {PreferredSizeWidget? appBar}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: Scaffold(appBar: appBar, body: Builder(builder: body)),
    );

Widget _scroll(List<Widget> children) => SingleChildScrollView(padding: const EdgeInsets.all(Gs.s4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children));

Widget _basics(BuildContext c) => _scroll([
      const GsSectionTitle('Buttons'),
      GsCard(child: Column(children: [
        GsButton(label: 'Save session', onPressed: () {}),
        const SizedBox(height: 8),
        GsButton(label: 'Secondary', kind: GsButtonKind.secondary, onPressed: () {}),
        const SizedBox(height: 8),
        GsButton(label: 'Cancel', kind: GsButtonKind.ghost, onPressed: () {}),
        const SizedBox(height: 8),
        GsButton(label: 'Delete', kind: GsButtonKind.danger, onPressed: () {}),
        const SizedBox(height: 8),
        GsButton(label: 'Share to LINE', kind: GsButtonKind.share, icon: 'share', onPressed: () {}),
        const SizedBox(height: 8),
        const GsButton(label: 'Disabled', onPressed: null),
        const SizedBox(height: 8),
        Row(children: [
          GsButton(label: 'Edit', size: GsButtonSize.small, expand: false, kind: GsButtonKind.secondary, icon: 'edit', onPressed: () {}),
          const SizedBox(width: 8),
          GsButton(label: 'Remove', size: GsButtonSize.small, expand: false, kind: GsButtonKind.danger, onPressed: () {}),
        ]),
      ])),
      const GsSectionTitle('Chips and pills'),
      GsCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GsChips(children: [GsChip('All', selected: true, onTap: () {}), GsChip('Court', onTap: () {}), GsChip('Shuttle', icon: 'shuttle', onTap: () {}), GsChip('ທັງໝົດ', onTap: () {})]),
        const Wrap(spacing: 8, runSpacing: 8, children: [
          GsPill('Upcoming', tone: GsPillTone.blue),
          GsPill('Paid', tone: GsPillTone.green),
          GsPill('Costs', tone: GsPillTone.orange),
          GsPill('Unpaid', tone: GsPillTone.red),
          GsPill('Open', tone: GsPillTone.teal),
          GsPill('Closed'),
          GsPill('ຈ່າຍແລ້ວ', tone: GsPillTone.green),
        ]),
      ])),
      const GsSectionTitle('Segmented'),
      GsCard(child: Column(children: [
        GsSegmented<String>(options: const {'dark': 'Dark', 'light': 'Light'}, value: 'dark', onChanged: (_) {}),
        const SizedBox(height: 12),
        GsSegmented<int>(tabs: true, options: const {0: 'Week', 1: 'Month', 2: 'All'}, value: 1, onChanged: (_) {}),
      ])),
    ]);

Widget _lists(BuildContext c) => _scroll([
      const GsSectionTitle('List rows'),
      GsListRow(title: 'Tuesday night', subtitle: '18:00 - 21:00, Court 3', trailing: const GsPill('Upcoming', tone: GsPillTone.blue), onTap: () {}),
      GsListRow(title: 'Court bookings', subtitle: 'Find a court', icon: 'court', chevron: true, onTap: () {}),
      GsCard(child: Column(children: [
        GsListRow(plain: true, title: 'Somsak', leading: const GsAvatar(name: 'Somsak', uid: 'u1'), trailing: Text('45,000', style: TextStyle(fontWeight: FontWeight.w600, color: AppTokens.of(c).accent))),
        const GsListRow(plain: true, last: true, title: 'Noy', leading: GsAvatar(name: 'Noy', uid: 'u2')),
      ])),
      const GsSectionTitle('Avatars'),
      const GsCard(child: Wrap(spacing: 14, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
        GsAvatar(name: 'Anna', uid: 'a'),
        GsAvatar(name: 'Bob', uid: 'bb', size: 48, frame: GsAvatarFrame.gold),
        GsAvatar(name: 'Cat', uid: 'c', size: 48, frame: GsAvatarFrame.court),
        GsAvatar(name: 'Dan', uid: 'dd', size: 48, frame: GsAvatarFrame.neon),
        GsAvatar(name: 'Eve', uid: 'e', size: 48, frame: GsAvatarFrame.dash),
        GsAvatar(name: 'Fay', uid: 'f', size: 72, frame: GsAvatarFrame.gold),
      ])),
      const GsSectionTitle('Badge, stepper, input'),
      GsCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const GsBadge(count: 3, child: GsIcon('bell', size: 28)),
          const SizedBox(width: 20),
          const GsBadge(count: 120),
          const Spacer(),
          GsStepper(value: 4, onChanged: (_) {}),
        ]),
        const SizedBox(height: 12),
        GsStepper(value: 2, compact: true, onChanged: (_) {}),
        const SizedBox(height: 16),
        const GsInput(label: 'Session name', hint: 'Tuesday night'),
        const GsInput(label: 'Phone', prefixText: '+856 20', hint: '12345678', group: false),
      ])),
      const GsEmpty(title: 'No sessions yet', text: 'Create the first one with the + button', icon: 'sessions'),
    ]);

Widget _icons(BuildContext c) => _scroll([
      const GsSectionTitle('Icons (classic)'),
      GsCard(child: Wrap(spacing: 14, runSpacing: 14, children: [for (final n in GsIcon.names) GsIcon(n, size: 26, color: AppTokens.of(c).accent)])),
      const GsSectionTitle('Sheet'),
      const GsSheet(title: 'Delete this session?', big: '45,000', body: 'This cannot be undone.', actions: [
        GsButton(label: 'Cancel', kind: GsButtonKind.secondary, onPressed: null),
        GsButton(label: 'Delete', kind: GsButtonKind.danger, onPressed: null),
      ]),
    ]);

Widget _material(BuildContext c) => _scroll([
      const TextField(decoration: InputDecoration(hintText: 'Plain TextField')),
      const SizedBox(height: 12),
      FilledButton(onPressed: () {}, child: const Text('FilledButton')),
      const SizedBox(height: 8),
      OutlinedButton(onPressed: () {}, child: const Text('OutlinedButton')),
      TextButton(onPressed: () {}, child: const Text('TextButton')),
      Wrap(spacing: 8, children: [FilterChip(label: const Text('Chip'), onSelected: (_) {}, selected: false), FilterChip(label: const Text('Selected'), onSelected: (_) {}, selected: true)]),
      Row(children: [Switch(value: true, onChanged: (_) {}), Switch(value: false, onChanged: (_) {}), Checkbox(value: true, onChanged: (_) {})]),
      Slider(value: .4, onChanged: (_) {}),
      const Divider(),
      const ListTile(leading: Icon(Icons.person), title: Text('ListTile title'), subtitle: Text('subtitle text')),
      const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('Material Card, body text in Montserrat'))),
      const Text('ຂໍ້ຄວາມພາສາລາວ ທົດສອບ', style: TextStyle(fontSize: 16)),
      const SizedBox(height: 12),
      const AlertDialog(title: Text('AlertDialog'), content: Text('Dialog body text'), actions: [TextButton(onPressed: null, child: Text('OK'))]),
    ]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  final themes = {'light': GsTheme.build(AppPalettes.mint, dark: false), 'dark': GsTheme.build(AppPalettes.navy, dark: true)};
  final pages = <String, Widget Function(BuildContext)>{'basics': _basics, 'lists': _lists, 'icons_sheet': _icons, 'material': _material};

  for (final mode in themes.keys) {
    for (final p in pages.entries) {
      testWidgets('gallery ${p.key} $mode', (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        tester.view.devicePixelRatio = 2;
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.runAsync(() async {
          await tester.pumpWidget(_page(themes[mode]!, p.value, appBar: GsAppBar(title: 'Godsmash', subtitle: '${p.key} - $mode', showBack: false, actions: [GsHeaderButton(label: 'EN', onTap: () {}), GsHeaderButton(icon: 'sun', onTap: () {})])));
          await Future<void>.delayed(const Duration(milliseconds: 300)); // flutter_svg parses off-frame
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

  testWidgets('every palette and special builds a theme', (tester) async {
    for (final id in [...AppPalettes.darkIds, ...AppPalettes.lightIds, 'halloween', 'cny', 'orbs', 'pirate', 'reaper', 'doraemon', 'valentine', 'jujutsu']) {
      expect(GsTheme.byId(id), isNotNull, reason: id);
    }
  });
}
