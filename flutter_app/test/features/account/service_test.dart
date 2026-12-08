import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/account/data/account_service.dart';
import 'package:godsmash/features/account/logic/group_logic.dart';

import '../../core/write_guard_test.dart' show FakeBackend, reposFor, testEnv, liveRead;

void main() {
  late FakeBackend be;
  late AccountService svc;
  setUp(() {
    be = FakeBackend();
    svc = AccountService(reposFor(testEnv, be), envName: 'test');
  });

  SetOp firstSet() => be.commits.first.first as SetOp;

  test('refuses unless GS_ENV is test (package gate), nothing reaches the backend', () async {
    final live = AccountService(reposFor(testEnv, be), envName: 'live');
    await expectLater(live.updateUser('u', {'frame': 'gold'}), throwsA(isA<AccountWriteRefused>()));
    await expectLater(live.createGroup(form: GroupForm(name: 'Club'), uid: 'u'), throwsA(isA<AccountWriteRefused>()));
    await expectLater(live.setQr('u', 'main', 'x'), throwsA(isA<AccountWriteRefused>()));
    expect(be.opCount, 0);
  });

  test('core guard also refuses a live read-only env', () async {
    final s = AccountService(reposFor(liveRead, be), envName: 'test');
    await expectLater(s.updateUser('u', {'frame': 'gold'}), throwsA(isA<LiveWriteBlocked>()));
    expect(be.opCount, 0);
  });

  test('updateUser merges, savePrivate keeps to the rules key lists', () async {
    await svc.updateUser('u1', {'displayName': 'Bob', 'frame': null});
    expect(firstSet().path, 'users/u1');
    expect(firstSet().merge, true);
    await svc.savePrivate('u1', {'dob': '1990-01-01', 'relationship': null, 'mine': {'phone': '+85620', 'about': {'gender': 'male'}}});
    expect((be.commits.last.first as SetOp).path, 'userPrivate/u1');
    // a key the rules do not allow is refused before it leaves the phone
    await expectLater(svc.savePrivate('u1', {'mine': {'secret': 1}}), throwsA(isA<RuleKeyError>()));
    await expectLater(svc.savePrivate('u1', {'mine': {'about': {'birthYear': 1}}}), throwsA(isA<RuleKeyError>()));
  });

  test('createProfile writes the web fields with a server createdAt', () async {
    await svc.createProfile('u1', newProfileFieldsForTest());
    final d = firstSet().data;
    expect(d.keys.toSet(), {'email', 'displayName', 'phone', 'avatarUrl', 'createdAt'});
    expect(d['createdAt'], FieldOp.serverTimestamp);
    expect(firstSet().merge, false);
  });

  test('createGroup is one batch: group, secret, owner membership', () async {
    final gid = await svc.createGroup(form: GroupForm(name: 'Club'), uid: 'u1', gid: 'abc', code: 'XYZ123', now: DateTime.fromMillisecondsSinceEpoch(5));
    expect(gid, 'abc');
    expect(be.commits.length, 1);
    final ops = be.commits.first.cast<SetOp>();
    expect(ops.map((o) => o.path), ['groups/abc', 'groupSecrets/abc', 'members/abc_u1']);
    expect(ops[0].data['ownerId'], 'u1');
    expect(ops[1].data, {'inviteCode': 'XYZ123'});
    expect(ops[2].data['role'], 'owner');
  });

  test('join, approve, scrub code, remove', () async {
    await svc.joinGroup(joinMemberDoc(gid: 'g', uid: 'u', kind: JoinKind.withCode, nowMs: 1, code: 'AB'));
    expect(firstSet().path, 'members/g_u');
    await svc.approveMember('g_u', 'admin1', now: DateTime.fromMillisecondsSinceEpoch(9));
    final up = be.commits.last.first as UpdateOp;
    expect(up.fields, {'status': 'active', 'approvedAt': 9, 'approvedBy': 'admin1'});
    await svc.scrubMemberCode('g_u');
    expect((be.commits.last.first as UpdateOp).fields, {'code': FieldOp.delete});
    await svc.removeMemberDoc('g_u');
    expect(be.commits.last.first, isA<DeleteOp>());
  });

  test('manual player fields', () async {
    final id = await svc.addManualPlayer(name: 'Ann', phone: '+8562011112222', groupId: 'g', createdBy: 'u');
    expect(id, startsWith('id'));
    final d = firstSet().data;
    expect(d['manual'], true);
    expect(d['groupId'], 'g');
    expect(d['createdAt'], FieldOp.serverTimestamp);
    expect(d.containsKey('perms'), false, reason: 'rules refuse perms on a manual player');
  });

  test('restoreTrash is one atomic batch with the trash entry removed', () async {
    await svc.restoreTrash(TrashDoc('t1', {'collection': 'polls', 'docId': 'p1', 'data': {'groupId': 'g'}}));
    expect(be.commits.length, 1);
    expect(be.commits.first.map((o) => o.path), ['polls/p1', 'trash/t1']);
  });

  test('trashQrField: trash entry + cleared field in one batch', () async {
    await svc.trashQrField(ownerUid: 'u', field: 'main', value: 'img:1', label: 'QR', deletedBy: 'u', gid: 'g');
    expect(be.commits.length, 1);
    final ops = be.commits.first;
    expect((ops[0] as SetOp).data['field'], 'main');
    expect((ops[1] as SetOp).data, {'main': null});
    expect((ops[1] as SetOp).merge, true);
  });

  test('group settings keys stay inside the rules for editConfig holders', () async {
    for (final k in PrivateKeys.groupConfig) {
      await svc.saveGroupSetting('g', k, 1);
    }
    expect(be.commits.length, 4);
  });
}

Map<String, dynamic> newProfileFieldsForTest() => {'email': 'a@b.c', 'displayName': 'Bob', 'phone': null, 'avatarUrl': null};
