import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/models/core_models.dart';

/// Every doc model: one realistic map (field names as the web writes them) must
///  - read through the typed getters,
///  - come back from toMap() EXACTLY as it went in (unknown fields included: the web keeps adding fields and the
///    rules use strict hasOnly lists, so a model must never add or drop a key),
///  - be a copy (changing the returned map does not change the model).
void main() {
  void roundTrip(GsDoc d, Map<String, dynamic> input) {
    expect(d.toMap(), equals(input), reason: '${d.runtimeType} toMap equals the input');
    expect(d.toMap().keys.toSet(), equals(input.keys.toSet()), reason: 'no key added or dropped');
    final copy = d.toMap();
    copy['zzz'] = 1;
    expect(d.toMap().containsKey('zzz'), isFalse, reason: 'toMap is a copy');
    final merged = d.merged({'zzz': 2});
    expect(merged['zzz'], 2);
    expect(d.toMap().containsKey('zzz'), isFalse);
  }

  // an unknown future field must survive
  Map<String, dynamic> withFuture(Map<String, dynamic> m) => {...m, 'futureField': {'a': [1, 2], 'b': 'x'}};

  test('UserDoc', () {
    final m = withFuture({
      'displayName': 'Souk Phommachanh',
      'email': 'souk@example.com',
      'phone': '+85620 5555 1234',
      'avatarUrl': 'img:Ab12Cd',
      'frame': 'gold',
      'createdAt': 1764000000000,
      'about': {'gender': 'm', 'selfLevel': 'S', 'hand': 'right', 'position': 'back', 'homeCourtId': 'c1', 'daysFree': ['1', '3'], 'timeFrom': '18:00', 'timeTo': '21:00', 'birthYear': 1990},
      'vis': {'phone': 'groups', 'about': 'everyone'},
      'buddy': {'on': true, 'lookingFor': ['md'], 'city': 'Vientiane'},
      'blocked': ['bad1'],
    });
    final d = UserDoc.fromMap('u1', m);
    roundTrip(d, m);
    expect(d.name, 'Souk Phommachanh');
    expect(d.avatarUrl, 'img:Ab12Cd');
    expect(d.frame, 'gold');
    expect(d.selfLevel, Level.s);
    expect(d.daysFree, ['1', '3']);
    expect(d.buddyOn, isTrue);
    expect(d.blocked, ['bad1']);
    expect(d.manual, isFalse);
    expect(d.createdAtMs, 1764000000000);
    // a manual player and the email-prefix name
    final manual = UserDoc.fromMap('m1', {'displayName': '', 'email': 'kone@x.la', 'manual': true, 'groupId': 'main', 'createdBy': 'u1'});
    expect(manual.manual, isTrue);
    expect(manual.name, 'kone');
    expect(manual.groupId, 'main');
  });

  test('UserPrivateDoc keeps health and mine key lists', () {
    final m = withFuture({
      'dob': '1990-05-04',
      'relationship': 'single',
      'mine': {'phone': '020 55', 'firstName': 'Souk', 'lastName': 'P', 'about': {'gender': 'm', 'daysFree': ['2']}},
      'health': {'weightKg': 70.5, 'heightCm': 175, 'sex': 'm', 'restHr': 58, 'maxHr': 190, 'notes': 'knee', 'weeklyGoal': 3},
    });
    final d = UserPrivateDoc.fromMap('u1', m);
    roundTrip(d, m);
    expect(d.weightKg, 70.5);
    expect(d.heightCm, 175.0);
    expect(d.restHr, 58);
    expect(d.maxHr, 190);
    expect(d.weeklyGoal, 3);
    expect(d.sex, 'm');
    expect(d.mine['firstName'], 'Souk');
    expect(PrivateKeys.health, containsAll(d.health.keys));
    expect(PrivateKeys.mine, containsAll(d.mine.keys));
  });

  test('PushLogDoc and PushTokenDoc', () {
    final log = {'at': 1764000000000, 'title': 'Game tonight', 'body': '18:00 Court 3', 'kind': 'session', 'url': '#session=s1'};
    final dl = PushLogDoc.fromMap('l1', withFuture(log));
    roundTrip(dl, withFuture(log));
    expect(dl.atMs, 1764000000000);
    expect(dl.title, 'Game tonight');
    final tok = {'lang': 'la', 'updatedAt': 1764000000001, 'tokens': {'tok1': {'at': 1764000000000, 'ua': 'Mozilla'}}};
    final dt = PushTokenDoc.fromMap('u1', withFuture(tok));
    roundTrip(dt, withFuture(tok));
    expect(dt.tokens.keys, ['tok1']);
    expect(dt.lang, 'la');
  });

  test('ImageDoc and QrDoc', () {
    final img = {'data': 'data:image/jpeg;base64,/9j/4AAQ', 'kind': 'receipt', 'createdBy': 'u1', 'createdAt': 1764000000000};
    final di = ImageDoc.fromMap('Ab12Cd', withFuture(img));
    roundTrip(di, withFuture(img));
    expect(di.ref, 'img:Ab12Cd');
    expect(ImageDoc.isRef('img:x'), isTrue);
    expect(ImageDoc.idOf('img:x'), 'x');
    expect(ImageDoc.idOf('https://a'), isNull);
    final qr = {'main': 'img:q1', 'bcel': 'img:q2', 'other': null};
    final dq = QrDoc.fromMap('u1', withFuture(qr));
    roundTrip(dq, withFuture(qr));
    expect(dq.image('main'), 'img:q1');
    expect(dq.image('other'), isNull);
    expect(dq.types, containsAll(['main', 'bcel']));
  });

  test('AppSettingsDoc', () {
    final m = {'maxPoints': 30, 'minPlayers': 4, 'courtPrices': {'c1': 100000}};
    final d = AppSettingsDoc.fromMap('app', withFuture(m));
    roundTrip(d, withFuture(m));
    expect(d.maxPoints, 30);
    expect(d.courtPrices['c1'], 100000);
  });

  test('TrashDoc', () {
    final m = withFuture({
      'kind': 'session',
      'collection': 'sessions',
      'docId': 's1',
      'label': 'Mon 7 Dec',
      'groupId': 'main',
      'deletedBy': 'u1',
      'deletedAt': 1764000000000,
      'data': {'groupId': 'main', 'date': '2026-12-07', 'players': ['u1']},
    });
    final d = TrashDoc.fromMap('t1', m);
    roundTrip(d, m);
    expect(d.collection, 'sessions');
    expect(d.data!['date'], '2026-12-07');
    expect(d.field, isNull);
    // 30 day purge: deleted 10 days ago -> 20 days left
    final now = DateTime.fromMillisecondsSinceEpoch(1764000000000 + 10 * 86400000);
    expect(d.daysLeft(now), 20);
    final f = TrashDoc.fromMap('t2', {'kind': 'qr', 'collection': 'qrcodes', 'docId': 'u1', 'field': 'main', 'value': 'img:q', 'deletedBy': 'u1', 'deletedAt': 1});
    expect(f.field, 'main');
    expect(f.value, 'img:q');
    expect(f.data, isNull);
  });

  test('GearDoc', () {
    final m = withFuture({
      'uid': 'u1', 'kind': 'racket', 'name': 'Astrox 99', 'brand': 'Yonex', 'photo': 'img:g1', 'main': true,
      'weight': '4U', 'string': 'BG80', 'tension': '26', 'note': 'main racket', 'forSale': true, 'salePrice': 1800000, 'saleCurrency': 'LAK', 'saleScope': 'group', 'sold': false,
    });
    final d = GearDoc.fromMap('g1', m);
    roundTrip(d, m);
    expect(d.kind, 'racket');
    expect(d.forSale, isTrue);
    expect(d.salePrice, 1800000.0);
    expect(d.saleScope, 'group');
    expect(GearDoc.fromMap('g2', {'uid': 'u1'}).kind, 'other');
  });

  test('GroupDoc and GroupSecretDoc', () {
    final m = withFuture({
      'name': 'Godsmash', 'type': 'public', 'joinMode': 'ask', 'city': 'Pakse', 'currency': 'LAK', 'lang': 'la', 'minPlayers': 4, 'maxPoints': 31,
      'description': 'Tuesday and Thursday', 'usualDays': ['2', '4'], 'usualTime': '18:00', 'usualTimeTo': '20:00',
      'courtPrices': {'c1': 100000}, 'defaultCourtPayer': 'u1', 'defaultShuttlePayer': 'u2', 'ownerId': 'u1', 'createdAt': 1764000000000, 'logo': 'img:l1', 'adminOnlyInvite': true,
    });
    final d = GroupDoc.fromMap('main', m);
    roundTrip(d, m);
    expect(d.isPublic, isTrue);
    expect(d.joinMode, 'ask');
    expect(d.city, 'Champasak', reason: 'alias Pakse -> Champasak');
    expect(d.currency, Currency.lak);
    expect(d.maxPoints, 31);
    expect(d.usualDays, ['2', '4']);
    expect(d.logo, 'img:l1');
    expect(d.adminOnlyInvite, isTrue);
    final s = GroupSecretDoc.fromMap('main', {'inviteCode': 'ABCD12'});
    roundTrip(s, {'inviteCode': 'ABCD12'});
    expect(s.inviteCode, 'ABCD12');
  });

  test('MemberDoc', () {
    final m = withFuture({
      'gid': 'main', 'uid': 'u2', 'role': 'admin', 'perms': {'createPoll': true, 'editBill': false}, 'status': 'active', 'joinedAt': 1764000000000,
      'nick': 'Jo', 'level': 'B', 'message': 'hi', 'lastSeen': 1764000001000,
    });
    final d = MemberDoc.fromMap(MemberDoc.idFor('main', 'u2'), m);
    roundTrip(d, m);
    expect(d.id, 'main_u2');
    expect(d.role, Role.admin);
    expect(d.isActive, isTrue);
    expect(d.level, Level.s, reason: 'legacy level B -> S');
    expect(d.can('editConfig'), isTrue, reason: 'admin can do everything');
    final plain = MemberDoc.fromMap('main_u3', {'gid': 'main', 'uid': 'u3', 'role': 'member', 'status': 'active', 'perms': {'createPoll': true}});
    expect(plain.can('createPoll'), isTrue);
    expect(plain.can('editBill'), isFalse);
  });

  test('HofDoc keeps exactly the keys the rules allow', () {
    final m = {
      'v': 1, 'sid': 's1', 'gid': 'main', 'date': '2026-12-06', 'n': 8,
      'champion': {'uids': ['u1', 'u2'], 'names': ['Ann', 'Bob']},
      'runnerUp': {'uids': ['u3', 'u4'], 'names': ['Cat', 'Dan']},
      'third': {'uids': ['u5', 'u6'], 'names': ['Eve', 'Fay']},
      'finalScore': '2-1', 'finalGames': [{'a': 21, 'b': 15}, {'a': 18, 'b': 21}, {'a': 21, 'b': 19}], 'outs': [{'p': 3, 'why': 'injury'}],
      'createdBy': 'u1', 'createdAt': 1764000000000,
    };
    final d = HofDoc.fromMap('s1', m);
    roundTrip(d, m);
    expect(PrivateKeys.hof, containsAll(m.keys));
    expect(HofDoc.uidsOf(d.champion), ['u1', 'u2']);
    expect(HofDoc.namesOf(d.third), ['Eve', 'Fay']);
    expect(d.finalGames.length, 3);
    expect(d.n, 8);
  });

  test('PollDoc', () {
    final m = withFuture({
      'groupId': 'main', 'createdBy': 'u1', 'status': 'draft', 'note': null, 'date': '2026-12-09', 'time': '18:00', 'duration': 2, 'courtId': 'c1', 'courtName': 'Court One',
      'answers': ['Yes', 'No', 'Maybe'], 'responses': {'u1': 0, 'u2': 1}, 'voteLog': {'u1': 'voted'}, 'mode': 'competition', 'gameType': 'md', 'minPlayers': 4,
      'closesAt': 1764100000000, 'sessionId': null, 'seriesId': 'sk3j9', 'createdAt': 1764000000000,
    });
    final d = PollDoc.fromMap('p1', m);
    roundTrip(d, m);
    expect(d.answers.length, 3);
    expect(d.responses['u2'], 1);
    expect(d.mode, GameMode.competition);
    expect(d.gameType, GameType.md);
    expect(d.closesAtMs, 1764100000000);
    expect(d.sessionId, isNull);
    expect(d.seriesId, 'sk3j9');
    expect(d.duration, 2.0);
  });

  test('SessionDoc with bill and tourney', () {
    final m = withFuture({
      'groupId': 'main', 'pollId': 'p1', 'date': '2026-12-09', 'time': '18:00', 'duration': 2, 'courtId': 'c1', 'courtName': 'Court One', 'courtLocation': 'Vientiane', 'pricePerHour': 100000,
      'status': '', 'players': ['u1', 'u2', 'u3', 'u4'], 'mode': 'competition', 'gameType': 'md', 'calculated': true, 'createdBy': 'u1', 'createdAt': 1764000000000,
      'courtCost': 200000, 'courtPayer': 'u1', 'shuttlecocks': [{'brand': 'RSL', 'qty': 2, 'price': 120000, 'cocksPerTube': 12, 'total': 240000}], 'shuttleTotal': 240000, 'shuttlePayer': 'u2',
      'otherCosts': [{'desc': 'water', 'amount': 20000, 'paidBy': 'u3', 'forUid': null}], 'otherTotal': 20000,
      'dinner': {'totalBill': 300000, 'paidBy': 'u1', 'diners': ['u1', 'u2'], 'restaurantId': 'r1'},
      'discount': {'type': 'percent', 'value': 10}, 'grandTotal': 760000, 'settled': {'u2__u1': true}, 'settledAt': 1764000009000, 'dinnerPoll': {'u1': 'yes'},
      'tourney': {'v': 1, 'fmt': 2, 'n': 4, 'q': 4, 'ids': ['u1', 'u2', 'u3', 'u4'], 'coin': [2, 0, 1, 3], 'games': [{'ph': 'rot', 'a': [0, 1], 'b': [2, 3], 'sa': 21, 'sb': 15}], 'po': [], 'drawn': false, 'semi': null, 'out': []},
    });
    final d = SessionDoc.fromMap('s1', m);
    roundTrip(d, m);
    expect(d.players.length, 4);
    expect(d.calculated, isTrue);
    expect(d.courtCost, 200000.0);
    expect(d.shuttlecocks.first['brand'], 'RSL');
    expect(d.otherCosts.first['forUid'], isNull);
    expect(d.dinner!['diners'], ['u1', 'u2']);
    expect(d.discount!['type'], 'percent');
    expect(d.settled['u2__u1'], true);
    expect(d.hasTournament, isTrue);
    expect(d.tourney!.n, 4);
    final empty = SessionDoc.fromMap('s2', {'groupId': 'main'});
    expect(empty.duration, 2.0, reason: 'web default 2 hours');
    expect(empty.tourney, isNull);
    expect(empty.dinner, isNull);
  });

  test('TourneyState keeps positions and unknown fields', () {
    final m = withFuture({
      'v': 1, 'fmt': 2, 'n': 6, 'q': 6, 'ids': ['a', 'b', 'c', 'd', 'e', 'f'], 'coin': [3, 1, 0, 2, 5, 4],
      'games': [
        {'ph': 'rot', 'a': [0, 1], 'b': [2, 3], 'sa': 21, 'sb': 12},
        {'ph': 'rot', 'a': [4, 5], 'b': [0, 2], 'sa': null, 'sb': null},
      ],
      'po': [
        {'ph': 'po', 'lab': 'F1', 'fin': true, 'a': [0, 1], 'b': [2, 3], 'pa': 0, 'pb': 1, 'sa': 21, 'sb': 18, 'subs': [{'from': 2, 'to': 4, 'why': 'injury', 'note': ''}]},
        {'ph': 'po', 'lab': 'T1', 'th': true, 'a': [4, 5], 'b': [1, 3], 'pa': 2, 'pb': 3, 'sa': null, 'sb': null, 'wo': true, 'woHurt': 4},
      ],
      'drawn': true, 'semi': [0, 3, 1, 2], 'out': [{'p': 3, 'why': 'left', 'note': ''}], 'hurt': [{'i': 4, 'why': 'injury', 'note': 'ankle'}], 'swaps': [{'i': 1, 'from': 'b', 'to': 'x', 'at': 4}],
    });
    final t = TourneyState.fromMap(m);
    expect(t.toMap(), equals(m));
    expect(t.fmt, 2);
    expect(t.n, 6);
    expect(t.ids.length, 6);
    expect(t.coin, [3, 1, 0, 2, 5, 4]);
    expect(t.semi, [0, 3, 1, 2]);
    expect(t.games.length, 2);
    expect(t.games[0].done, isTrue);
    expect(t.games[1].done, isFalse);
    expect(t.games[0].a, [0, 1]);
    expect(t.po[0].fin, isTrue);
    expect(t.po[0].subs.first['to'], 4);
    expect(t.po[1].th, isTrue);
    expect(t.po[1].wo, isTrue);
    expect(t.po[1].woHurt, 4);
    expect(t.out.first['p'], 3);
    expect(t.hurt.first['note'], 'ankle');
    expect(t.swaps.first['at'], 4);
    expect(TourneyState.fromMap({'v': 1, 'n': 4}).fmt, 1, reason: 'no fmt = legacy format 1');
  });

  test('MatchDoc', () {
    final m = withFuture({
      'groupId': 'main', 'sessionId': 's1', 'date': '2026-12-09', 'type': 'md', 'teamA': ['u1', 'u2'], 'teamB': ['u3', 'u4'], 'games': [{'a': 21, 'b': 15}, {'a': null, 'b': null}],
      'minutes': 22, 'startAt': 1764000000000, 'endAt': 1764001320000, 'court': null, 'shuttles': 0, 'mode': 'competition', 'createdBy': 'u1', 'createdAt': 1764001400000,
      'confirmed': false, 'live': true, 'changes': [{'out': 'u2', 'in': 'u5'}],
    });
    final d = MatchDoc.fromMap(MatchDoc.liveId('s1', 'g7', 0), m);
    roundTrip(d, m);
    expect(d.id, 's1_g7_0');
    expect(d.type, GameType.md);
    expect(d.games.length, 2);
    expect(d.games.first.a, 21);
    expect(d.games.last.a, isNull);
    expect(d.minutes, 22);
    expect(d.live, isTrue);
    expect(d.confirmed, isFalse);
    expect(d.createdAtMs, 1764001400000);
    expect(d.changes.length, 1);
  });

  test('LiveBoardDoc (session board)', () {
    final m = withFuture({
      'hostId': 'u1', 'dev': 'd-abc', 'groupId': 'main', 'sid': 's1', 'type': 'md', 'a': ['u1', 'u2'], 'b': ['u3', 'u4'], 'test': false, 'swap': false, 'bo': 3,
      'sw': {'A': 1, 'B': 0}, 'gl': [{'a': 21, 'b': 18}], 'sa': 5, 'sb': 3, 'serve': 'A', 'over': null, 'saved': 0, 'theme': 2, 'tc': ['#fff'], 'startedAt': 1764000000000,
      'updatedAt': 1764000100000, 'hb': 1764000100000, 'phase': 'count', 'scorer': {'uid': 'u1', 'dev': 'd-abc', 'name': 'Ann'}, 'hist': ['A', 'B', 'A'], 'firstAt': 1764000000000,
      'tour': null, 'gid': 'g7', 'hbAt': DateTime.fromMillisecondsSinceEpoch(1764000100000), 'changes': [], 'tkFrom': '',
    });
    final d = LiveBoardDoc.fromMap(LiveBoardDoc.boardId('s1'), m);
    expect(d.id, 's_s1');
    expect(d.toMap().keys.toSet(), m.keys.toSet());
    expect(d.hostId, 'u1');
    expect(d.sid, 's1');
    expect(d.bo, 3);
    expect(d.sa, 5);
    expect(d.serve, 'A');
    expect(d.sw['A'], 1);
    expect(d.scorerUid, 'u1');
    expect(d.scorerDev, 'd-abc');
    expect(d.hist.length, 3);
    expect(d.hbAtMs, 1764000100000, reason: 'a server Timestamp (DateTime here) reads as epoch ms');
    expect(d.tour, isNull);
    expect(PrivateKeys.scorer, containsAll(d.scorer.keys));
    // dead board: no heartbeat for 10 minutes
    expect(d.isDead(DateTime.fromMillisecondsSinceEpoch(1764000100000 + 9 * 60000)), isFalse);
    expect(d.isDead(DateTime.fromMillisecondsSinceEpoch(1764000100000 + 11 * 60000)), isTrue);
  });

  test('CourtDoc (directory and group court)', () {
    final m = withFuture({
      'name': 'Court One', 'location': 'Vientiane, Sikhottabong', 'lat': 17.97, 'lng': 102.6, 'phone': '020 5555', 'courtsCount': 6, 'courtLabels': 'letter', 'hours': '06:00-23:00', 'aircon': true,
      'priceBands': [{'from': '18:00', 'to': '21:00', 'price': 150000}], 'createdBy': 'u1', 'createdAt': DateTime.fromMillisecondsSinceEpoch(1764000000000),
    });
    final d = CourtDoc.fromMap('c1', m);
    roundTrip(d, m);
    expect(d.lat, 17.97);
    expect(d.courtsCount, 6);
    expect(d.courtLabels, 'letter');
    expect(d.hours, '06:00-23:00');
    expect(CourtDoc('x', {}).courtLabels, 'number');
    expect(d.priceBands.first['price'], 150000);
    expect(d.isGroupCourt, isFalse);
    expect(d.createdAtMs, 1764000000000);
    expect(d.priceFor(groupCourtPrices: {'c1': 90000}), 90000.0);
    final g = CourtDoc.fromMap('main_c1', {'name': 'Court One', 'groupId': 'main', 'sourceId': 'c1', 'price': 80000});
    expect(g.isGroupCourt, isTrue);
    expect(g.priceFor(), 80000.0);
    expect(g.sourceId, 'c1');
  });

  test('ShuttlecockDoc', () {
    final m = withFuture({'groupId': 'main', 'brand': 'RSL', 'name': 'RSL Super 7', 'pricePerTube': 120000, 'cocksPerTube': 12});
    final d = ShuttlecockDoc.fromMap('k1', m);
    roundTrip(d, m);
    expect(d.name, 'RSL Super 7');
    expect(d.pricePerTube, 120000.0);
    expect(d.price, 120000.0);
    expect(ShuttlecockDoc('o', {'price': 5}).pricePerTube, 5.0); // an older doc
    expect(d.cocksPerTube, 12);
  });

  test('RestaurantDoc and RestaurantReviewDoc', () {
    final m = withFuture({'name': 'Pho House', 'location': 'Vientiane', 'lat': 17.9, 'lng': 102.6, 'photo': 'img:r1', 'createdBy': 'u1', 'createdAt': 1764000000000});
    final d = RestaurantDoc.fromMap('r1', m);
    roundTrip(d, m);
    expect(d.name, 'Pho House');
    expect(d.photo, 'img:r1');
    final rv = {'uid': 'u2', 'restaurantId': 'r1', 'sessionId': 's1', 'stars': 4, 'comment': 'good', 'createdAt': 1764000000000};
    final dr = RestaurantReviewDoc.fromMap(RestaurantReviewDoc.idFor('r1', 'u2'), withFuture(rv));
    roundTrip(dr, withFuture(rv));
    expect(dr.id, 'r1_u2');
    expect(dr.stars, 4);
  });

  test('OpenGameDoc', () {
    final m = withFuture({
      'hostId': 'u1', 'title': 'Friendly doubles', 'date': '2026-12-10', 'time': '19:00', 'duration': 2, 'courtId': 'c1', 'courtName': 'Court One', 'city': 'Vientiane', 'slots': 8,
      'players': ['u1', 'u2'], 'waitlist': ['u9'], 'gameType': 'xd', 'mode': 'fun', 'levelMin': 'N', 'levelMax': 'P', 'price': 30000, 'currency': 'LAK', 'dinner': false, 'note': 'bring water',
      'status': 'open', 'log': {'u2': 'joined'}, 'closesAt': 1764200000000, 'createdAt': 1764000000000, 'photo': 'img:o1', 'seriesId': 's9', 'fullAt': null,
    });
    final d = OpenGameDoc.fromMap('o1', m);
    roundTrip(d, m);
    expect(d.slots, 8);
    expect(d.players.length, 2);
    expect(d.waitlist, ['u9']);
    expect(d.gameType, GameType.xd);
    expect(d.levelMin, Level.n);
    expect(d.levelMax, Level.p);
    expect(d.isFull, isFalse);
    expect(d.status, 'open');
    expect(d.log['u2'], 'joined');
    expect(d.fullAtMs, isNull);
  });

  test('InviteDoc', () {
    final m = withFuture({'from': 'u1', 'to': 'u2', 'status': 'pending', 'message': 'join us', 'createdAt': 1764000000000, 'gameId': null, 'date': '2026-12-10', 'time': '19:00', 'courtId': 'c1', 'courtName': 'Court One', 'repeatWeeks': 4});
    final d = InviteDoc.fromMap('i1', m);
    roundTrip(d, m);
    expect(d.from, 'u1');
    expect(d.to, 'u2');
    expect(d.status, 'pending');
    expect(d.repeatWeeks, 4);
    expect(d.gameId, isNull);
    expect(d.respondedAtMs, isNull);
  });

  test('ReportDoc', () {
    final m = withFuture({'from': 'u1', 'about': 'u9', 'reason': 'noshow', 'details': 'did not come', 'zone': 'group', 'groupId': 'main', 'createdAt': 1764000000000});
    final d = ReportDoc.fromMap('rp1', m);
    roundTrip(d, m);
    expect(d.reason, 'noshow');
    expect(d.zone, 'group');
    expect(d.groupId, 'main');
  });

  test('enums parse the wire strings and the web defaults', () {
    expect(GameType.parse('singles'), GameType.singles);
    expect(GameType.parse('nope'), GameType.any);
    expect(GameMode.parse(null), GameMode.fun);
    expect(Role.parse('owner').isAdmin, isTrue);
    expect(Role.parse('x'), Role.member);
    expect(Level.parse('D'), Level.bg, reason: 'legacy D -> BG');
    expect(Level.parse('BA')!.short, 'B&A');
    expect(Level.parse('CL')!.short, 'C');
    expect(Level.parse('zzz'), isNull);
    expect(City.all.length, 19);
    expect(City.i18nKey('Vientiane Province'), 'city_VientianeProvince');
    expect(City.norm('Thakhek'), 'Khammouane');
    expect(Currency.parse('THB').roundTo, 1);
    expect(Currency.parse('LAK').roundTo, 1000);
    expect(Currency.parse(null), Currency.lak);
    expect(flexMillis({'seconds': 10, 'nanoseconds': 500000000}), 10500);
    expect(flexMillis('x'), isNull);
  });
}
