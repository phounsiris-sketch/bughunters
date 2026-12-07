import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/models.dart';

/// READ-ONLY access to the live Firestore. This class has no write method and a
/// unit test (test/read_only_test.dart) fails if a write call appears in lib/.
class Repository {
  Repository(this._db);
  final FirebaseFirestore _db;

  /// Timestamps become DateTime so the models stay free of Firebase types.
  Map<String, dynamic> _plain(Map<String, dynamic> m) =>
      m.map((k, v) => MapEntry(k, v is Timestamp ? v.toDate() : v));

  /// Active groups of a user: members where uid == me, then groups/{gid}.
  Future<List<GroupInfo>> myGroups(String uid) async {
    final snap = await _db.collection('members').where('uid', isEqualTo: uid).get();
    final ids = <String>{};
    for (final d in snap.docs) {
      final data = d.data();
      final gid = data['gid'];
      if (data['status'] == 'active' && gid is String) ids.add(gid);
    }
    final groups = await Future.wait(ids.map((gid) async {
      final doc = await _db.collection('groups').doc(gid).get();
      if (!doc.exists) return null;
      final name = doc.data()?['name'];
      return GroupInfo(id: gid, name: name is String && name.isNotEmpty ? name : gid);
    }));
    final list = groups.whereType<GroupInfo>().toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  /// All sessions of a group, live.
  Stream<List<Session>> sessions(String groupId) => _db
      .collection('sessions')
      .where('groupId', isEqualTo: groupId)
      .snapshots()
      .map((s) => s.docs.map((d) => Session.fromMap(d.id, _plain(d.data()))).toList());

  /// Saved matches of one session, live. The groupId filter is required: the
  /// rules only allow a list query that proves the group.
  Stream<List<MatchRecord>> matchesOfSession(String groupId, String sessionId) => _db
      .collection('matches')
      .where('groupId', isEqualTo: groupId)
      .where('sessionId', isEqualTo: sessionId)
      .snapshots()
      .map((s) {
        final list = s.docs.map((d) => MatchRecord.fromMap(d.id, _plain(d.data()))).toList()
          ..sort((a, b) => a.createdAtMs.compareTo(b.createdAtMs));
        return list;
      });

  /// uid -> display name for every user (manual players included).
  Future<Map<String, String>> userNames() async {
    final snap = await _db.collection('users').get();
    final out = <String, String>{};
    for (final d in snap.docs) {
      final data = d.data();
      final name = data['displayName'];
      final email = data['email'];
      if (name is String && name.trim().isNotEmpty) {
        out[d.id] = name.trim();
      } else if (email is String && email.contains('@')) {
        out[d.id] = email.split('@').first;
      }
    }
    return out;
  }
}
