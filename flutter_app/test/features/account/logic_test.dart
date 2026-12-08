import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/account/logic/auth_logic.dart';
import 'package:godsmash/features/account/logic/group_logic.dart';
import 'package:godsmash/features/account/logic/lock_logic.dart';
import 'package:godsmash/features/account/logic/merge_logic.dart';
import 'package:godsmash/features/account/logic/phone.dart';
import 'package:godsmash/features/account/logic/profile_logic.dart';
import 'package:godsmash/features/account/logic/trash_logic.dart';
import 'package:godsmash/core/core.dart';

void main() {
  group('phone', () {
    test('digits and display', () {
      expect(phoneDigits('+8562055551234'), '55551234');
      expect(phoneDigits('020 5555 1234'), '55551234');
      expect(phoneDigits(null), '');
      expect(fmtPhone('+8562055551234'), '+856 20 5555 1234');
      expect(fmtPhone(''), '');
    });
    test('readPhone', () {
      expect(readPhone('').ok, true);
      expect(readPhone('').value, isNull);
      expect(readPhone('1234').ok, false);
      expect(readPhone('5555 1234').value, '+8562055551234');
    });
    test('timeRangeOk', () {
      expect(timeRangeOk('', '19:00'), true);
      expect(timeRangeOk('18:00', '19:00'), true);
      expect(timeRangeOk('19:00', '18:00'), false);
      expect(timeRangeOk('19:00', '19:00'), false);
    });
  });

  group('profile visibility', () {
    test('defaults and self', () {
      expect(profileVis(null, 'phone'), 'groups');
      expect(profileVis({'phone': 'me'}, 'phone'), 'me');
      expect(profileVis(null, 'relationship'), 'me');
      expect(profileVis(null, 'selfLevel'), 'everyone');
      expect(canSeeField(vis: {'phone': 'me'}, key: 'phone', isSelf: true, sameGroup: false), true);
      expect(canSeeField(vis: {'phone': 'me'}, key: 'phone', isSelf: false, sameGroup: true), false);
      expect(canSeeField(vis: {'phone': 'everyone'}, key: 'phone', isSelf: false, sameGroup: false), true);
      expect(canSeeField(vis: null, key: 'phone', isSelf: false, sameGroup: true), true);
      expect(canSeeField(vis: null, key: 'phone', isSelf: false, sameGroup: false), false);
    });
    test('ages', () {
      final now = DateTime(2026, 12, 8);
      expect(ageFromDob('2000-12-09', now: now), 25);
      expect(ageFromDob('2000-12-08', now: now), 26);
      expect(ageFromDob('', now: now), isNull);
      expect(ageFromYear(1990, now: now), 36);
    });
    test('split: me goes private and is cleared in public', () {
      final sp = profileSplitMine({
        'phone': '+8562055551234',
        'firstName': 'A',
        'lastName': 'B',
        'about': {'gender': 'male', 'hand': 'right', 'daysFree': [1, 2], 'timeFrom': '18:00', 'timeTo': '20:00', 'selfLevel': 'S'},
      }, {'phone': 'me', 'fullName': 'me', 'gender': 'me', 'daysFree': 'me'});
      expect(sp.any, true);
      expect(sp.pub['phone'], isNull);
      expect(sp.pub['firstName'], isNull);
      expect(sp.mine['phone'], '+8562055551234');
      expect(sp.mine['firstName'], 'A');
      final mineAbout = sp.mine['about'] as Map;
      expect(mineAbout.keys.toSet(), {'gender', 'daysFree', 'timeFrom', 'timeTo'});
      final pubAbout = sp.pub['about'] as Map;
      expect(pubAbout['gender'], isNull);
      expect(pubAbout['hand'], 'right');
      expect(pubAbout['selfLevel'], 'S');
    });
    test('split: nothing hidden keeps all public', () {
      final sp = profileSplitMine({'phone': '+856', 'about': {'gender': 'male'}}, {});
      expect(sp.any, false);
      expect(sp.pub['phone'], '+856');
      expect(sp.mine['about'], isEmpty);
    });
    test('private doc obeys the rules key lists', () {
      final f = AboutForm(name: 'Bob', phone: '55551234', gender: 'male', dob: '1990-05-05', relationship: 'single', daysFree: [3, 1])
        ..vis['gender'] = 'me'
        ..vis['relationship'] = 'me'
        ..vis['age'] = 'me';
      final r = buildAboutSave(f, now: DateTime(2026, 12, 8));
      expect(r.errorKey, isNull);
      final mine = r.privateDoc!['mine'] as Map<String, dynamic>;
      RuleKeys.check('userPrivate/u1', {'mine': mine});
      expect((r.userUpdate!['about'] as Map)['birthYear'], isNull, reason: 'age kept to me');
      expect((r.userUpdate!['about'] as Map)['relationship'], isNull);
      expect(r.privateDoc!['relationship'], 'single');
      expect(r.userUpdate!['phone'], '+8562055551234');
      expect((r.userUpdate!['about'] as Map)['daysFree'], [1, 3]);
    });
    test('about validation', () {
      final now = DateTime(2026, 12, 8);
      expect(buildAboutSave(AboutForm(name: ' '), now: now).errorKey, 'displayName');
      expect(buildAboutSave(AboutForm(name: 'a', phone: '123'), now: now).errorKey, 'phoneInvalid');
      expect(buildAboutSave(AboutForm(name: 'a', dob: '2030-01-01'), now: now).errorKey, 'dobInvalid');
      expect(buildAboutSave(AboutForm(name: 'a', dob: '1900-01-01'), now: now).errorKey, 'dobInvalid');
      expect(buildAboutSave(AboutForm(name: 'a', timeFrom: '20:00', timeTo: '19:00'), now: now).errorKey, 'timeRangeInvalid');
    });
  });

  group('auth', () {
    test('error keys', () {
      expect(authErrorKey('auth/invalid-credential'), 'errWrongLogin');
      expect(authErrorKey('user-not-found'), 'errWrongLogin');
      expect(authErrorKey('auth/email-already-in-use'), 'errEmailInUse');
      expect(authErrorKey('auth/something-new'), isNull);
    });
    test('mail cooldown', () {
      final now = DateTime.fromMillisecondsSinceEpoch(1000000);
      expect(mailWait(0, now), 0);
      expect(mailWait(1000000, now), 60);
      expect(mailWait(1000000 - 59500, now), 1);
      expect(mailWait(1000000 - 61000, now), 0);
    });
    test('validate', () {
      expect(validateAuth(register: false, email: '', password: 'abcdef'), 'enterEmail');
      expect(validateAuth(register: false, email: 'a@b.c', password: 'abc'), 'errPasswordShort');
      expect(validateAuth(register: false, email: 'a@b.c', password: 'abcdef'), isNull);
      expect(validateAuth(register: true, email: 'a@b.c', password: 'abcdef', name: 'x', phoneInput: '12'), 'phoneInvalid');
      expect(validateAuth(register: true, email: 'a@b.c', password: 'abcdef', name: ' ', password2: 'abcdef'), 'displayName');
      expect(validateAuth(register: true, email: 'a@b.c', password: 'abcdef', name: 'x', password2: 'abcdeg'), 'errPasswordMismatch');
      expect(validateAuth(register: true, email: 'a@b.c', password: 'abcdef', name: 'x', password2: 'abcdef'), isNull);
    });
    test('pending profile', () {
      final p = PendingProfile.fromJson(const PendingProfile(email: 'A@B.C', name: 'Bob', phone: '+85620').toJson())!;
      expect(p.matches('a@b.c'), true);
      expect(p.matches('x@b.c'), false);
      expect(PendingProfile.fromJson({'name': ''}), isNull);
    });
  });

  group('groups', () {
    test('invite parse', () {
      expect(parseInviteText('https://x/#join=main.ab12CD')!.code, 'AB12CD');
      expect(parseInviteText('https://x/join/g1.zz9')!.gid, 'g1');
      expect(parseInviteText('g1.abc')!.code, 'ABC');
      expect(parseInviteText('nothing'), isNull);
      expect(inviteLink('https://app.example/', 'g1', 'ABC'), 'https://app.example/join/g1.ABC');
    });
    test('ids', () {
      final id = shortId(8, rng: Random(1));
      expect(id.length, 8);
      expect(RegExp(r'^[a-z2-9]+$').hasMatch(id), true);
      expect(idPattern.hasMatch(id), true);
      expect(newInviteCode(rng: Random(2)), matches(RegExp(r'^[A-Z2-9]{6}$')));
    });
    test('join kinds', () {
      expect(joinKindFor(type: 'private', joinMode: 'invite', hasCode: false), JoinKind.refused);
      expect(joinKindFor(type: 'private', joinMode: 'invite', hasCode: true), JoinKind.withCode);
      expect(joinKindFor(type: 'public', joinMode: 'ask', hasCode: false), JoinKind.ask);
      expect(joinKindFor(type: 'public', joinMode: 'open', hasCode: false), JoinKind.open);
      final d = joinMemberDoc(gid: 'g', uid: 'u', kind: JoinKind.ask, nowMs: 5, message: 'hi', level: 'S');
      expect(d['status'], 'pending');
      expect(d.containsKey('code'), false);
      expect(d['perms'], isEmpty);
      final w = joinMemberDoc(gid: 'g', uid: 'u', kind: JoinKind.withCode, nowMs: 5, code: 'ABC');
      expect(w['status'], 'active');
      expect(w['code'], 'ABC');
      expect(w['level'], isNull);
    });
    test('form rules', () {
      final f = GroupForm(name: 'Hi');
      expect(f.validate(), 'groupNameTooShort');
      f.name = 'Hello';
      expect(f.validate(), isNull);
      f.setType('public');
      expect(f.joinMode, 'ask');
      f.setType('private');
      expect(f.joinMode, 'invite');
      f.type = 'public';
      f.joinMode = 'invite';
      expect(f.toData()['joinMode'], 'ask');
      f.maxPoints = '30';
      expect(f.toData()['maxPoints'], 30);
      f.usualTime = '20:00';
      f.usualTimeTo = '19:00';
      expect(f.validate(), 'timeRangeInvalid');
    });
    test('new group batch matches the rules', () {
      final docs = newGroupDocs(gid: 'abc', uid: 'u1', form: GroupForm(name: 'Club'), inviteCode: 'XYZ123', nowMs: 9);
      expect(docs.keys, ['groups/abc', 'groupSecrets/abc', 'members/abc_u1']);
      expect(docs['groups/abc']!['ownerId'], 'u1');
      expect(docs['members/abc_u1']!['role'], 'owner');
      expect(docs['members/abc_u1']!['status'], 'active');
    });
    test('member edit and rank', () {
      final f = memberEditFields(role: 'owner', perms: {'editBill': true}, level: '');
      expect(f['role'], 'member', reason: 'never to owner');
      expect((f['perms'] as Map).length, 4);
      expect(f['level'], isNull);
      expect(memberRank('owner') < memberRank('admin'), true);
      expect(chunk([1, 2, 3, 4, 5], 2), [[1, 2], [3, 4], [5]]);
    });
  });

  group('trash', () {
    test('chunk and cascade', () {
      expect(trashChunk([1, 2, 3], 2), [[1, 2], [3]]);
      expect(cascadeUndoIds('s', 'p', null, ['m1', 'm2']), 's,p,m1,m2');
      expect(cascadeUndoIds('s', null, null), 's');
    });
    test('restore ops', () {
      final whole = TrashDoc('t1', {'collection': 'polls', 'docId': 'p1', 'data': {'a': 1}});
      final ops = restoreOps(whole);
      expect((ops[0] as SetOp).path, 'polls/p1');
      expect((ops[0] as SetOp).merge, false);
      expect(ops[1], isA<DeleteOp>());
      expect(ops[1].path, 'trash/t1');
      final fld = restoreOps(TrashDoc('t2', {'collection': 'qrcodes', 'docId': 'u', 'field': 'main', 'value': 'img:x'}));
      expect((fld[0] as SetOp).merge, true);
      expect((fld[0] as SetOp).data, {'main': 'img:x'});
      final items = restoreOps(TrashDoc('t3', {
        'collection': 'matches',
        'docId': 'x',
        'items': [
          {'id': 'm1', 'data': {'a': 1}},
          {'id': 'm2', 'data': {'a': 2}},
        ]
      }));
      expect(items.length, 3);
      expect(items[0].path, 'matches/m1');
    });
    test('days left', () {
      final now = DateTime(2026, 12, 8);
      final e = TrashDoc('t', {'deletedAt': now.subtract(const Duration(days: 29)).millisecondsSinceEpoch});
      expect(e.daysLeft(now), 1);
    });
  });

  group('app lock (mirror of applock-v282.test.js)', () {
    test('parse', () {
      expect(LockConfig.parse(null), isNull);
      expect(LockConfig.parse('{bad'), isNull);
      expect(LockConfig.parse('{"uid":"u1","after":7}'), isNull);
      expect(LockConfig.parse('{"uid":"","after":5}'), isNull);
      expect(LockConfig.parse('{"uid":"u1","after":5}')!.uid, 'u1');
      expect(lockAfterChoices, [0, 5, 30]);
      expect(lockAfterDefault, 5);
      expect(lockPrefKey, 'godsmash_lock_v1');
      expect(LockConfig.parse(const LockConfig(uid: 'u', after: 30).toRaw())!.after, 30);
    });
    test('due', () {
      final t0 = DateTime.fromMillisecondsSinceEpoch(0);
      DateTime at(int min) => t0.add(Duration(minutes: min));
      LockConfig lk(int a) => LockConfig(uid: 'u1', after: a);
      expect(lockDue(lk(0), 'u1', t0, t0.add(const Duration(milliseconds: 1))), true);
      expect(lockDue(lk(5), 'u1', t0, at(4)), false);
      expect(lockDue(lk(5), 'u1', t0, at(5)), true);
      expect(lockDue(lk(30), 'u1', t0, at(29)), false);
      expect(lockDue(lk(30), 'u1', t0, at(31)), true);
      expect(lockDue(lk(0), 'u1', null, at(1)), false);
      expect(lockDue(lk(0), 'u2', t0, at(1)), false);
      expect(lockDue(null, 'u1', t0, at(1)), false);
      expect(lockDue(lk(0), null, t0, at(1)), false);
      expect(lockApplies(lk(5), 'u1'), true);
      expect(lockApplies(lk(5), 'u2'), false);
      expect(lockApplies(lk(5), null), false);
    });
  });

  group('merge manual player', () {
    test('swapUid', () {
      expect(swapUid('m', 'm', 'me'), 'me');
      expect(swapUid('m__x', 'm', 'me'), 'me__x');
      expect(swapUid(['m', 'me', 'z'], 'm', 'me'), ['me', 'z']);
      expect(swapUid({'m': true, 'a__m': false}, 'm', 'me'), {'me': true, 'a__me': false});
    });
    test('mergeFieldUpdates', () {
      final u = mergeFieldUpdates({'players': ['m', 'x'], 'date': '2026', 'settled': {'m__x': true}}, sessionMergeFields, 'm', 'me');
      expect(u, {'players': ['me', 'x'], 'settled': {'me__x': true}});
      expect(mergeFieldUpdates({'players': ['x']}, sessionMergeFields, 'm', 'me'), isNull);
    });
  });
}
