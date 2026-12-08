import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/rank_home/_contracts.dart';
import 'package:godsmash/features/rank_home/logic/home_logic.dart';
import 'package:godsmash/features/rank_home/logic/notifications.dart';
import 'package:godsmash/features/rank_home/logic/poll_util.dart';
import 'package:godsmash/features/rank_home/logic/stat_match.dart';

String tr(String k, [Map<String, Object?>? v]) => v == null || v.isEmpty ? k : '$k ${v.entries.map((e) => '${e.key}=${e.value}').join(',')}';
String nm(String u) => u.toUpperCase();

// 2026-10-18 10:00 Bangkok = 03:00 UTC
final int now = DateTime.utc(2026, 10, 18, 3).millisecondsSinceEpoch;

PollDoc poll(String id, Map<String, dynamic> m) => PollDoc.fromMap(id, {'date': '2026-10-20', 'time': '19:00', 'answers': ['Join', 'Skip'], 'status': 'open', 'createdBy': 'bo', 'courtName': 'A', 'createdAt': now - 3600000, ...m});

NotifInput input({List<PollDoc> polls = const [], List<SessionDoc> sessions = const [], List<InviteDoc> inv = const [], List<MemberDoc> members = const [], bool admin = false, NotifHidden hidden = const NotifHidden(), int? at}) =>
    NotifInput(me: 'me', nowMs: at ?? now, polls: polls, sessions: sessions, invitesIn: inv, members: members, isGroupAdmin: admin, groupName: 'G', nameOf: nm, t: tr, hidden: hidden);

void main() {
  group('computeNotifications (js notify.js)', () {
    test('new poll I have not answered; none when answered or archived', () {
      var ev = computeNotifications(input(polls: [poll('p1', {})]));
      expect(ev.single.id, 'poll_p1');
      expect(ev.single.cat, 'notif');
      expect(ev.single.route, '/polls');
      expect(computeNotifications(input(polls: [poll('p1', {'responses': {'me': 0}})])).where((e) => e.type == 'newPoll'), isEmpty);
      expect(computeNotifications(input(polls: [poll('p1', {'date': '2026-10-10', 'closesAt': now + 99999999})])), isEmpty);
      expect(computeNotifications(input(polls: [poll('p1', {'status': 'cancelled'})])), isEmpty);
    });

    test('vote log: others only, join/skip/cleared wording, newest first', () {
      final p = poll('p1', {
        'responses': {'me': 1, 'ton': 0},
        'voteLog': {
          'ton': {'a': 0, 'at': now - 5000},
          'al': {'a': 1, 'at': now - 4000},
          'me': {'a': 0, 'at': now - 3000},
          'cy': {'a': -1, 'at': now - 2000, 'by': 'me'},
          'jo': {'a': 0, 'at': now - 1000, 'by': 'bo'},
        }
      });
      final ev = computeNotifications(input(polls: [p]));
      final votes = ev.where((e) => e.id.startsWith('vote_')).toList();
      expect(votes.map((e) => e.id).toList(), ['vote_p1_jo_${now - 1000}', 'vote_p1_al_${now - 4000}', 'vote_p1_ton_${now - 5000}']);
      expect(votes.first.text, contains('nVotedFor'));
      expect(votes[1].text, contains('nVotedSkip answer=answerSkip'));
      expect(votes.last.text, endsWith('· ${fmtDateIso('2026-10-20')} · 1/4'));
    });

    test('closing reminder 3 h before, closed after, confirmed with session link', () {
      final close = now + 2 * 3600000;
      var ev = computeNotifications(input(polls: [poll('p1', {'closesAt': close})]));
      final r = ev.firstWhere((e) => e.type == 'closeSoon');
      expect(r.cat, 'remind');
      expect(r.time, close - 3 * 3600000);
      final closed = computeNotifications(input(polls: [poll('p1', {'closesAt': now - 1000, 'createdBy': 'me', 'responses': {'me': 0}})]));
      expect(closed.map((e) => e.type), contains('closed'));
      final conf = computeNotifications(input(polls: [poll('p1', {'status': 'confirmed', 'responses': {'me': 0}, 'sessionId': 's9', 'confirmedAt': now - 10})]));
      expect(conf.firstWhere((e) => e.type == 'confirmed').route, '/session/s9');
    });

    test('game starts within the hour; bill ready; paid to you; owe reminder at 9:00', () {
      final soon = SessionDoc.fromMap('s1', {'date': '2026-10-18', 'time': '10:30', 'courtName': 'Court A', 'players': ['me', 'ton']});
      expect(computeNotifications(input(sessions: [soon])).single.type, 'gameSoon');
      expect(computeNotifications(input(sessions: [soon], at: now - 3600000)), isEmpty);
      final billed = SessionDoc.fromMap('s2', {
        'date': '2026-10-17', 'calculated': true, 'players': ['me', 'ton'], 'courtCost': 100000, 'courtPayer': 'ton', 'billAt': now - 600000,
        'settled': <String, dynamic>{},
      });
      final ev = computeNotifications(input(sessions: [billed]));
      expect(ev.map((e) => e.type), containsAll(['billReady', 'payReminder']));
      final rem = ev.firstWhere((e) => e.type == 'payReminder');
      expect(rem.id, 'owe_ton_2026-10-18');
      expect(rem.time, now - 600000 > today9(now) ? now - 600000 : today9(now));
      expect(today9(now), DateTime.utc(2026, 10, 18, 2).millisecondsSinceEpoch);
      final paid = SessionDoc.fromMap('s3', {
        'date': '2026-10-17', 'calculated': true, 'players': ['me', 'ton'], 'courtCost': 100000, 'courtPayer': 'me', 'billAt': now - 600000,
        'settled': {'ton__me': true}, 'settledAt': {'ton__me': now - 500},
      });
      expect(computeNotifications(input(sessions: [paid])).map((e) => e.type), contains('paidToYou'));
    });

    test('invite and join request (admin only); hidden ids and clear-all', () {
      final inv = InviteDoc.fromMap('i1', {'from': 'ton', 'to': 'me', 'status': 'pending', 'date': '2026-10-21', 'createdAt': now - 1});
      final mem = MemberDoc.fromMap('g_x', {'gid': 'g', 'uid': 'x', 'status': 'pending', 'joinedAt': now - 2});
      expect(computeNotifications(input(inv: [inv], members: [mem])).map((e) => e.type), ['invite']);
      expect(computeNotifications(input(inv: [inv], members: [mem], admin: true)).map((e) => e.type), ['invite', 'joinRequest']);
      expect(computeNotifications(input(inv: [inv], hidden: const NotifHidden(ids: ['inv_i1']))), isEmpty);
      expect(computeNotifications(input(inv: [inv], hidden: NotifHidden(before: now))), isEmpty);
    });

    test('hidden state round trips and keeps 300 ids; unread, dot, badge text, time ago', () {
      var h = const NotifHidden();
      for (var i = 0; i < 305; i++) {
        h = h.withId('n$i');
      }
      expect(h.ids.length, 300);
      expect(h.ids.first, 'n5');
      final back = NotifHidden.parse(h.clearedAt(5).toJson());
      expect([back.ids.length, back.before], [0, 5]);
      expect(NotifHidden.parse('garbage').ids, isEmpty);
      final ev = [NotifEvent(id: 'a', cat: 'notif', type: 'x', time: 100, icon: '', text: '', route: ''), NotifEvent(id: 'b', cat: 'notif', type: 'x', time: 50, icon: '', text: '', route: '')];
      expect(unreadCount(ev, 60), 1);
      expect(bellDot(0, 'off', false), isTrue);
      expect(bellDot(0, 'on', true), isTrue);
      expect(bellDot(2, 'off', true), isFalse);
      expect(bellDot(0, 'on', false), isFalse);
      expect(badgeText(9), '9');
      expect(badgeText(10), '9+');
      expect(timeAgo(now - 30000, now, tr), 'justNow');
      expect(timeAgo(now - 5 * 60000, now, tr), '5 minAgo');
      expect(timeAgo(now - 3 * 3600000, now, tr), '3 hAgo');
      expect(timeAgo(now - 2 * 86400000, now, tr), '2 dAgo');
    });
  });

  group('home and games logic', () {
    test('sessionStep: vote, play, pay, done', () {
      expect(sessionStep(SessionDoc.fromMap('a', {'status': 'completed'})), 3);
      expect(sessionStep(SessionDoc.fromMap('a', {})), 1);
      final pay = SessionDoc.fromMap('a', {'calculated': true, 'players': ['me', 'ton'], 'courtCost': 100000, 'courtPayer': 'ton', 'settled': <String, dynamic>{}});
      expect(sessionStep(pay), 2);
      expect(myOweOn(pay, 'me'), 50000);
      expect(sessionStep(SessionDoc.fromMap('a', {...pay.raw, 'settled': {'me__ton': true}})), 3);
    });

    test('phase: soon, live, over, whole-day and live board', () {
      SessionDoc s(String time, {String status = '', double dur = 2}) => SessionDoc.fromMap('s', {'date': '2026-10-18', 'time': time, 'duration': dur, 'status': status});
      expect(sesPhase(s('09:00'), now, {}), 'live'); // 09:00-11:00 Bangkok, now = 10:00
      expect(sesPhase(s('11:00'), now, {}), 'soon');
      expect(sesPhase(s('07:00'), now, {}), 'over');
      expect(sesPhase(s('11:00', status: 'cancelled'), now, {}), 'over');
      expect(sesPhase(s('11:00'), now, {'s'}), 'live');
      expect(sesPhase(s(''), now, {}), 'soon');
    });

    test('next game: live first, then soonest; poll needs open voting; over sessions skipped', () {
      final live = SessionDoc.fromMap('live', {'date': '2026-10-18', 'time': '09:00', 'duration': 2});
      final later = SessionDoc.fromMap('later', {'date': '2026-10-19', 'time': '08:00'});
      final over = SessionDoc.fromMap('over', {'date': '2026-10-18', 'time': '06:00', 'duration': 1});
      final pl = poll('p', {'date': '2026-10-18', 'time': '20:00', 'closesAt': now + 1000});
      expect(homeNextGame([pl], [later, over, live], now, {})!.id, 'live');
      expect(homeNextGame([pl], [later, over], now, {})!.id, 'p');
      expect(homeNextGame([poll('p', {'closesAt': now - 1})], [over], now, {}), isNull);
    });

    test('games tab: upcoming = plan + play, past = pay + done, sorted', () {
      final a = SessionDoc.fromMap('a', {'date': '2026-10-20', 'time': '10:00'});
      final b = SessionDoc.fromMap('b', {'date': '2026-10-19', 'time': '10:00'});
      final done = SessionDoc.fromMap('d', {'date': '2026-10-01', 'status': 'completed'});
      final cancelled = SessionDoc.fromMap('c', {'date': '2026-10-19', 'status': 'cancelled'});
      final items = gameItems([poll('p', {'date': '2026-10-25'})], [a, b, done, cancelled], now);
      expect(gamesShown(items, 'upcoming').map((x) => x.id).toList(), ['b', 'a', 'p']);
      expect(gamesShown(items, 'past').map((x) => x.id).toList(), ['d']);
      expect(gamesShown(items, 'all').length, 4);
    });

    test('live board active only with a fresh heartbeat and teams', () {
      LiveBoardDoc b(Map<String, dynamic> m) => LiveBoardDoc.fromMap('s_x', {'a': ['me'], 'b': ['ton'], ...m});
      expect(liveBoardActive(b({'hbAt': now - 1000}), now), isTrue);
      expect(liveBoardActive(b({'hbAt': now - 100000}), now), isFalse);
      expect(liveBoardActive(b({'hbAt': now - 1000, 'phase': 'setup'}), now), isFalse);
      expect(liveBoardActive(b({'hbAt': now - 1000, 'a': <String>[]}), now), isFalse);
    });

    test('moments: games, bills, payments and joins of the last 7 days, newest first', () {
      final m = StatMatch.fromMap({'id': 'g1', 'date': '2026-10-17', 'teamA': ['me', 'ton'], 'teamB': ['al', 'bo'], 'games': [{'a': 21, 'b': 10}], 'createdAt': now - 1000});
      final old = StatMatch.fromMap({'id': 'g0', 'date': '2026-10-01', 'teamA': ['me'], 'teamB': ['al'], 'games': [{'a': 21, 'b': 10}], 'createdAt': now - 9 * 86400000});
      final p = poll('p', {'voteLog': {'ton': {'a': 0, 'at': now - 500}}});
      final ev = homeMoments(nowMs: now, matches: [m, old], sessions: const [], polls: [p], nameOf: nm, t: tr);
      expect(ev.map((e) => e.kind).toList(), ['join', 'game', 'poll']);
      expect(ev[1].text, 'momGame w=ME & TON,l=AL & BO,score=21–10');
      expect(agoText(now - 30000, now, tr), 'momNow');
      expect(agoText(now - 90 * 60000, now, tr), 'momHour n=1');
      expect(elapsedText(125 * 60000, tr), '2hShort 05');
    });

    test('slide helper loops back to the first card', () {
      expect(homeNextSlide([0, 300, 600], false), (from: 0, to: 1, delta: 300.0));
      expect(homeNextSlide([-300, 0, 300], false), (from: 1, to: 2, delta: 300.0));
      expect(homeNextSlide([-600, -300, 0], true)!.to, 0);
      expect(homeNextSlide([0], false), isNull);
    });

    test('poll helpers: default close time, fmtTimeLeft, legacy polls', () {
      expect(defaultCloseAt('2026-10-20', '19:00', 0), DateTime.utc(2026, 10, 19, 17).millisecondsSinceEpoch);
      final c = DateTime.utc(2026, 10, 18).millisecondsSinceEpoch;
      expect(defaultCloseAt('2026-10-20', '19:00', c), c + 86400000);
      expect(defaultCloseAt('2026-10-18', '00:30', c), DateTime.utc(2026, 10, 17, 17, 30).millisecondsSinceEpoch);
      expect(fmtTimeLeft(45 * 60000, (k) => k), '45 minShort');
      expect(fmtTimeLeft(150 * 60000, (k) => k), '2hShort 30 minShort');
      expect(fmtTimeLeft(10 * 3600000, (k) => k), '10hShort');
      expect(fmtTimeLeft(72 * 3600000, (k) => k), '3 daysWord');
      final legacy = PollDoc.fromMap('l', {'options': [{'date': '2026-10-02', 'time': '18:00'}], 'votes': {'0': ['me', 'ton']}});
      expect(NormPoll.of(legacy).uidsFor(0), ['me', 'ton']);
      expect(NormPoll.of(legacy).date, '2026-10-02');
    });
  });
}
