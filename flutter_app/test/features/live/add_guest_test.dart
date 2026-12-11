import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/live/engine/live_engine.dart';

import 'live_fakes.dart';

void main() {
  setUpAll(installEnglish);

  test('guest: created, joins the session, lands in the team', () async {
    final joined = <String>[];
    final (e, _, _, _) = await makeEngine(
      canAddGuest: () => true,
      addGuest: (n) async => (result: AddGuestResult.ok, uid: 'g_$n'),
      joinSession: (sid, u) async {
        joined.add(u);
        return true;
      },
    );
    await e.open('s1');
    expect(await e.addGuestPlayer('  New   Guest '), AddGuestResult.ok);
    expect(joined, ['g_New Guest']);
    expect(e.line.a, contains('g_New Guest'));
  });

  test('guest: empty name, existing name and no right', () async {
    final (e, _, _, _) = await makeEngine(
      canAddGuest: () => true,
      addGuest: (n) async => (result: AddGuestResult.exists, uid: null),
      joinSession: (_, _) async => true,
    );
    await e.open('s1');
    expect(await e.addGuestPlayer('   '), AddGuestResult.empty);
    expect(await e.addGuestPlayer('Ann'), AddGuestResult.exists);
    final (e2, _, _, _) = await makeEngine();
    await e2.open('s1');
    expect(e2.canAddGuest, isFalse);
    expect(await e2.addGuestPlayer('x'), AddGuestResult.failed);
  });

  test('a running tournament blocks adding someone new, not a session player', () async {
    final (e, _, _, _) = await makeEngine(
      tourRunning: (_) => true,
      joinSession: (_, _) async => true,
    );
    await e.open('s1');
    expect(e.addBlockedByTour, isTrue);
    expect(await e.addPickedPlayer('zzz'), isFalse);
    expect(await e.addPickedPlayer('a'), isTrue);
  });
}
