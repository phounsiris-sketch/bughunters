import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/rank_home/widgets/bell_panel.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

PollDoc poll(String id, Map<String, dynamic> m) => PollDoc.fromMap(id, {'groupId': 'g', 'status': 'open', 'date': '2026-10-25', 'time': '19:00', 'answers': ['Join', 'Skip'], 'createdBy': 'bo', 'courtName': 'A', 'createdAt': testNow - 3600000, ...m});

void main() {
  final i18n = testI18n();
  String t(String k) => i18n.t(k);
  final users = {'me': 'Me', 'bo': 'Bo', 'ton': 'Ton'};

  testWidgets('bell shows the unread count, opens the panel, marks everything seen', (tester) async {
    await pumpApp(tester, Seed(users: users, polls: [poll('p1', {}), poll('p2', {'createdBy': 'ton'})]));
    expect(find.byKey(const ValueKey('bellBadge')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('bellBadge')), matching: find.text('2')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bellBtn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bellPanel')), findsOneWidget);
    expect(find.text(t('notifications').toUpperCase()), findsWidgets);
    expect(find.text(t('notificationTag')), findsWidgets);
    // opening marks everything as seen: the badge is gone once the panel closes
    await tester.tapAt(const Offset(5, 1700));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bellBadge')), findsNothing);
  });

  testWidgets('filter chips count reminders and notifications; delete one; clear all', (tester) async {
    // a poll closing in 2 hours that I have not answered = one reminder, plus a new-poll notification
    final close = testNow + 2 * 3600000;
    await pumpApp(tester, Seed(users: users, polls: [poll('p1', {'closesAt': close})]));
    await tester.tap(find.byKey(const ValueKey('bellBtn')));
    await tester.pumpAndSettle();
    expect(find.text('${t('allWord')} 2'), findsOneWidget);
    expect(find.text('${t('reminders')} 1'), findsOneWidget);
    expect(find.text('${t('notificationsWord')} 1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bellFilter-remind')));
    await tester.pumpAndSettle();
    expect(find.text(t('reminderTag')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bellFilter-all')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(t('delete')).first);
    await tester.pumpAndSettle();
    expect(find.text('${t('allWord')} 1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bellClear')));
    await tester.pumpAndSettle();
    expect(find.text(t('noNotifications')), findsOneWidget);
  });

  testWidgets('tapping an item goes to its page', (tester) async {
    await pumpApp(tester, Seed(users: users, polls: [poll('p1', {})]));
    await tester.tap(find.byKey(const ValueKey('bellBtn')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Bo created a poll'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stub-polls')), findsOneWidget);
  });

  testWidgets('push rows: this phone state and the log (with the unseen dot rule)', (tester) async {
    await pumpApp(tester, Seed(users: users, pushState: 'off'));
    expect(find.byKey(const ValueKey('bellDot')), findsOneWidget); // push off and nothing unread = a dot
    await tester.tap(find.byKey(const ValueKey('bellBtn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('${t('pbThisPhone')}: ${t('pbSt_off')}'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bellPushLog')));
    await tester.pumpAndSettle();
    expect(find.text(t('pbLogEmpty')), findsOneWidget);
  });

  test('push links map to routes like js openFromHash', () {
    expect(pushLinkToRoute('#session=abc-1'), '/session/abc-1');
    expect(pushLinkToRoute('#polls'), '/polls');
    expect(pushLinkToRoute('#payments'), '/payments');
    expect(pushLinkToRoute('#buddies'), '/public?tab=buddies');
    expect(pushLinkToRoute('javascript:alert(1)'), isNull);
    expect(pushLinkToRoute(''), isNull);
  });
}
