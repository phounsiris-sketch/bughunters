import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/places_social/logic/court_logic.dart';
import 'package:godsmash/features/places_social/logic/geo.dart';
import 'package:godsmash/features/places_social/logic/restaurant_logic.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('geo (js maps.js)', () {
    test('parseLatLng: google links, query, plain pair, junk', () {
      final a = parseLatLng('https://www.google.com/maps/place/X/@17.9757,102.6331,17z')!;
      expect([a.lat, a.lng], [17.9757, 102.6331]);
      final b = parseLatLng('https://maps.google.com/?q=17.97,102.63')!;
      expect([b.lat, b.lng], [17.97, 102.63]);
      final c = parseLatLng('...!3d17.5!4d102.5')!;
      expect([c.lat, c.lng], [17.5, 102.5]);
      final d = parseLatLng(' 17.97 , 102.63 ')!;
      expect(d.lng, 102.63);
      expect(parseLatLng('95, 200'), isNull);
      expect(parseLatLng('hello'), isNull);
      expect(parseLatLng(null), isNull);
    });
    test('distance, km text, links', () {
      expect(distanceKm(const LatLngPoint(17.975, 102.63), const LatLngPoint(17.975, 102.63)), 0);
      expect(distanceKm(const LatLngPoint(17.9757, 102.6331), const LatLngPoint(17.9757, 102.7331)), closeTo(10.57, 0.05));
      expect(fmtKm(0.42), '420 m');
      expect(fmtKm(3.456), '3.5 km');
      expect(fmtKm(12.6), '13 km');
      expect(mapsUrl(17.5, 102.25), 'https://www.google.com/maps/search/?api=1&query=17.500000,102.250000');
      expect(mapsDirUrl(1, 2), contains('destination=1.000000,2.000000'));
      expect(hasPin(1, null), isFalse);
      expect(hasPin(1, 2), isTrue);
    });
    test('geoSearch: nearest first, nameless dropped, bbox asked first (tests/geosearch.test.js)', () async {
      final calls = <String>[];
      final client = MockClient((r) async {
        calls.add(r.url.toString());
        if (r.url.host.contains('photon') && r.url.toString().contains('bbox')) {
          return http.Response(
              jsonEncode({
                'features': [
                  {'geometry': {'coordinates': [102.70, 17.98]}, 'properties': {'name': 'Far Grill', 'city': 'Vientiane'}},
                  {'geometry': {'coordinates': [102.631, 17.976]}, 'properties': {'name': 'Near Grill', 'street': 'Rue 1', 'city': 'Vientiane'}},
                  {'geometry': {'coordinates': [102.6, 17.9]}, 'properties': <String, dynamic>{}},
                ]
              }),
              200);
        }
        if (r.url.host.contains('photon')) return http.Response(jsonEncode({'features': []}), 200);
        return http.Response(jsonEncode([{'name': 'Fallback Cafe', 'display_name': 'Fallback Cafe, Vientiane, Laos', 'lat': '17.97', 'lon': '102.63'}]), 200);
      });
      final r = await geoSearch('grill', const LatLngPoint(17.975, 102.63), client: client);
      expect(r.length, 2);
      expect(r[0].name, 'Near Grill');
      expect(r[0].km!, lessThan(r[1].km!));
      expect(r[0].addr, 'Rue 1, Vientiane');
      expect(calls.first, contains('bbox='));
      final f = await geoSearch('cafe', null, client: client);
      expect(f.first.name, 'Fallback Cafe');
      expect(f.first.addr, 'Vientiane, Laos');
    });
  });

  group('restaurants (js restaurants.js)', () {
    RestaurantDoc r(String id, String name, {String loc = '', double? lat, double? lng, String by = 'me'}) =>
        RestaurantDoc(id, {'name': name, 'location': loc, 'lat': lat, 'lng': lng, 'createdBy': by});
    final list = [r('r1', 'Grill House', loc: 'Sisattanak', lat: 17.9, lng: 102.6), r('r2', 'Noodle Bar', loc: 'Chanthabury', by: 'other')];

    test('name normalising and filters', () {
      expect(normName('  Grill-House!! '), 'grill house');
      expect(normName('ຮ້ານ  ກິນ'), 'ຮ້ານ ກິນ');
      expect(filterRestaurants(list, 'chan').map((x) => x.id), ['r2']);
      expect(filterRestaurants(list, '').map((x) => x.id), ['r1', 'r2']);
    });
    test('validation: name, place, pin range, duplicates', () {
      RestValidation v(String n, {String loc = '', double? lat, double? lng, String? ex}) =>
          validateRestaurant(name: n, location: loc, lat: lat, lng: lng, existing: list, excludeId: ex);
      expect(v('A', loc: 'x').error, 'restNameInvalid');
      expect(v('x' * 61, loc: 'x').error, 'restNameInvalid');
      expect(v('Pizza', loc: 'y' * 121).error, 'restLocTooLong');
      expect(v('Pizza').error, 'restNeedPlace');
      expect(v('Pizza', lat: 95, lng: 10).error, 'restPinInvalid');
      expect(v('Pizza', loc: 'ok').error, isNull);
      expect(v('grill  house', loc: 'z').error, 'restDuplicate');
      expect(v('Grill House', lat: 17.9005, lng: 102.6005).dup!.id, 'r1');
      expect(v('Grill House', lat: 18.5, lng: 103.5).error, isNull, reason: 'same name far away is another place');
      expect(v('Grill House', loc: 'z', ex: 'r1').error, isNull, reason: 'editing itself');
      expect(v('Noodle Bar', lat: 17.0, lng: 102.0).error, 'restDuplicate', reason: 'existing without a pin always matches');
    });
    test('stars, review data, rights', () {
      final rs = [
        RestaurantReviewDoc('r1_a', {'restaurantId': 'r1', 'stars': 5}),
        RestaurantReviewDoc('r1_b', {'restaurantId': 'r1', 'stars': 4}),
        RestaurantReviewDoc('r2_a', {'restaurantId': 'r2', 'stars': 1}),
      ];
      final s = restaurantStats(rs, 'r1');
      expect([s.avg, s.n], [4.5, 2]);
      expect(restaurantStats(rs, 'none').n, 0);
      expect(starsText(4.5), '★★★★★');
      expect(starsText(0), '☆☆☆☆☆');
      expect(starsText(3.4), '★★★☆☆');
      final d = reviewData(restId: 'r1', uid: 'u', stars: 5, comment: 'c' * 250, sessionId: 's', gid: 'g', nowMs: 9);
      expect((d['comment'] as String).length, 200);
      expect(RestaurantReviewDoc.idFor('r1', 'u'), 'r1_u');
      expect(restCanManage(list[1], uid: 'me', editConfig: false, superAdmin: false), isFalse);
      expect(restCanManage(list[1], uid: 'me', editConfig: true, superAdmin: false), isTrue);
      expect(restCanDelete(list[1], uid: 'me', superAdmin: false), isFalse);
      expect(restCanDelete(list[0], uid: 'me', superAdmin: false), isTrue);
      expect(restCanDelete(list[1], uid: 'me', superAdmin: true), isTrue);
    });
    test('restaurant docs: new keeps the creator, edit keeps createdBy / createdAt', () {
      final n = newRestaurantData(name: '  A   B ', location: ' x ', uid: 'u', nowMs: 3);
      expect(n['name'], 'A B');
      expect(n.containsKey('photo'), isFalse);
      final old = RestaurantDoc('r', {'createdBy': 'orig', 'createdAt': 11, 'photo': 'img:p'});
      final e = editRestaurantData(old: old, name: 'N', location: '', uid: 'u', nowMs: 99);
      expect([e['createdBy'], e['createdAt'], e['photo'], e['updatedBy']], ['orig', 11, 'img:p', 'u']);
    });
  });

  group('courts (js settings.js)', () {
    test('bands: empty rows ignored, wrong rows refused, overlaps refused, sorted', () {
      expect(readBands([PriceBand()]), isEmpty);
      expect(readBands([PriceBand(from: '18:00', to: '21:00', price: 80000), PriceBand(from: '13:00', to: '18:00', price: 50000)]), [
        {'from': '13:00', 'to': '18:00', 'price': 50000},
        {'from': '18:00', 'to': '21:00', 'price': 80000},
      ]);
      expect(readBands([PriceBand(from: '18:00', to: '17:00', price: 1)]), isNull);
      expect(readBands([PriceBand(from: '18:00', price: 1)]), isNull);
      expect(readBands([PriceBand(from: '18:00', to: '19:00')]), isNull);
      expect(readBands([PriceBand(from: '13:00', to: '19:00', price: 1), PriceBand(from: '18:00', to: '20:00', price: 2)]), isNull);
      final bands = [
        {'from': '13:00', 'to': '18:00', 'price': 50000},
      ];
      expect(priceAt(80000, bands, '14:30'), 50000);
      expect(priceAt(80000, bands, '18:00'), 80000);
    });
    test('court numbers and labels, hours, copy ids', () {
      expect(courtNumbers(3, 'number'), ['1', '2', '3']);
      expect(courtNumbers(3, 'letter'), ['A', 'B', 'C']);
      expect(courtNumbers(99, 'number').length, 30);
      expect(courtNumbers(null, 'number'), isEmpty);
      expect(courtLabelsMode(CourtDoc('c', {'courtLabels': 'letter'})), 'letter');
      expect(courtLabelsMode(CourtDoc('c', {'courtLabels': <String>[]})), 'number');
      final h = parseHours(CourtDoc('c', {'hours': '06:00 – 22:00'}));
      expect([h.open, h.close], ['06:00', '22:00']);
      expect(parseHours(CourtDoc('c', {'hours': 'always'})).open, '');
      expect(fmtTimeRange('06:00', '22:00'), '06:00 – 22:00');
      expect(fmtTimeRange('', '22:00'), isNull);
      expect(timeRangeOk('10:00', '09:00'), isFalse);
      expect(timeRangeOk('', '09:00'), isTrue);
      expect(groupCourtId('main', 'c1'), 'main_c1');
    });
    test('directory picker hides courts the group already copied', () {
      final dir = [CourtDoc('a', {}), CourtDoc('b', {}), CourtDoc('c', {})];
      final mine = [CourtDoc('main_a', {'sourceId': 'a'}), CourtDoc('own', {})];
      expect(notCopiedCourts(dir, mine).map((c) => c.id), ['b', 'c']);
    });
    test('shuttle brand reads the web fields (pricePerTube)', () {
      final b = shuttleOf(ShuttlecockDoc('s', {'name': 'RSL', 'pricePerTube': 240000, 'cocksPerTube': 12}));
      expect([b.name, b.tube, b.cocks], ['RSL', 240000, 12]);
      expect(shuttleOf(ShuttlecockDoc('s', {'brand': 'Yonex'})).cocks, 12);
    });
    test('court fields carry bands only when given', () {
      expect(courtFields(name: ' C ').containsKey('priceBands'), isFalse);
      expect(courtFields(name: 'C', bands: []).containsKey('priceBands'), isTrue);
      expect(math.max(1, 1), 1);
      expect(Uint8List(0).length, 0);
    });
  });
}
