import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/live/ui/change_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/live/engine/live_engine.dart';
import 'package:godsmash/features/live/tour_port.dart';

import 'live_fakes.dart';

class _Port implements LiveTourPort {
  _Port(this.cands);
  final List<({String u, int k})> cands;
  @override
  TourCands? candidates(Map<String, dynamic> tour, List<String> a, List<String> b, String outUid) =>
      TourCands(cands, cands.isEmpty ? null : cands.first.u);
  @override
  Future<bool> walkover(BuildContext context, Map<String, dynamic> tour, List<String> a, List<String> b) async => true;
}

Future<LiveEngine> tourGame(LiveTourPort port) async {
  final (e, _, _, _) = await makeEngine(tourPort: port);
  await e.startFromPair('s1', ['a', 'b'], ['c', 'd'], tour: {'ph': 2, 'sid': 's1'});
  return e;
}

void main() {
  sheetTests();
  test('a tournament game opens the stand-in sheet, not the Players editor', () async {
    final e = await tourGame(_Port([(u: 'e', k: 1), (u: 'f', k: 2)]));
    e.openPlayers('a');
    expect(e.chg, isNotNull);
    expect(e.chg!.out, 'a');
    expect(e.mode, isNot(LiveMode.players));
    expect(e.draft, isNull);
  });

  test('menu Players opens the sheet with nobody selected; scope toggles', () async {
    final e = await tourGame(_Port([(u: 'e', k: 0)]));
    e.openPlayers();
    expect(e.chg!.out, isNull);
    expect(e.changeCands(), isNull);
    e.changeOut('b');
    expect(e.changeCands()!.best, 'e');
    e.changeScope(true);
    expect(e.chg!.all, isTrue);
  });

  test('this game: stand-in goes to tour.subs with reason other, score kept, Undo restores', () async {
    final e = await tourGame(_Port([(u: 'e', k: 0)]));
    e.game!.sa = 5;
    e.openPlayers('a');
    expect(e.changeIn('e'), isTrue);
    expect(e.chg, isNull);
    expect(e.game!.a, ['e', 'b']);
    expect(e.game!.sa, 5);
    final subs = e.game!.tour!['subs'] as List;
    expect(subs.single, {'from': 'a', 'to': 'e', 'why': 'other', 'note': '', 'all': false});
    expect(e.game!.changes.single['out'], 'a');
    expect(e.changeToast, isNotNull);
    e.undoChange();
    expect(e.game!.a, ['a', 'b']);
    expect((e.game!.tour!['subs'] as List), isEmpty);
    expect(e.game!.changes, isEmpty);
  });

  test('all remaining: reason injury, all true', () async {
    final e = await tourGame(_Port([(u: 'e', k: 0)]));
    e.openPlayers('c');
    e.changeScope(true);
    e.changeIn('e');
    expect(e.game!.b, ['e', 'd']);
    expect((e.game!.tour!['subs'] as List).single, containsPair('why', 'injury'));
    expect((e.game!.tour!['subs'] as List).single, containsPair('all', true));
  });

  test('someone who is not a candidate cannot come in', () async {
    final e = await tourGame(_Port([(u: 'e', k: 0)]));
    e.openPlayers('a');
    expect(e.changeIn('f'), isFalse);
    expect(e.game!.a, ['a', 'b']);
  });

  test('without a port the plain Players editor still opens', () async {
    final (e, _, _, _) = await makeEngine();
    await e.startFromPair('s1', ['a', 'b'], ['c', 'd'], tour: {'ph': 2});
    e.openPlayers('a');
    expect(e.chg, isNull);
    expect(e.mode, LiveMode.players);
  });
}

void sheetTests() {
  Future<LiveEngine> shown(WidgetTester tester, LiveTourPort port, {String? out}) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final e = await tourGame(port);
    addTearDown(e.dispose);
    e.openPlayers(out);
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(home: Scaffold(body: SingleChildScrollView(child: ChangeSheetBody(engine: e)))),
    ));
    await tester.pump();
    return e;
  }

  testWidgets('no one selected: the pick hint shows and no substitutes', (tester) async {
    await shown(tester, _Port([(u: 'e', k: 1)]));
    expect(find.text(t('lsChgPick')), findsOneWidget);
    expect(find.byKey(const ValueKey('chgInE')), findsNothing);
  });

  testWidgets('ranked substitutes: Best tag on the first, played count; tap brings him in', (tester) async {
    final e = await shown(tester, _Port([(u: 'e', k: 1), (u: 'f', k: 2)]), out: 'a');
    expect(find.byKey(const ValueKey('chgIne')), findsOneWidget);
    expect(find.textContaining(t('lsChgBest')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('chgIne')));
    await tester.pump();
    expect(e.game!.a, ['e', 'b']);
  });

  testWidgets('nobody free: walkover button and the none hint', (tester) async {
    await shown(tester, _Port(const []), out: 'a');
    expect(find.text(t('tourSubNone')), findsOneWidget);
    expect(find.byKey(const ValueKey('chgWalkover')), findsOneWidget);
  });
}
