import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/core.dart';
import '../logic/group_logic.dart';
import '../logic/merge_logic.dart';
import '../logic/trash_logic.dart';

/// The build's environment name. Writes of this package run only when it is `test`.
const String _gsEnv = buildWriteEnv; // 'test' = this build may write (core/data/write_guard.dart)

class AccountWriteRefused implements Exception {
  const AccountWriteRefused(this.what);
  final String what;
  @override
  String toString() => 'AccountWriteRefused: $what (GS_ENV is not test, so the account package does not write)';
}

/// EVERY write of the account package goes through [AccountService.write]: it refuses unless GS_ENV == test
/// (on top of the core WriteGuard), then runs the action on the core guarded repos (which also check the
/// firestore.rules key lists). No screen touches a repo's write methods directly.
class AccountService {
  AccountService(this.repos, {String envName = _gsEnv}) : _env = envName;
  final GsRepos repos;
  final String _env;

  Future<T> write<T>(String what, Future<T> Function(GsRepos r) action) async {
    if (_env != 'test') throw AccountWriteRefused(what);
    return action(repos);
  }

  // ---------------------------------------------------------------- users, profile, images

  /// js dbUpdateUser: set(data, merge)
  Future<void> updateUser(String uid, Map<String, dynamic> data) => write('updateUser', (r) => r.users.putMap(uid, data, merge: true));

  /// js saveProfile / _createProfileFromPending: a new account doc with a server createdAt
  Future<void> createProfile(String uid, Map<String, dynamic> fields) =>
      write('createProfile', (r) => r.users.putMap(uid, {...fields, 'createdAt': FieldOp.serverTimestamp}));

  /// userPrivate/{uid}: merge of dob / relationship / mine only
  Future<void> savePrivate(String uid, Map<String, dynamic> data) => write('savePrivate', (r) => r.userPrivate.putMap(uid, data, merge: true));

  /// js dbSaveImage: images/{id} {data, kind, createdBy, createdAt}; returns "img:{id}"
  Future<String> saveImage(String dataUrl, String kind, String uid, {DateTime? now}) => write('saveImage', (r) async {
        final id = await r.images.create({'data': dataUrl, 'kind': kind, 'createdBy': uid, 'createdAt': (now ?? DateTime.now()).millisecondsSinceEpoch});
        return 'img:$id';
      });

  Future<void> deleteImage(String ref) async {
    final id = ImageDoc.idOf(ref);
    if (id == null) return;
    await write('deleteImage', (r) => r.images.remove(id));
  }

  /// js dbSetUserQr
  Future<void> setQr(String ownerUid, String type, String? dataUrl) => write('setQr', (r) => r.qrcodes.putMap(ownerUid, {type: dataUrl}, merge: true));

  // ---------------------------------------------------------------- manual players, permissions

  /// js dbAddManualPlayer
  Future<String> addManualPlayer({required String name, String? phone, required String groupId, required String createdBy}) =>
      write('addManualPlayer', (r) => r.users.create({
            'displayName': name,
            'phone': phone,
            'email': null,
            'avatarUrl': null,
            'groupId': groupId,
            'manual': true,
            'createdBy': createdBy,
            'createdAt': FieldOp.serverTimestamp,
          }));

  Future<void> updateManualPlayer(String uid, {required String name, String? phone}) =>
      write('updateManualPlayer', (r) => r.users.putMap(uid, {'displayName': name, 'phone': phone, 'manual': true}, merge: true));

  /// js deleteManualPlayer: to the trash (undo for 30 days)
  Future<String> trashManualPlayer(UserDoc u, String deletedBy, String gid) => write(
      'trashManualPlayer', (r) => r.trashDoc(kind: 'player', collection: 'users', docId: u.id, label: u.name, deletedBy: deletedBy, groupId: gid));

  /// Super admin: users/{uid}.perms (legacy, before groups)
  Future<void> setUserPerms(String uid, Map<String, bool> perms) => write('setUserPerms', (r) => r.users.putMap(uid, {'perms': perms}, merge: true));

  // ---------------------------------------------------------------- groups

  /// js submitNewGroup: group + secret + my owner membership in ONE batch
  Future<String> createGroup({required GroupForm form, required String uid, DateTime? now, String? gid, String? code}) => write('createGroup', (r) async {
        final id = gid ?? shortId(8);
        final docs = newGroupDocs(
            gid: id, uid: uid, form: form, inviteCode: code ?? newInviteCode(), nowMs: (now ?? DateTime.now()).millisecondsSinceEpoch);
        await r.writer.commitBatch([for (final e in docs.entries) SetOp(e.key, e.value)]);
        return id;
      });

  Future<void> saveGroup(String gid, GroupForm form) => write('saveGroup', (r) => r.groups.patch(gid, form.toData()));

  Future<void> setGroupLogo(String gid, String? ref) => write('setGroupLogo', (r) => r.groups.patch(gid, {'logo': ref}));

  Future<void> setMembersMayInvite(String gid, bool on) => write('setMembersMayInvite', (r) => r.groups.patch(gid, {'adminOnlyInvite': !on}));

  Future<void> resetInviteCode(String gid, String code) => write('resetInviteCode', (r) => r.groupSecrets.putMap(gid, {'inviteCode': code}, merge: true));

  /// js dbSetAppSettings with groups on: update the group doc (editConfig keys only)
  Future<void> saveGroupSetting(String gid, String key, Object? value) => write('saveGroupSetting', (r) => r.groups.patch(gid, {key: value}));

  /// js joinGroup go()
  Future<void> joinGroup(Map<String, dynamic> memberDoc) =>
      write('joinGroup', (r) => r.members.putMap(MemberDoc.idFor(memberDoc['gid'] as String, memberDoc['uid'] as String), memberDoc));

  Future<void> removeMemberDoc(String memberId) => write('removeMember', (r) => r.members.remove(memberId));

  Future<void> approveMember(String memberId, String byUid, {DateTime? now}) => write(
      'approveMember', (r) => r.members.patch(memberId, {'status': 'active', 'approvedAt': (now ?? DateTime.now()).millisecondsSinceEpoch, 'approvedBy': byUid}));

  Future<void> updateMember(String memberId, Map<String, dynamic> fields) => write('updateMember', (r) => r.members.patch(memberId, fields));

  /// js scrubMemberCodes: the code only needed to get in is removed
  Future<void> scrubMemberCode(String memberId) => write('scrubMemberCode', (r) => r.members.patch(memberId, {'code': FieldOp.delete}));

  /// js deleteGroup: data first (still owner), then members, then secret + owner membership + group
  Future<void> deleteGroup(String gid) => write('deleteGroup', (r) async {
        final dataRefs = <String>[];
        for (final col in groupDeleteCollections) {
          final snap = await _byGroup(r, col, gid);
          dataRefs.addAll(snap.map((d) => '$col/${d.id}'));
        }
        final manual = await r.users.getWhere({'groupId': gid});
        dataRefs.addAll(manual.where((u) => u.manual).map((u) => 'users/${u.id}'));
        final members = await r.members.getWhere({'gid': gid});
        final others = [for (final m in members) if (m.role != Role.owner) 'members/${m.id}'];
        final owners = [for (final m in members) if (m.role == Role.owner) 'members/${m.id}'];
        for (final part in chunk(dataRefs, 400)) {
          await r.writer.commitBatch([for (final p in part) DeleteOp(p)]);
        }
        for (final part in chunk(others, 400)) {
          await r.writer.commitBatch([for (final p in part) DeleteOp(p)]);
        }
        await r.writer.commitBatch([DeleteOp('groupSecrets/$gid'), for (final p in owners) DeleteOp(p), DeleteOp('groups/$gid')]);
      });

  static Future<List<GsDoc>> _byGroup(GsRepos r, String col, String gid) async => switch (col) {
        'polls' => await r.polls.getWhere({'groupId': gid}),
        'sessions' => await r.sessions.getWhere({'groupId': gid}),
        'matches' => await r.matches.getWhere({'groupId': gid}),
        'shuttlecocks' => await r.shuttlecocks.getWhere({'groupId': gid}),
        'groupCourts' => await r.groupCourts.getWhere({'groupId': gid}),
        _ => <GsDoc>[],
      };

  // ---------------------------------------------------------------- trash

  /// js restoreTrash: one atomic batch
  Future<void> restoreTrash(TrashDoc e) => write('restoreTrash', (r) => r.writer.commitBatch(restoreOps(e)));

  /// js undoLast: [ids] may be several trash ids joined by commas (a session, its poll, record and games);
  /// they are restored in that order, one batch each. Returns the restored entries.
  Future<List<TrashDoc>> undoTrash(String ids) => write('undoTrash', (r) async {
        final out = <TrashDoc>[];
        for (final id in ids.split(',').where((e) => e.isNotEmpty)) {
          final e = await r.trash.getDoc(id);
          if (e == null) throw StateError(t('noData'));
          await r.writer.commitBatch(restoreOps(e));
          out.add(e);
        }
        return out;
      });

  Future<void> deleteTrashForever(String id) => write('deleteTrash', (r) => r.trash.remove(id));

  /// js trashField: one QR image to the trash, then the field is cleared (one batch)
  Future<void> trashQrField({required String ownerUid, required String field, required String value, required String label, required String deletedBy, String? gid}) =>
      write('trashQrField', (r) async {
        final tid = r.trash.newId();
        await r.writer.commitBatch([
          SetOp('trash/$tid', {
            'kind': 'qr',
            'collection': 'qrcodes',
            'docId': ownerUid,
            'label': label,
            if (gid != null && gid.isNotEmpty) 'groupId': gid,
            'deletedBy': deletedBy,
            'deletedAt': DateTime.now().millisecondsSinceEpoch,
            'field': field,
            'value': value,
          }),
          SetOp('qrcodes/$ownerUid', {field: null}, merge: true),
        ]);
      });

  /// js resetPollsAndSessions (app owner): every poll and session of the group goes to the trash (restorable). Returns the count.
  Future<int> resetPollsAndSessions({required String gid, required String deletedBy, DateTime? now}) => write('resetPollsAndSessions', (r) async {
        final at = (now ?? DateTime.now()).millisecondsSinceEpoch;
        final ops = <WriteOp>[];
        String label(String prefix, Map<String, dynamic> d) =>
            '$prefix${d['date'] ?? ''}${d['time'] != null ? ' ${d['time']}' : ''}${d['courtName'] != null ? ' · ${d['courtName']}' : ''}';
        for (final p in await r.polls.getWhere({'groupId': gid})) {
          final id = r.trash.newId();
          ops..add(SetOp('trash/$id', {'kind': 'poll', 'collection': 'polls', 'docId': p.id, 'label': label('${t('trashKind_poll')} ', p.raw), 'groupId': gid, 'deletedBy': deletedBy, 'deletedAt': at, 'data': p.toMap()}))..add(DeleteOp('polls/${p.id}'));
        }
        for (final s in await r.sessions.getWhere({'groupId': gid})) {
          final id = r.trash.newId();
          ops..add(SetOp('trash/$id', {'kind': 'session', 'collection': 'sessions', 'docId': s.id, 'label': label('', s.raw), 'groupId': gid, 'deletedBy': deletedBy, 'deletedAt': at, 'data': s.toMap()}))..add(DeleteOp('sessions/${s.id}'));
        }
        for (final part in chunk(ops, 400)) {
          await r.writer.commitBatch(part);
        }
        return ops.length ~/ 2;
      });

  // ---------------------------------------------------------------- merge manual player (app owner)

  /// js mergeManualPlayer: rewrite every doc of the group that mentions the manual player, then trash it
  Future<int> mergeManualPlayer({required UserDoc manual, required String me, required String gid, required String deletedBy}) => write('mergeManualPlayer', (r) async {
        final ops = <WriteOp>[];
        Future<void> collect(String col, List<String> fields, Future<List<GsDoc>> Function() load) async {
          for (final d in await load()) {
            final u = mergeFieldUpdates(d.toMap(), fields, manual.id, me);
            if (u != null) ops.add(UpdateOp('$col/${d.id}', u));
          }
        }

        await collect('sessions', sessionMergeFields, () => r.sessions.getWhere({'groupId': gid}));
        await collect('polls', pollMergeFields, () => r.polls.getWhere({'groupId': gid}));
        await collect('matches', matchMergeFields, () => r.matches.getWhere({'groupId': gid}));
        for (final part in chunk(ops, 400)) {
          await r.writer.commitBatch(part);
        }
        await r.trashDoc(kind: 'player', collection: 'users', docId: manual.id, label: manual.name, deletedBy: deletedBy, groupId: gid);
        return ops.length;
      });
}

final accountServiceProvider = Provider<AccountService>((ref) => AccountService(ref.watch(reposProvider)));
