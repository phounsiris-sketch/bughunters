import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/bill/logic/perms.dart';
import 'package:godsmash/features/bill/logic/poll_logic.dart';

import 'helpers.dart';

void main() {
  setUpAll(installTestI18n);
  autoConfirmTests();

  group('normalizePoll', () {
    test('new shape', () {
      final np = normalizePoll(poll({'responses': {'a': 0, 'b': 1, 'c': 0}}));
      expect(np.uidsFor(0), ['a', 'c']);
      expect(np.uidsFor(1), ['b']);
      expect(np.answers, ['Join', 'Skip']);
    });
    test('old multi-option poll reads as Join / Skip of the confirmed option', () {
      final p = PollDoc('old', {
        'confirmedOption': 1,
        'options': [
          {'date': '2026-01-01'},
          {'date': '2026-02-02', 'time': '18:00', 'duration': 2, 'courtId': 'c1', 'courtName': 'AP'},
        ],
        'votes': {'0': ['z'], '1': ['a', 'b']},
      });
      final np = normalizePoll(p);
      expect(np.date, '2026-02-02');
      expect(np.courtName, 'AP');
      expect(np.uidsFor(0), ['a', 'b']);
      expect(np.answers, ['Join', 'Skip']);
    });
    test('legacy migration moves the poll to the current shape', () {
      final p = PollDoc('old', {
        'confirmedOption': 1,
        'options': [{}, {'date': '2026-02-02', 'time': '18:00', 'duration': 2, 'courtId': 'c1', 'courtName': 'AP'}],
        'votes': {'1': ['a']},
      });
      final m = legacyPollMigration(p);
      expect(m.fields['votes'], FieldOp.delete);
      expect(m.fields['answers'], ['Join', 'Skip']);
      expect(m.fields['date'], '2026-02-02');
      expect(m.responses, {'a': 0});
    });
  });

  group('voting deadline (Bangkok)', () {
    test('with a creation time: 24 h later, never past the start', () {
      final created = DateTime.utc(2026, 10, 5, 3).millisecondsSinceEpoch;
      final closes = defaultCloseAt('2026-10-10', '18:00', created);
      expect(closes, created + 24 * 3600000);
      // start is 18:00 Bangkok = 11:00 UTC on the 10th; created the same morning -> capped at the start
      final late = DateTime.utc(2026, 10, 10, 8).millisecondsSinceEpoch;
      expect(defaultCloseAt('2026-10-10', '18:00', late), DateTime.utc(2026, 10, 10, 11).millisecondsSinceEpoch);
    });
    test('without a creation time: midnight before the game day (Bangkok)', () {
      expect(defaultCloseAt('2026-10-10', '18:00', 0), DateTime.utc(2026, 10, 9, 17).millisecondsSinceEpoch);
    });
    test('no date: 0', () => expect(defaultCloseAt('', '18:00', 5), 0));
    test('closesAt of the doc wins; voting open only while draft/open and before it', () {
      final p = poll({'closesAt': 1000});
      expect(pollClosesAt(p), 1000);
      expect(pollVotingOpen(p, 999), isTrue);
      expect(pollVotingOpen(p, 1000), isFalse);
      expect(pollVotingOpen(poll({'closesAt': 1000, 'status': 'confirmed'}), 1), isFalse);
      expect(pollVotingOpen(poll({'closesAt': 1000, 'status': 'open'}), 1), isTrue);
    });
    test('archived: cancelled or the date has passed', () {
      expect(isPollArchived(poll({'status': 'cancelled'}), '2026-01-01'), isTrue);
      expect(isPollArchived(poll({}), '2026-10-11'), isTrue);
      expect(isPollArchived(poll({}), '2026-10-10'), isFalse);
    });
  });

  group('voting', () {
    test('tapping an answer sets it and logs it', () {
      final f = voteFields(poll({}), 'u', 0, 4, 500);
      expect(f.basic, {'responses.u': 0});
      expect(f.full['voteLog.u'], {'a': 0, 'at': 500, 'by': 'u'});
    });
    test('tapping my current answer clears it', () {
      final f = voteFields(poll({'responses': {'u': 1}}), 'u', 1, 4, 500);
      expect(f.basic['responses.u'], FieldOp.delete);
      expect((f.full['voteLog.u'] as Map)['a'], -1);
    });
    test('reachedAt is set the first time Join reaches the minimum, and only once', () {
      final p3 = poll({'minPlayers': 4, 'responses': {'a': 0, 'b': 0, 'c': 0}});
      expect(voteFields(p3, 'd', 0, 4, 777).full['reachedAt'], 777);
      expect(voteFields(poll({'minPlayers': 4, 'reachedAt': 5, 'responses': {'a': 0, 'b': 0, 'c': 0}}), 'd', 0, 4, 777).full.containsKey('reachedAt'), isFalse);
      expect(voteFields(poll({'minPlayers': 4, 'responses': {'a': 0}}), 'd', 0, 4, 777).full.containsKey('reachedAt'), isFalse);
    });
    test('pollVoteChanges: only rows the organiser changed', () {
      expect(pollVoteChanges({'a': 0, 'b': 1}, {'a': 0, 'b': 0, 'c': 1}), {'b': 0, 'c': 1});
      expect(pollVoteChanges({'a': 0}, {}), {'a': -1});
      expect(pollVoteChanges({'a': 0}, {'a': 0}), isEmpty);
    });
    test('proxyVoteFields writes answer, log and removes cleared answers', () {
      final u = proxyVoteFields(poll({'minPlayers': 2, 'responses': {'a': 0}}), {'a': -1, 'b': 0, 'c': 0}, 'org', 4, 9);
      expect(u['responses.a'], FieldOp.delete);
      expect(u['responses.b'], 0);
      expect(u['voteLog.b'], {'a': 0, 'at': 9, 'by': 'org'});
      expect(u['reachedAt'], 9);
    });
  });

  group('swap of a player (tests/session-swap.test.js, part 9)', () {
    const del = FieldOp.delete;
    test('the new player gets the answer, over an old one', () {
      final p = poll({
        'responses': {'mb': 0, 'a': 0, 'b': 1, 'n': 1},
        'voteLog': {'mb': {'a': 0, 'at': 111, 'by': 'mb'}},
        'responseFor': <String, dynamic>{},
      });
      final u = pollSwapFields(p, 'mb', 'n', 'org')!;
      expect(u['responses.n'], 0);
      expect(u['responses.mb'], del);
      expect(u['responseFor.n'], 'mb');
      expect((u['voteLog.n'] as Map)['at'], 111, reason: 'time kept so the order does not jump');
      expect((u['voteLog.n'] as Map)['for'], 'mb');
      expect(u['voteLog.mb'], del);
    });
    test('the number of Join answers stays', () {
      final p = poll({'responses': {'mb': 0, 'a': 0, 'b': 1, 'n': 1}});
      final u = pollSwapFields(p, 'mb', 'n', 'org')!;
      final after = {...normalizePoll(p).responses}
        ..['n'] = u['responses.n'] as int
        ..remove('mb');
      expect(after.values.where((v) => v == 0).length, 2);
    });
    test('the note keeps the first player; back to the first clears it', () {
      final p2 = poll({'responses': {'n': 0}, 'voteLog': <String, dynamic>{}, 'responseFor': {'n': 'mb'}});
      final u2 = pollSwapFields(p2, 'n', 'z', 'org')!;
      expect(u2['responseFor.z'], 'mb');
      expect(u2['responseFor.n'], del);
      expect(u2.containsKey('voteLog.z'), isFalse);
      final u3 = pollSwapFields(p2, 'n', 'mb', 'org')!;
      expect(u3['responseFor.mb'], del);
    });
    test('nothing to move', () {
      expect(pollSwapFields(poll({'responses': {'a': 0}}), 'mb', 'n', 'o'), isNull);
      expect(pollSwapFields(poll({'responses': {'mb': 0}}), 'mb', 'mb', 'o'), isNull);
    });
  });

  group('session follows an edited confirmed poll', () {
    test('only fields the session has and that changed; price only while unsettled', () {
      final s = ses({'calculated': false, 'courtId': 'c1', 'courtName': 'One', 'pricePerHour': 100000, 'courtLocation': 'x'});
      final court = CourtDoc('c2', {'name': 'Two', 'location': 'Town', 'groupId': 'g', 'price': 120000});
      final upd = {'date': '2026-10-01', 'time': '17:00', 'duration': 2, 'courtId': 'c2', 'courtName': 'Two'};
      final ch = pollSessionChanges(s, upd, court, (c) => c.price);
      expect(ch['courtId'], 'c2');
      expect(ch['courtName'], 'Two');
      expect(ch['pricePerHour'], 120000);
      expect(ch['courtLocation'], 'Town');
      expect(ch.containsKey('date'), isFalse);
      final settled = pollSessionChanges(ses({'calculated': true, 'courtId': 'c1', 'pricePerHour': 1}), upd, court, (c) => c.price);
      expect(settled.containsKey('pricePerHour'), isFalse);
    });
  });

  group('create (weekly series)', () {
    test('one poll, or a series with the same seriesId and later weeks closing the day before', () {
      final court = CourtDoc('c1', {'name': 'One'});
      final one = buildPollDocs(uid: 'u', date: '2026-10-10', time: '18:00', duration: 2, court: court, courtId: 'c1', answers: ['Join', 'Skip'], note: ' ', mode: 'competition', gameType: 'md', minPlayers: 4, repeat: 'none', repeatN: 4, nowMs: 1000);
      expect(one.length, 1);
      expect(one.first['note'], isNull);
      expect(one.first.containsKey('seriesId'), isFalse);
      final many = buildPollDocs(uid: 'u', date: '2026-10-10', time: '18:00', duration: 0, court: court, courtId: 'c1', answers: ['Join', 'Skip'], note: 'hi', mode: 'fun', gameType: 'xd', minPlayers: 4, repeat: 'weekly', repeatN: 3, nowMs: 1000000);
      expect(many.map((d) => d['date']), ['2026-10-10', '2026-10-17', '2026-10-24']);
      expect(many.map((d) => d['seriesId']).toSet().length, 1);
      expect(many[0]['duration'], 2);
      expect(many[1]['closesAt'], defaultCloseAt('2026-10-17', '18:00', 0));
      expect(many[0]['closesAt'], defaultCloseAt('2026-10-10', '18:00', 1000000));
      expect(repeatWeeks('weekly', 1), 2);
      expect(repeatWeeks('weekly', 99), 12);
      expect(repeatWeeks('none', 5), 1);
    });
  });

  group('permissions (tests/poll-manage, audit-v231)', () {
    Actor me(String uid, {Set<String> perms = const {}}) => Actor(uid: uid, can: perms.contains);
    test('owner of an item manages it, createPoll manages all', () {
      expect(me('a').canManagePoll(poll({'createdBy': 'a'})), isTrue);
      expect(me('b').canManagePoll(poll({'createdBy': 'a'})), isFalse);
      expect(me('b', perms: {'createPoll'}).canManagePoll(poll({'createdBy': 'a'})), isTrue);
      expect(me('b', perms: {'editSession'}).canDeleteSession(ses({'createdBy': 'a'})), isTrue);
      expect(me('b').canEditBill(ses({'createdBy': 'b'})), isTrue);
    });
    test('who may mark a payment as paid', () {
      final users = {'ghost': UserDoc('ghost', {'manual': true}), 'bob': UserDoc('bob', {})};
      final a = me('me');
      LedgerTransfer tr(String from, String to) => LedgerTransfer(from: from, to: to, amount: 1000, exact: 1000, items: const [], minus: const [], key: '${from}__$to');
      expect(a.canMarkTransfer(ses({'players': ['me', 'bob']}), tr('me', 'bob'), users), isTrue, reason: 'a player marks their own payment');
      expect(a.canMarkTransfer(ses({'players': ['bob', 'cy'], 'courtPayer': 'bob'}), tr('cy', 'bob'), users), isFalse);
      expect(a.canMarkTransfer(ses({'players': ['me', 'bob', 'cy']}), tr('bob', 'cy'), users), isFalse);
      expect(a.canMarkTransfer(ses({'players': ['me', 'bob', 'ghost']}), tr('ghost', 'bob'), users), isTrue, reason: 'manual player');
      expect(a.canMarkTransfer(ses({'players': ['bob'], 'courtPayer': 'me'}), tr('bob', 'me'), users), isTrue);
      expect(a.canMarkTransfer(ses({'players': ['bob'], 'createdBy': 'me'}), tr('bob', 'cy'), users), isTrue, reason: 'organiser');
      expect(me('me', perms: {'editBill'}).canMarkTransfer(ses({'players': ['bob']}), tr('bob', 'cy'), users), isTrue);
    });
  });
}

void autoConfirmTests() {
  group('auto confirm at the cut-off (js _autoConfirmPolls)', () {
    bool yes(PollDoc p) => true;
    final full = {'minPlayers': 2, 'closesAt': 1000, 'responses': {'a': 0, 'b': 0}};
    test('due: past the cut-off, enough Join, I run it', () {
      expect(pollsDueForAutoConfirm([poll(full)], nowMs: 2000, today: '2026-10-01', groupMin: 4, canManage: yes).length, 1);
    });
    test('not due: before the cut-off, too few, closed, already tried, not mine, date passed', () {
      List<PollDoc> due(PollDoc p, {int now = 2000, String today = '2026-10-01', bool Function(PollDoc)? can, Set<String> tried = const {}}) =>
          pollsDueForAutoConfirm([p], nowMs: now, today: today, groupMin: 4, canManage: can ?? yes, tried: tried);
      expect(due(poll(full), now: 999), isEmpty);
      expect(due(poll({...full, 'minPlayers': 3})), isEmpty);
      expect(due(poll({...full, 'status': 'confirmed'})), isEmpty);
      expect(due(poll(full), tried: {'p'}), isEmpty);
      expect(due(poll(full), can: (_) => false), isEmpty);
      expect(due(poll(full), today: '2026-10-11'), isEmpty);
    });
  });
}
