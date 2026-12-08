// Renders the places_social screens at 390 x 844 (dpr 2) in light (mint) and dark (navy) into goldens/ so they can be compared
// with the web v288 screenshots. Goldens are compared on macOS only (font rasterising differs per OS); elsewhere the test
// only checks that everything renders. Update: flutter test --update-goldens test/features/places_social/ui_goldens_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/places_social/logic/health_engine.dart';
import 'package:godsmash/features/places_social/places_social.dart';
import 'package:godsmash/features/places_social/providers.dart';
import 'package:godsmash/features/places_social/screens/public_screen.dart';
import 'package:godsmash/features/places_social/screens/game_create_screen.dart';
import 'package:godsmash/features/places_social/screens/health_screens.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, String> readJson(String name) =>
    (jsonDecode(File('assets/i18n/$name.json').readAsStringSync()) as Map<String, dynamic>).map((k, v) => MapEntry(k, v as String));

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

final int _soon = DateTime.now().add(const Duration(days: 2)).millisecondsSinceEpoch;
String _iso(int ms) => DateTime.fromMillisecondsSinceEpoch(ms).toIso8601String().substring(0, 10);

OpenGameDoc _game(String id, Map<String, dynamic> m) => OpenGameDoc(id, {
      'hostId': 'host',
      'title': 'Doubles',
      'date': _iso(_soon),
      'time': '18:00',
      'duration': 2,
      'courtId': 'c1',
      'courtName': 'Lao Badminton Hall',
      'slots': 4,
      'players': ['host', 'p2'],
      'waitlist': <String>[],
      'status': 'open',
      'city': 'Vientiane',
      'gameType': 'md',
      'mode': 'competition',
      'price': 20000,
      'currency': 'LAK',
      'note': 'Bring your own racket, shuttles provided.',
      ...m,
    });

Future<void> _snap(WidgetTester tester, String name, Widget child, {List<Override> overrides = const [], double height = 844, bool scaffold = true, bool volatile = false}) async {
  SharedPreferences.setMockInitialValues({'publicCity': 'Vientiane'});
  final prefs = await SharedPreferences.getInstance();
  I18n(en: {...readJson('en'), ...readJson('fl_en')}, la: {...readJson('la'), ...readJson('fl_la')}, lang: 'en').install();
  for (final dark in [false, true]) {
    final theme = GsTheme.build(dark ? AppPalettes.navy : AppPalettes.mint, dark: dark);
    await tester.binding.setSurfaceSize(Size(390, height));
    tester.view.devicePixelRatio = 2;
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        currentUidProvider.overrideWithValue('me'),
        isSuperAdminProvider.overrideWithValue(false),
        myMembershipsProvider.overrideWith((ref) => Stream.value(const <MemberDoc>[])),
        myGroupsProvider.overrideWith((ref) async => const <GroupDoc>[]),
        usersProvider.overrideWith((ref) => Stream.value([
              UserDoc('me', {'displayName': 'Me'}),
              UserDoc('host', {'displayName': 'Hosty'}),
              UserDoc('p2', {'displayName': 'Pat'})
            ])),
        openGamesProvider.overrideWith((ref) => Stream.value(const <OpenGameDoc>[])),
        buddiesProvider.overrideWith((ref) => Stream.value(const <UserDoc>[])),
        invitesInProvider.overrideWith((ref) => Stream.value(const <InviteDoc>[])),
        invitesOutProvider.overrideWith((ref) => Stream.value(const <InviteDoc>[])),
        forSaleGearProvider.overrideWith((ref) => Stream.value(const <GearDoc>[])),
        courtsProvider.overrideWith((ref) => Stream.value([
              CourtDoc('c1', {'name': 'Lao Badminton Hall', 'location': 'Vientiane'}),
              CourtDoc('c2', {'name': 'Sports Center', 'location': '', 'lat': 17.97, 'lng': 102.63}),
            ])),
        restaurantsProvider.overrideWith((ref) => Stream.value([RestaurantDoc('r1', {'name': 'Grill House', 'location': 'Sisattanak'})])),
        reviewsProvider.overrideWith((ref) => Stream.value([RestaurantReviewDoc('r1_a', {'restaurantId': 'r1', 'stars': 4})])),
        myPrivateProvider.overrideWith((ref) => Stream.value(null)),
        publicGroupsProvider.overrideWith((ref) async => const <GroupDoc>[]),
        hereProvider.overrideWith((ref) async => null),
      ],
      // a nested scope holds the per-test overrides (a provider may not be overridden twice in one scope)
      child: ProviderScope(
        overrides: overrides,
        child: I18nScope(
          i18n: I18n.instance,
          child: MaterialApp(debugShowCheckedModeBanner: false, theme: theme, home: scaffold ? Scaffold(body: child) : child),
        ),
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // screens that show today's date are only compared when the goldens are being updated
    if (Platform.isMacOS && (!volatile || autoUpdateGoldenFiles)) {
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/${name}_${dark ? 'dark' : 'light'}.png'));
    }
  }
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

void main() {
  setUpAll(() async {
    await _loadFonts();
    // flutter_map's tile cache asks path_provider for a directory: answer with the system temp folder
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (c) async => Directory.systemTemp.path);
  });

  group('community', () {
    testWidgets('open sessions empty', (t) => _snap(t, 'public_open_empty', const PublicScreen(), volatile: true));
    testWidgets('open sessions filled', (t) async {
      await _snap(t, 'public_open', const PublicScreen(), volatile: true, overrides: [
        openGamesProvider.overrideWith((ref) => Stream.value([_game('g1', {}), _game('g2', {'players': ['host', 'p2', 'me', 'x'], 'mode': 'fun'})])),
      ]);
    });
    testWidgets('open sessions mine', (t) async {
      await _snap(t, 'public_open_host', const PublicScreen(), volatile: true, overrides: [
        openGamesProvider.overrideWith((ref) => Stream.value([_game('g1', {'hostId': 'me', 'players': ['me'], 'dinner': true})])),
      ]);
    });
    testWidgets('buddies', (t) => _snap(t, 'public_buddies', const PublicScreen(initialTab: 'buddies'), volatile: true));
    testWidgets('market', (t) => _snap(t, 'public_market_empty', const PublicScreen(initialTab: 'market')));
    testWidgets('market filled', (t) async {
      await _snap(t, 'public_market', const PublicScreen(initialTab: 'market'), overrides: [
        forSaleGearProvider.overrideWith((ref) => Stream.value([
              GearDoc('g1', {'uid': 'host', 'kind': 'racket', 'name': 'Astrox 99', 'brand': 'Yonex', 'forSale': true, 'salePrice': 900000, 'saleScope': 'public', 'saleCurrency': 'LAK', 'saleCity': 'Vientiane', 'note': 'Barely used'}),
              GearDoc('g2', {'uid': 'me', 'kind': 'shoes', 'name': 'Power Cushion', 'forSale': true, 'salePrice': 500000, 'saleScope': 'public', 'saleCurrency': 'LAK'}),
            ])),
      ]);
    });
    testWidgets('groups', (t) async {
      await _snap(t, 'public_groups', const PublicScreen(initialTab: 'groups'), overrides: [
        publicGroupsProvider.overrideWith((ref) async => [GroupDoc('gr1', {'name': 'Vientiane Smashers', 'type': 'public', 'city': 'Vientiane', 'joinMode': 'open', 'description': 'Friendly doubles every Tuesday.', 'usualDays': ['2'], 'usualTime': '18:00', 'usualTimeTo': '20:00'})]),
      ]);
    });
    testWidgets('groups empty', (t) => _snap(t, 'public_groups_empty', const PublicScreen(initialTab: 'groups')));
    testWidgets('courts', (t) => _snap(t, 'public_courts', const PublicScreen(initialTab: 'courts')));
    testWidgets('restaurants', (t) => _snap(t, 'public_restaurants', const PublicScreen(initialTab: 'restaurants')));
  });

  group('forms and sheets', () {
    testWidgets('game create', (t) => _snap(t, 'game_create', const GameCreateScreen()));
    testWidgets('court picker', (t) async {
      await _snap(t, 'court_picker', Builder(builder: (c) => Center(child: CourtPicker(directory: true, value: 'c1', onChanged: (_) {}))));
    });
    testWidgets('restaurant picker', (t) async {
      await _snap(t, 'restaurant_picker', Builder(builder: (c) => Center(child: RestaurantPicker(value: 'r1', onChanged: (i, n) {}))));
    });
    testWidgets('gear and story', (t) async {
      await _snap(t, 'gear_story', ListView(padding: const EdgeInsets.all(16), children: const [GearCard(uid: 'me', editable: true), StoryCard(uid: 'me', editable: true)]), overrides: [
        gearOfUserProvider('me').overrideWith((ref) => Stream.value([
              GearDoc('g1', {'uid': 'me', 'kind': 'racket', 'name': 'Astrox 99', 'main': true, 'forSale': true, 'salePrice': 900000, 'saleScope': 'public', 'saleCurrency': 'LAK'}),
              GearDoc('g2', {'uid': 'me', 'kind': 'shoes', 'name': 'Power Cushion', 'shoeSize': '42'}),
            ])),
      ]);
    });
    testWidgets('config courts and shuttle', (t) async {
      await _snap(t, 'config_courts', ListView(padding: const EdgeInsets.all(16), children: const [CourtsTab(), ShuttleTab()]), overrides: [
        canProvider('editConfig').overrideWithValue(true),
        groupCourtListProvider.overrideWithValue([
          CourtDoc('c1', {'name': 'Lao Badminton Hall', 'location': 'Vientiane', 'price': 80000}),
          CourtDoc('c2', {'name': 'Sports Center', 'location': '', 'price': 60000}),
        ]),
      ]);
    });
    testWidgets('config restaurants', (t) async {
      await _snap(t, 'config_restaurants', ListView(padding: const EdgeInsets.all(16), children: const [RestaurantsTab()]), overrides: [canProvider('editConfig').overrideWithValue(true)]);
    });
    testWidgets('push tile', (t) async {
      await _snap(t, 'push_tile', ListView(padding: const EdgeInsets.all(16), children: const [PushSettingsTile()]), height: 200);
    });
    testWidgets('reports', (t) => _snap(t, 'reports', const ReportsScreen()));
  });

  group('health', () {
    HealthProfile hp() => const HealthProfile(weightKg: 70, restHr: 62);
    List<Workout> workouts() {
      final now = DateTime.now();
      final date = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final m = [
        HMatch(sessionId: 's1', minutes: 14, teamA: const ['me', 'x'], teamB: const ['y', 'z'], games: const [HGame(21, 15)], date: date),
        HMatch(sessionId: 's1', minutes: 19, teamA: const ['y', 'z'], teamB: const ['me', 'x'], games: const [HGame(21, 19)], date: date),
      ];
      return healthWorkouts(hp(), 35, 'me', m, [HSession(id: 's1', date: date, time: '18:00')]);
    }

    testWidgets('overview', (t) async {
      await _snap(t, 'health', const HealthScreen(), volatile: true, overrides: [myHealthProvider.overrideWithValue(hp()), myAgeProvider.overrideWithValue(35), myWorkoutsProvider.overrideWithValue(workouts())]);
    });
    testWidgets('overview empty', (t) async {
      await _snap(t, 'health_empty', const HealthScreen(), volatile: true, overrides: [myHealthProvider.overrideWithValue(const HealthProfile()), myAgeProvider.overrideWithValue(null), myWorkoutsProvider.overrideWithValue(const <Workout>[])]);
    });
    testWidgets('workout', (t) async {
      await _snap(t, 'workout', const WorkoutScreen(sid: 's1'), volatile: true, overrides: [myHealthProvider.overrideWithValue(hp()), myAgeProvider.overrideWithValue(35), myWorkoutsProvider.overrideWithValue(workouts())]);
    });
  });
}
