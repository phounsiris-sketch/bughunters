import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/bill/helpers.dart';

Future<void> _open(WidgetTester tester, Future<String?> Function(BuildContext) show, List<String?> out) async {
  installTestI18n();
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) => Center(child: GsButton(label: 'go', expand: false, onPressed: () async => out.add(await show(c))))))));
  await tester.tap(find.text('go'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('date: shows the month, picks a day and closes', (tester) async {
    final out = <String?>[];
    await _open(tester, (c) => showGsDatePicker(c, '2026-12-10'), out);
    expect(find.text('December 2026'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('dpDay_2026-12-24')));
    await tester.pumpAndSettle();
    expect(out, ['2026-12-24']);
    expect(find.byKey(const ValueKey('gsPickerPop')), findsNothing);
  });

  testWidgets('date: days outside min/max cannot be picked', (tester) async {
    final out = <String?>[];
    await _open(tester, (c) => showGsDatePicker(c, '2026-12-10', min: '2026-12-05', max: '2026-12-20'), out);
    await tester.tap(find.byKey(const ValueKey('dpDay_2026-12-02')));
    await tester.tap(find.byKey(const ValueKey('dpDay_2026-12-28')));
    await tester.pumpAndSettle();
    expect(out, isEmpty);
    expect(find.byKey(const ValueKey('gsPickerPop')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('dpDay_2026-12-20')));
    await tester.pumpAndSettle();
    expect(out, ['2026-12-20']);
  });

  testWidgets('date: month navigation wraps the year', (tester) async {
    final out = <String?>[];
    await _open(tester, (c) => showGsDatePicker(c, '2026-12-10'), out);
    await tester.tap(find.bySemanticsLabel('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('January 2027'), findsOneWidget);
  });

  testWidgets('time: minutes come in steps of 5, every tap counts, Done closes', (tester) async {
    final out = <String?>[];
    await _open(tester, (c) => showGsTimePicker(c, '18:00'), out);
    expect(find.text('18:00'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('dp_m10')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('dp_h19')));
    await tester.pump();
    expect(find.byKey(const ValueKey('dp_m33')), findsNothing, reason: 'only multiples of 5');
    await tester.tap(find.byKey(const ValueKey('dpDone')));
    await tester.pumpAndSettle();
    expect(out, ['19:10']);
  });

  testWidgets('time: closing without a tap returns null', (tester) async {
    final out = <String?>[];
    await _open(tester, (c) => showGsTimePicker(c, '18:00'), out);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(out, [null]);
  });
}
