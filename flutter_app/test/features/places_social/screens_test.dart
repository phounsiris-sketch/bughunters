import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart' show GsButton;
import 'package:godsmash/features/places_social/logic/health_engine.dart';
import 'package:godsmash/features/places_social/places_social.dart';
import 'package:godsmash/features/places_social/providers.dart';
import 'package:godsmash/features/places_social/screens/public_screen.dart';
import 'package:godsmash/features/places_social/screens/health_screens.dart';
import 'package:godsmash/features/places_social/widgets/calendar_strip.dart';
import 'package:godsmash/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, String> readJson(String name) =>
    (jsonDecode(File('assets/i18n/$name.json').readAsStringSync()) as Map<String, dynamic>).map((k, v) => MapEntry(k, v as String));

final int future = DateTime.now().add(const Duration(days: 3)).millisecondsSinceEpoch;
String isoOf(int ms) => DateTime.fromMillisecondsSinceEpoch(ms).toIso8601String().substring(0, 10);

OpenGameDoc game(String id, Map<String, dynamic> m) => OpenGameDoc(id, {
      'hostId': 'host',
      'title': 'Doubles',
      'date': isoOf(future),
      'time': '18:00',
      'duration': 2,
      'courtId': 'c1',
      'courtName': 'Court One',
      'slots': 4,
      'players': ['host'],
      'waitlist': <String>[],
      'status': 'open',
      'city': 'Vientiane',
      'gameType': 'md',
      'mode': 'fun',
      'price': 20000,
      'currency': 'LAK',
      ...m,
    });

Future<void> pump(WidgetTester tester, Widget child, {List<Override> overrides = const []}) async {
  SharedPreferences.setMockInitialValues({'publicCity': 'Vientiane'});
  final prefs = await SharedPreferences.getInstance();
  I18n(en: {...readJson('en'), ...readJson('fl_en')}, la: {...readJson('la'), ...readJson('fl_la')}, lang: 'en').install();
  await tester.binding.setSurfaceSize(const Size(420, 2600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      currentUidProvider.overrideWithValue('me'),
      isSuperAdminProvider.overrideWithValue(false),
      myMembershipsProvider.overrideWith((ref) => Stream.value(const <MemberDoc>[])),
      myGroupsProvider.overrideWith((ref) async => const <GroupDoc>[]),
      usersProvider.overrideWith((ref) => Stream.value([UserDoc('me', {'displayName': 'Me'}), UserDoc('host', {'displayName': 'Hosty'}), UserDoc('p2', {'displayName': 'Pat'})])),
      openGamesProvider.overrideWith((ref) => Stream.value(const <OpenGameDoc>[])),
      buddiesProvider.overrideWith((ref) => Stream.value(const <UserDoc>[])),
      invitesInProvider.overrideWith((ref) => Stream.value(const <InviteDoc>[])),
      invitesOutProvider.overrideWith((ref) => Stream.value(const <InviteDoc>[])),
      forSaleGearProvider.overrideWith((ref) => Stream.value(const <GearDoc>[])),
      courtsProvider.overrideWith((ref) => Stream.value([CourtDoc('c1', {'name': 'Court One', 'location': 'Sisattanak', 'lat': 17.97, 'lng': 102.63})])),
      restaurantsProvider.overrideWith((ref) => Stream.value([RestaurantDoc('r1', {'name': 'Grill House', 'location': 'Sisattanak'})])),
      reviewsProvider.overrideWith((ref) => Stream.value([RestaurantReviewDoc('r1_a', {'restaurantId': 'r1', 'stars': 4})])),
      myPrivateProvider.overrideWith((ref) => Stream.value(null)),
      publicGroupsProvider.overrideWith((ref) async => const <GroupDoc>[]),
      hereProvider.overrideWith((ref) async => null),
    ],
    // a nested scope holds the per-test overrides (a provider may not be overridden twice in one scope)
    child: ProviderScope(overrides: overrides, child: I18nScope(i18n: I18n.instance, child: MaterialApp(theme: AppTheme.light(), home: Scaffold(body: child)))),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  group('Public > Open sessions', () {
    testWidgets('empty list says so and offers to host one', (tester) async {
      await pump(tester, const PublicScreen());
      expect(find.text(t('noOpenGames')), findsOneWidget);
      expect(find.text('+ ${t('newPublicGame')}'), findsOneWidget);
    });

    testWidgets('a game card shows when, court, price, places left and a Join button', (tester) async {
      await pump(tester, const PublicScreen(), overrides: [
        openGamesProvider.overrideWith((ref) => Stream.value([game('g1', {})])),
      ]);
      expect(find.text('Court One'), findsOneWidget);
      expect(find.textContaining('18:00'), findsOneWidget);
      expect(find.textContaining('20,000'), findsOneWidget);
      expect(find.text(t('slotsLeft', {'n': 3}).toUpperCase()), findsOneWidget, reason: 'pills are upper case like the web');
      expect(find.text(t('joinGame')), findsOneWidget);
      expect(find.text('Hosty · ${t('hostWord')}'), findsOneWidget);
    });

    testWidgets('a full game offers the waitlist; I am in = Leave; I host = Edit', (tester) async {
      await pump(tester, const PublicScreen(), overrides: [
        openGamesProvider.overrideWith((ref) => Stream.value([
              game('g1', {'players': ['host', 'a', 'b', 'c'], 'status': 'full', 'waitlist': ['x']}),
              game('g2', {'players': ['host', 'me'], 'date': isoOf(future + 86400000)}),
              game('g3', {'hostId': 'me', 'players': ['me'], 'date': isoOf(future + 2 * 86400000)}),
            ])),
      ]);
      expect(find.text(t('joinWaitlist')), findsOneWidget);
      expect(find.textContaining(t('waitlistN', {'n': 1}).toUpperCase()), findsOneWidget);
      expect(find.text(t('leaveGame')), findsOneWidget);
      expect(find.text(t('youreIn').toUpperCase()), findsNWidgets(2), reason: 'g2 I joined, g3 I host (host plays)');
      expect(find.text(t('edit')), findsOneWidget);
    });

    testWidgets('a game 2 days from now is listed once the closing time has not passed; a closed one disables Join', (tester) async {
      await pump(tester, const PublicScreen(), overrides: [
        openGamesProvider.overrideWith((ref) => Stream.value([game('g1', {'closesAt': DateTime.now().millisecondsSinceEpoch - 1000})])),
      ]);
      final b = tester.widget<GsButton>(find.widgetWithText(GsButton, t('joinGame')));
      expect(b.onPressed, isNull);
      expect(find.text(t('joinClosed')), findsOneWidget);
    });

    testWidgets('another city is hidden until I pick All', (tester) async {
      await pump(tester, const PublicScreen(), overrides: [
        openGamesProvider.overrideWith((ref) => Stream.value([game('g1', {'city': 'Luang Prabang', 'courtName': 'LP Court'})])),
      ]);
      expect(find.text('LP Court'), findsNothing);
    });
  });

  group('calendar strip', () {
    testWidgets('shows a week with counts and reports the picked day', (tester) async {
      String? picked;
      await pump(tester, CalendarStrip(month: '2026-12', anchor: '2026-12-09', expanded: false, counts: const {'2026-12-10': 3}, selected: '', onPick: (d) => picked = d, onNav: (_) {}, onToggle: () {}));
      await tester.tap(find.text('10'));
      expect(picked, '2026-12-10');
      expect(find.text('6'), findsOneWidget, reason: 'Sunday 6 Dec starts the week (like the web calendar)');
      expect(find.text('12'), findsOneWidget);
      expect(find.text('13'), findsNothing);
    });
    testWidgets('expanded shows the whole month in weeks', (tester) async {
      await pump(tester, CalendarStrip(month: '2026-12', anchor: '2026-12-09', expanded: true, counts: const {}, selected: '2026-12-09', onPick: (_) {}, onNav: (_) {}, onToggle: () {}));
      expect(find.text('31'), findsOneWidget);
      expect(find.text('1'), findsWidgets);
    });
    test('calendar state: pick toggles, nav moves a week or a month', () {
      const s = CalState();
      final c = s.init('2026-12-08');
      expect(c.pick('2026-12-10').sel, '2026-12-10');
      expect(c.pick('2026-12-10').pick('2026-12-10').sel, '');
      expect(c.nav(1, '2026-12-08').anchor, '2026-12-15');
      expect(c.toggle('2026-12-08').exp, isTrue);
      expect(c.toggle('2026-12-08').nav(1, '2026-12-08').month, '2027-01');
    });
  });

  group('Gear and story', () {
    testWidgets('my gear: items, main tag, sale line, add button; at 10 items no add', (tester) async {
      final items = [
        GearDoc('g1', {'uid': 'me', 'kind': 'racket', 'name': 'Astrox 99', 'main': true, 'forSale': true, 'salePrice': 900000, 'saleScope': 'public', 'saleCurrency': 'LAK'}),
        GearDoc('g2', {'uid': 'me', 'kind': 'shoes', 'name': 'Power Cushion', 'shoeSize': '42'}),
        GearDoc('g3', {'uid': 'me', 'kind': 'racket', 'name': 'Sold one', 'sold': true}),
      ];
      await pump(tester, const GearCard(uid: 'me', editable: true), overrides: [gearOfUserProvider('me').overrideWith((ref) => Stream.value(items))]);
      expect(find.textContaining('Astrox 99'), findsOneWidget);
      expect(find.textContaining(t('mainItem')), findsWidgets);
      expect(find.textContaining('900,000'), findsOneWidget);
      expect(find.textContaining('EU 42'), findsOneWidget);
      expect(find.text('Sold one'), findsNothing, reason: 'sold items are gone');
      expect(find.text('+ ${t('addGear')}'), findsOneWidget);
      final ten = [for (var i = 0; i < 10; i++) GearDoc('x$i', {'uid': 'me', 'kind': 'other', 'name': 'Bag $i'})];
      await pump(tester, const GearCard(uid: 'me', editable: true), overrides: [gearOfUserProvider('me').overrideWith((ref) => Stream.value(ten))]);
      expect(find.text('+ ${t('addGear')}'), findsNothing);
    });

    testWidgets("someone else's gear has no edit or add", (tester) async {
      await pump(tester, const GearCard(uid: 'host'), overrides: [gearOfUserProvider('host').overrideWith((ref) => Stream.value([GearDoc('g', {'uid': 'host', 'kind': 'racket', 'name': 'Victor'})]))]);
      expect(find.text('Victor'), findsOneWidget);
      expect(find.text('+ ${t('addGear')}'), findsNothing);
    });

    testWidgets('story: my card counts 0/5 with an add tile; 5 photos hide the add tile', (tester) async {
      await pump(tester, const StoryCard(uid: 'me', editable: true));
      expect(find.textContaining('0/5'), findsOneWidget);
      expect(find.text(t('addPhoto')), findsOneWidget);
      final five = [for (var i = 0; i < 5; i++) {'img': 'https://x/$i.jpg', 'at': i}];
      await pump(tester, const StoryCard(uid: 'me', editable: true), overrides: [usersByIdProvider.overrideWithValue({'me': UserDoc('me', {'displayName': 'Me', 'story': five})})]);
      expect(find.textContaining('5/5'), findsOneWidget);
      expect(find.text(t('addPhoto')), findsNothing);
    });

    testWidgets("story of another person is hidden when they chose 'only me'", (tester) async {
      final story = [{'img': 'https://x/1.jpg', 'at': 1}];
      await pump(tester, const StoryCard(uid: 'host'), overrides: [usersByIdProvider.overrideWithValue({'host': UserDoc('host', {'story': story, 'vis': {'story': 'me'}})})]);
      expect(find.text(t('storyTitle')), findsNothing);
      await pump(tester, const StoryCard(uid: 'host'), overrides: [usersByIdProvider.overrideWithValue({'host': UserDoc('host', {'story': story, 'vis': {'story': 'everyone'}})})]);
      expect(find.textContaining(t('storyTitle').toUpperCase()), findsOneWidget, reason: 'card titles are upper case like the web');
    });
  });

  group('Pickers', () {
    testWidgets('RestaurantPicker: empty shows the choose button, a value shows name and rating, clear reports empty', (tester) async {
      String? id = 'unset';
      await pump(tester, RestaurantPicker(onChanged: (i, n) => id = i));
      expect(find.text(t('chooseRestaurant')), findsOneWidget);
      await pump(tester, RestaurantPicker(value: 'r1', onChanged: (i, n) => id = i));
      expect(find.text('Grill House'), findsOneWidget);
      await tester.tap(find.byTooltip(t('removePin')));
      expect(id, '');
    });

    testWidgets('CourtPicker shows the chosen court and lists courts in a sheet', (tester) async {
      CourtDoc? got;
      await pump(tester, CourtPicker(directory: true, value: 'c1', onChanged: (c) => got = c));
      expect(find.text('Court One'), findsOneWidget);
      await tester.tap(find.text('Court One'));
      await tester.pumpAndSettle();
      expect(find.text('Sisattanak'), findsOneWidget);
      await tester.tap(find.text('Sisattanak'));
      await tester.pumpAndSettle();
      expect(got?.id, 'c1');
    });
  });

  group('Court form', () {
    testWidgets('the court form shows the "Courts are named" label with its 1,2,3 / A,B,C choice', (tester) async {
      await pump(tester, Builder(builder: (c) => GsButton(label: 'open', onPressed: () => showCourtForm(c, directoryOnly: true))));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text(t('courtLabelsLabel')), findsOneWidget);
      expect(find.text('A, B, C'), findsOneWidget);
    });
  });

  group('Health', () {
    testWidgets('overview with no workouts still shows the page, zones from my details', (tester) async {
      await pump(tester, const HealthScreen(), overrides: [
        myHealthProvider.overrideWithValue(const HealthProfile(weightKg: 70, restHr: 62)),
        myAgeProvider.overrideWithValue(35),
        myWorkoutsProvider.overrideWithValue(const <Workout>[]),
      ]);
      expect(find.text(t('healthTitle')), findsWidgets, reason: 'breadcrumb and page title');
      expect(find.text(t('healthEmpty')), findsOneWidget);
      expect(find.textContaining('147-160'), findsOneWidget, reason: 'my Z3');
    });

    testWidgets('overview lists a workout and a day total; no zones message without max heart rate', (tester) async {
      final now = DateTime.now();
      final date = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final m = HMatch(sessionId: 's1', minutes: 20, teamA: const ['me', 'x'], teamB: const ['y', 'z'], games: const [HGame(21, 15)], date: date);
      final ws = healthWorkouts(const HealthProfile(weightKg: 70), null, 'me', [m], [HSession(id: 's1', date: date, time: '18:00')]);
      await pump(tester, const HealthScreen(), overrides: [
        myHealthProvider.overrideWithValue(const HealthProfile(weightKg: 70)),
        myAgeProvider.overrideWithValue(null),
        myWorkoutsProvider.overrideWithValue(ws),
      ]);
      expect(find.text(t('healthBadminton')), findsOneWidget);
      expect(find.text('18:00'), findsOneWidget);
      expect(find.text(t('healthNoZones')), findsWidgets);
    });

    testWidgets('workout page shows duration, tiles and the games of the workout', (tester) async {
      final m = [
        HMatch(sessionId: 's1', minutes: 14, teamA: const ['me', 'x'], teamB: const ['y', 'z'], games: const [HGame(21, 15)], date: '2026-10-22'),
        HMatch(sessionId: 's1', minutes: 19, teamA: const ['y', 'z'], teamB: const ['me', 'x'], games: const [HGame(21, 19)], date: '2026-10-22'),
      ];
      final ws = healthWorkouts(const HealthProfile(weightKg: 70, restHr: 62), 35, 'me', m, const [HSession(id: 's1', date: '2026-10-22', time: '18:00')]);
      await pump(tester, const WorkoutScreen(sid: 's1'), overrides: [myWorkoutsProvider.overrideWithValue(ws)]);
      expect(find.text(t('healthWorkoutDetails').toUpperCase()), findsOneWidget);
      expect(find.text(t('healthGamesIn').toUpperCase()), findsOneWidget);
      expect(find.textContaining('21 - 15'), findsOneWidget);
      expect(find.textContaining('19 - 21'), findsOneWidget);
      await tester.tap(find.text(t('healthZonesTitle').toUpperCase()).first, warnIfMissed: false);
    });

    testWidgets('an unknown workout id says no workouts yet', (tester) async {
      await pump(tester, const WorkoutScreen(sid: 'zzz'), overrides: [myWorkoutsProvider.overrideWithValue(const <Workout>[])]);
      expect(find.text(t('healthNoWorkouts')), findsOneWidget);
    });
  });

  group('Reports inbox', () {
    testWidgets('members who are not admins see the admins-only note', (tester) async {
      await pump(tester, const ReportsScreen());
      expect(find.text(t('adminsOnly')), findsOneWidget);
    });
  });
}
