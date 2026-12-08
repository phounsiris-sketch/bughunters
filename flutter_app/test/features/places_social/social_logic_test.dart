import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/places_social/logic/buddy_logic.dart';
import 'package:godsmash/features/places_social/logic/market_logic.dart';
import 'package:godsmash/features/places_social/logic/public_rules.dart';

OpenGameDoc game(Map<String, dynamic> m) => OpenGameDoc('g1', {
      'hostId': 'host',
      'date': '2026-12-20',
      'time': '18:00',
      'duration': 2,
      'slots': 4,
      'players': ['host'],
      'waitlist': <String>[],
      'status': 'open',
      'city': 'Vientiane',
      ...m,
    });

void main() {
  const now = 1000000000000;

  group('public game rules', () {
    test('start time is Vientiane (UTC+7)', () {
      expect(gameStartMs('2026-12-20', '18:00'), DateTime.utc(2026, 12, 20, 11).millisecondsSinceEpoch);
      expect(gameStartMs('', '18:00'), 0);
    });
    test('confirmed = 4 players, or all places when fewer than 4', () {
      expect(gameConfirmed(game({'players': ['a', 'b', 'c']})), isFalse);
      expect(gameConfirmed(game({'players': ['a', 'b', 'c', 'd']})), isTrue);
      expect(gameConfirmed(game({'slots': 2, 'players': ['a', 'b']})), isTrue);
    });
    test('an unconfirmed game 24 h after posting is expired', () {
      final g = game({'createdAt': now - 25 * 3600000});
      expect(gameExpired(g, now), isTrue);
      expect(gameExpired(game({'createdAt': now - 23 * 3600000}), now), isFalse);
      expect(gameExpired(game({'createdAt': now - 25 * 3600000, 'players': ['a', 'b', 'c', 'd']}), now), isFalse);
      expect(gameExpired(game({'createdAt': now - 25 * 3600000, 'status': 'cancelled'}), now), isFalse);
    });
    test('join with a free place, key set is what the rules allow', () {
      final r = toggleJoin(game({}), 'me', now);
      expect(r.outcome, JoinOutcome.joined);
      expect(r.update['players'], ['host', 'me']);
      expect(r.update['status'], 'open');
      expect(r.update['log.me'], {'a': 'join', 'at': now});
      expect(r.update.keys.map((k) => k.split('.').first).toSet().difference({'players', 'waitlist', 'status', 'fullAt', 'log'}), isEmpty);
    });
    test('the last place makes it full and stamps fullAt once', () {
      final r = toggleJoin(game({'players': ['a', 'b', 'c']}), 'me', now);
      expect(r.update['status'], 'full');
      expect(r.update['fullAt'], now);
      final again = toggleJoin(game({'players': ['a', 'b', 'c', 'd'], 'status': 'full', 'waitlist': ['x']}), 'me', now);
      expect(again.outcome, JoinOutcome.joinedWaitlist);
      expect(again.update['waitlist'], ['x', 'me']);
      expect(again.update.containsKey('fullAt'), isFalse);
      expect(again.update['log.me'], {'a': 'wait', 'at': now});
    });
    test('leaving moves the first on the waitlist up', () {
      final r = toggleJoin(game({'players': ['a', 'b', 'c', 'me'], 'status': 'full', 'waitlist': ['w1', 'w2']}), 'me', now);
      expect(r.outcome, JoinOutcome.left);
      expect(r.update['players'], ['a', 'b', 'c', 'w1']);
      expect(r.update['waitlist'], ['w2']);
      expect(r.update['status'], 'full');
      expect(r.toastKey, 'leftGame');
    });
    test('leaving the waitlist only touches the waitlist; cancelled is refused', () {
      final r = toggleJoin(game({'players': ['a', 'b', 'c', 'd'], 'status': 'full', 'waitlist': ['me']}), 'me', now);
      expect(r.update['players'], ['a', 'b', 'c', 'd']);
      expect(r.update['waitlist'], isEmpty);
      expect(() => toggleJoin(game({'status': 'cancelled'}), 'me', now), throwsA(isA<GameClosed>()));
    });
    test('visible games: over ones and other cities hidden, my games kept, soonest first, blocked host hidden', () {
      final soon = game({'date': '2026-12-20', 'time': '18:00'});
      final later = OpenGameDoc('g2', {...soon.raw, 'date': '2026-12-22'});
      final past = OpenGameDoc('g3', {...soon.raw, 'date': '2020-01-01'});
      final other = OpenGameDoc('g4', {...soon.raw, 'city': 'Luang Prabang'});
      final mineOther = OpenGameDoc('g5', {...soon.raw, 'city': 'Luang Prabang', 'players': ['me']});
      final blocked = OpenGameDoc('g6', {...soon.raw, 'hostId': 'bad'});
      final n = DateTime.utc(2026, 12, 1).millisecondsSinceEpoch;
      final v = visibleGames([later, soon, past, other, mineOther, blocked], city: 'Vientiane', me: 'me', nowMs: n, isBlocked: (u) => u == 'bad');
      expect(v.map((g) => g.id), ['g1', 'g5', 'g2']);
      expect(visibleGames([other], city: 'all', me: 'me', nowMs: n).length, 1);
    });
    test('closesAt: one day after posting, never past the start', () {
      final start = gameStartMs('2026-12-20', '18:00');
      expect(defaultCloseAt('2026-12-20', '18:00', start - 3 * 3600000), start);
      expect(defaultCloseAt('2026-12-20', '18:00', start - 48 * 3600000), start - 24 * 3600000);
      expect(defaultCloseAt('2026-12-20', '18:00', 0), DateTime.utc(2026, 12, 19, 17).millisecondsSinceEpoch);
    });
    test('new game data has the web keys; weekly series', () {
      final d = newGameData(
          hostId: 'me', title: 't', date: '2026-12-20', time: '18:00', duration: 2, courtId: 'c', courtName: 'C', city: 'Vientiane', slots: 4,
          hostPlays: true, gameType: 'md', mode: 'fun', price: 20000, currency: 'LAK', dinner: false, note: ' hi ', nowMs: now);
      expect(d['players'], ['me']);
      expect(d['status'], 'open');
      expect(d['levelMin'], isNull);
      expect(d['note'], 'hi');
      expect(d.containsKey('photo'), isFalse);
      expect(seriesDates('2026-12-28', 3), ['2026-12-28', '2027-01-04', '2027-01-11']);
    });
  });

  group('buddies (tests/buddy-calendar.test.js)', () {
    // 2026-10-26 is a Monday (1), 2026-10-28 a Wednesday (3)
    final buddies = [
      UserDoc('u1', {'buddy': {'days': [1, 3], 'lookingFor': ['doubles']}}),
      UserDoc('u2', {'buddy': {'lookingFor': ['singles']}, 'about': {'daysFree': [3]}}),
      UserDoc('u3', {'buddy': <String, dynamic>{}, 'about': {'daysFree': [1]}}),
      UserDoc('me', {'buddy': {'days': [1]}}),
    ];
    bool canSee(UserDoc u) => u.id != 'u3';
    test('days set for buddies win, else visible profile days, hidden are not used', () {
      expect(buddyDays(buddies[0]), [1, 3]);
      expect(buddyDays(buddies[1]), [3]);
      expect(buddyDays(buddies[2], canSeeDaysFree: false), isEmpty);
    });
    test('free on Monday, not on Tuesday', () {
      expect(buddyFreeOn(buddies[0], '2026-10-26'), isTrue);
      expect(buddyFreeOn(buddies[0], '2026-10-27'), isFalse);
      expect(jsWeekday('2026-11-01'), 0);
    });
    test('matches: everyone but me; picked day; filters', () {
      expect(buddyMatches(buddies, me: 'me', city: 'all', canSeeDaysFree: canSee).length, 3);
      expect(buddyMatches(buddies, me: 'me', city: 'all', pickedDay: '2026-10-28', canSeeDaysFree: canSee).map((u) => u.id), ['u1', 'u2']);
      expect(buddyMatches(buddies, me: 'me', city: 'all', pickedDay: '2026-10-28', filter: const BuddyFilter(looking: 'singles'), canSeeDaysFree: canSee).map((u) => u.id), ['u2']);
      expect(buddyMatches(buddies, me: 'me', city: 'all', isBlockedPair: (u) => u.id == 'u1').length, 2);
    });
    test('city: a buddy without a city matches every city', () {
      final b = [UserDoc('a', {'buddy': {'city': 'Luang Prabang'}}), UserDoc('b', {'buddy': <String, dynamic>{}})];
      expect(buddyMatches(b, me: 'me', city: 'Vientiane').map((u) => u.id), ['b']);
    });
    test('free counts for the calendar', () {
      final c = buddyFreeCounts([buddies[0], buddies[1]], '2026-10-26', days: 7);
      expect(c['2026-10-26'], 1);
      expect(c['2026-10-28'], 2);
      expect(c.containsKey('2026-10-27'), isFalse);
    });
    test('invite dates repeat weekly and upcoming', () {
      final i = InviteDoc('i', {'date': '2026-10-26', 'repeatWeeks': 3});
      expect(inviteDates(i), ['2026-10-26', '2026-11-02', '2026-11-09']);
      expect(nextInviteDate(i, '2026-10-30'), '2026-11-02');
      expect(inviteUpcoming(i, '2026-11-10'), isFalse);
      expect(inviteUpcoming(InviteDoc('j', {'date': ''}), '2030-01-01'), isTrue);
    });
    test('who may invite', () {
      UserDoc p(String v) => UserDoc('x', {'buddy': {'whoCanInvite': v}});
      expect(canInvite(p('anyone'), inMyGroup: false, playedTogether: false), isTrue);
      expect(canInvite(p('groups'), inMyGroup: true, playedTogether: false), isTrue);
      expect(canInvite(p('groups'), inMyGroup: false, playedTogether: true), isFalse);
      expect(canInvite(p('played'), inMyGroup: false, playedTogether: true), isTrue);
    });
    test('invite message may not hold links or long numbers; invite data is pending only', () {
      expect(inviteMessageHasLink('call 0201234567'), isTrue);
      expect(inviteMessageHasLink('see www.x.com'), isTrue);
      expect(inviteMessageHasLink('good game?'), isFalse);
      final d = newInviteData(from: 'a', to: 'b', message: 'hi', nowMs: 1, date: '2026-12-20', time: '18:00', weeks: 4);
      expect(d['status'], 'pending');
      expect(d['repeatWeeks'], 4);
      expect(newInviteData(from: 'a', to: 'b', message: '', nowMs: 1, date: 'd', time: 't').containsKey('repeatWeeks'), isFalse);
    });
    test('buddy settings and report data', () {
      expect(buddySettings(on: false), {'on': false});
      final s = buddySettings(on: true, lookingFor: ['doubles'], city: 'Vientiane', timeFrom: '18:00', timeTo: '20:00', days: [3, 1]);
      expect(s['days'], [1, 3]);
      expect(s['times'], '18:00 - 20:00');
      final r = newReportData(from: 'a', about: 'b', reason: 'rude', details: ' x ', inGroup: false, groupId: 'g', nowMs: 5);
      expect(r['zone'], 'public');
      expect(r.containsKey('groupId'), isFalse);
      expect(newReportData(from: 'a', about: 'b', reason: 'rude', details: '', inGroup: true, groupId: 'g', nowMs: 5)['groupId'], 'g');
    });
  });

  group('market (tests/market-sort.test.js)', () {
    GearDoc mk(String name, num price) => GearDoc(name, {'name': name, 'salePrice': price, 'saleScope': 'public', 'sold': false, 'uid': 'u', 'kind': 'racket', 'forSale': true});
    final market = [mk('Yonex', 900), mk('Apacs', 0), mk('Victor', 300), mk('Li-Ning', 1500), mk('Babolat', 0)];
    String names(MarketFilter f) => marketItems(market, city: 'all', f: f).map((g) => g.name).join(',');
    test('default as listed; price both ways with no price last; A-Z', () {
      expect(names(const MarketFilter()), 'Yonex,Apacs,Victor,Li-Ning,Babolat');
      expect(names(const MarketFilter(sort: 'priceAsc')), 'Victor,Yonex,Li-Ning,Apacs,Babolat');
      expect(names(const MarketFilter(sort: 'priceDesc')), 'Li-Ning,Yonex,Victor,Apacs,Babolat');
      expect(names(const MarketFilter(sort: 'az')), 'Apacs,Babolat,Li-Ning,Victor,Yonex');
    });
    test('filters and sort work together; clear resets', () {
      expect(names(const MarketFilter(sort: 'priceAsc', min: '500')), 'Yonex,Li-Ning');
      expect(names(const MarketFilter(max: '1000')), 'Yonex,Victor');
      expect(names(const MarketFilter(q: 'yon')), 'Yonex');
      expect(const MarketFilter(sort: 'az').active, isTrue);
      expect(const MarketFilter().active, isFalse);
    });
    test('only public, unsold, city of the item, not blocked', () {
      final g = [
        GearDoc('a', {'name': 'a', 'saleScope': 'groups', 'uid': 'u'}),
        GearDoc('b', {'name': 'b', 'saleScope': 'public', 'sold': true, 'uid': 'u'}),
        GearDoc('c', {'name': 'c', 'saleScope': 'public', 'saleCity': 'Savannakhet', 'uid': 'u'}),
        GearDoc('d', {'name': 'd', 'saleScope': 'public', 'uid': 'bad'}),
        GearDoc('e', {'name': 'e', 'saleScope': 'public', 'uid': 'u'}),
      ];
      expect(marketItems(g, city: 'Vientiane', isBlocked: (u) => u == 'bad').map((x) => x.name), ['e']);
      expect(marketItems(g, city: 'Savannakhet').map((x) => x.name), ['c', 'd', 'e']);
    });
    test('gear order, listing limit, gear data keys', () {
      final l = sortGear([
        GearDoc('1', {'kind': 'other', 'name': 'bag'}),
        GearDoc('2', {'kind': 'shoes', 'name': 's'}),
        GearDoc('3', {'kind': 'racket', 'name': 'b'}),
        GearDoc('4', {'kind': 'racket', 'name': 'z', 'main': true}),
      ]);
      expect(l.map((g) => g.id), ['4', '3', '2', '1']);
      final three = [for (var i = 0; i < 3; i++) GearDoc('$i', {'forSale': true})];
      expect(canListMore(three), isFalse);
      expect(canListMore(three, editingId: '1'), isTrue);
      expect(canListMore(three, wasForSale: true), isTrue);
      final d = gearData(uid: 'u', kind: 'shoes', name: 'n', main: true, forSale: true, salePrice: 100, saleScope: 'public', saleCurrency: 'LAK', nowMs: 7, weight: '3U', shoeSize: 42);
      expect(d['weight'], isNull);
      expect(d['shoeSize'], 42);
      expect(d['listedAt'], 7);
      expect(d['sold'], isFalse);
      final off = gearData(uid: 'u', kind: 'racket', name: 'n', main: false, forSale: false, saleScope: 'public', saleCurrency: 'LAK', nowMs: 7);
      expect(off['saleScope'], 'groups');
      expect(off.containsKey('listedAt'), isFalse);
      expect(parseMoney('1,500 ₭'), 1500);
    });
  });
}
