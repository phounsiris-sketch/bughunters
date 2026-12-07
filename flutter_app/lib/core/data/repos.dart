import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/core_models.dart';
import 'collection_repo.dart';
import 'guarded_writer.dart';
import 'write_guard.dart';
import 'write_ops.dart';
import '../env/app_env.dart';

/// All repositories of the app, built on one [GuardedWriter]. Get it with `ref.watch(reposProvider)`.
///
///   repos.sessions.watchGroup(gid)          typed live read (Stream of List of SessionDoc)
///   repos.sessions.patch(id, {'settled': {...}})   guarded write: throws LiveWriteBlocked on a live read-only build
///
/// Reads need a Firestore; writes need only the [WriteBackend]. Tests pass a fake backend and a `db` that is never called.
class GsRepos {
  GsRepos({required this.env, required FirebaseFirestore Function() db, required WriteBackend backend})
      : _db = db,
        guard = WriteGuard(env),
        writer = GuardedWriter(WriteGuard(env), backend) {
    users = _repo('users', UserDoc.fromMap);
    userPrivate = _repo('userPrivate', UserPrivateDoc.fromMap);
    groups = _repo('groups', GroupDoc.fromMap);
    groupSecrets = _repo('groupSecrets', GroupSecretDoc.fromMap);
    members = _repo('members', MemberDoc.fromMap);
    polls = _repo('polls', PollDoc.fromMap);
    sessions = _repo('sessions', SessionDoc.fromMap);
    matches = _repo('matches', MatchDoc.fromMap);
    liveGames = _repo('liveGames', LiveBoardDoc.fromMap);
    courts = _repo('courts', CourtDoc.fromMap);
    groupCourts = _repo('groupCourts', CourtDoc.fromMap);
    shuttlecocks = _repo('shuttlecocks', ShuttlecockDoc.fromMap);
    restaurants = _repo('restaurants', RestaurantDoc.fromMap);
    restaurantReviews = _repo('restaurantReviews', RestaurantReviewDoc.fromMap);
    openGames = _repo('openGames', OpenGameDoc.fromMap);
    invites = _repo('invites', InviteDoc.fromMap);
    reports = _repo('reports', ReportDoc.fromMap);
    gear = _repo('gear', GearDoc.fromMap);
    trash = _repo('trash', TrashDoc.fromMap);
    images = _repo('images', ImageDoc.fromMap);
    qrcodes = _repo('qrcodes', QrDoc.fromMap);
    pushTokens = _repo('pushTokens', PushTokenDoc.fromMap);
    settings = _repo('settings', AppSettingsDoc.fromMap);
  }

  final AppEnv env;
  final FirebaseFirestore Function() _db;
  final WriteGuard guard;

  /// Every write goes through this (use it directly for batches)
  final GuardedWriter writer;

  CollectionRepo<T> _repo<T extends GsDoc>(String name, DocParser<T> parse) =>
      CollectionRepo<T>(name: name, parse: parse, db: _db, writer: writer);

  late final CollectionRepo<UserDoc> users;
  late final CollectionRepo<UserPrivateDoc> userPrivate;
  late final CollectionRepo<GroupDoc> groups;
  late final CollectionRepo<GroupSecretDoc> groupSecrets;
  late final CollectionRepo<MemberDoc> members;
  late final CollectionRepo<PollDoc> polls;
  late final CollectionRepo<SessionDoc> sessions;
  late final CollectionRepo<MatchDoc> matches;

  /// `liveGames/{uid}` (old per-user board) and `liveGames/s_{sid}` (session board, use [LiveBoardDoc.boardId])
  late final CollectionRepo<LiveBoardDoc> liveGames;

  /// Public court directory
  late final CollectionRepo<CourtDoc> courts;

  /// A group's own courts, doc id `{gid}_{cid}`
  late final CollectionRepo<CourtDoc> groupCourts;
  late final CollectionRepo<ShuttlecockDoc> shuttlecocks;
  late final CollectionRepo<RestaurantDoc> restaurants;
  late final CollectionRepo<RestaurantReviewDoc> restaurantReviews;
  late final CollectionRepo<OpenGameDoc> openGames;
  late final CollectionRepo<InviteDoc> invites;
  late final CollectionRepo<ReportDoc> reports;
  late final CollectionRepo<GearDoc> gear;
  late final CollectionRepo<TrashDoc> trash;
  late final CollectionRepo<ImageDoc> images;
  late final CollectionRepo<QrDoc> qrcodes;
  late final CollectionRepo<PushTokenDoc> pushTokens;
  late final CollectionRepo<AppSettingsDoc> settings;

  /// groups/{gid}/hallOfFame
  CollectionRepo<HofDoc> hallOfFame(String gid) => _repo('groups/$gid/hallOfFame', HofDoc.fromMap);

  /// userPrivate/{uid}/pushLog (read only: the sender writes it)
  CollectionRepo<PushLogDoc> pushLog(String uid) => _repo('userPrivate/$uid/pushLog', PushLogDoc.fromMap);

  // ------------------------------------------------------------------ shared helpers

  /// The web withGroup(): a copy of [data] stamped with its group.
  static Map<String, dynamic> withGroup(Map<String, dynamic> data, String groupId) => {...data, 'groupId': groupId};

  /// js trashDoc: move a document to the trash (one atomic batch: trash entry + delete). Returns the trash id.
  /// Throws StateError when the document does not exist.
  Future<String> trashDoc({
    required String kind,
    required String collection,
    required String docId,
    required String label,
    required String deletedBy,
    String? groupId,
    DateTime? now,
  }) async {
    final snap = await _db().doc('$collection/$docId').get();
    if (!snap.exists) throw StateError('$collection/$docId does not exist');
    final trashId = writer.newId('trash');
    final entry = <String, dynamic>{
      'kind': kind,
      'collection': collection,
      'docId': docId,
      'label': label,
      if (groupId != null && groupId.isNotEmpty) 'groupId': groupId,
      'deletedBy': deletedBy,
      'deletedAt': (now ?? DateTime.now()).millisecondsSinceEpoch,
      'data': plainMap(snap.data() ?? <String, dynamic>{}),
    };
    await writer.commitBatch([SetOp('trash/$trashId', entry), DeleteOp('$collection/$docId')]);
    return trashId;
  }
}

/// Queries the web app uses, as named methods
extension MemberQueries on CollectionRepo<MemberDoc> {
  /// My memberships (any group, any status)
  Stream<List<MemberDoc>> watchMine(String uid) => watchWhere({'uid': uid});

  /// The roster of a group
  Stream<List<MemberDoc>> watchOfGroup(String gid) => watchWhere({'gid': gid});
}

extension InviteQueries on CollectionRepo<InviteDoc> {
  Stream<List<InviteDoc>> watchTo(String uid) => watchWhere({'to': uid});
  Stream<List<InviteDoc>> watchFrom(String uid) => watchWhere({'from': uid});
}

extension OpenGameQueries on CollectionRepo<OpenGameDoc> {
  /// Games people can still join (js public.js)
  Stream<List<OpenGameDoc>> watchOpen() => watchWhere(const {}, whereIn: {'status': ['open', 'full']});
}

extension GearQueries on CollectionRepo<GearDoc> {
  Stream<List<GearDoc>> watchOfUser(String uid) => watchWhere({'uid': uid});
  Stream<List<GearDoc>> watchForSale() => watchWhere({'forSale': true});
}

extension TrashQueries on CollectionRepo<TrashDoc> {
  /// My deleted items of a group (the rules show a member only what they deleted themselves)
  Stream<List<TrashDoc>> watchMineInGroup(String gid, String uid) => watchWhere({'groupId': gid, 'deletedBy': uid});
}

extension ReportQueries on CollectionRepo<ReportDoc> {
  Future<List<ReportDoc>> getOfGroup(String gid) => getWhere({'groupId': gid});

  /// Public-zone reports (app owner only)
  Future<List<ReportDoc>> getPublic() => getWhere({'zone': 'public'});
}

extension LiveBoardQueries on CollectionRepo<LiveBoardDoc> {
  /// The board of a session (`s_{sid}`)
  Stream<LiveBoardDoc?> watchSessionBoard(String sid) => watchDoc(LiveBoardDoc.boardId(sid));
}

extension MatchWrites on CollectionRepo<MatchDoc> {
  /// Save a live game under its fixed id `{sid}_{gid}_{n}`; false = already saved (a retry or a second phone).
  Future<bool> createLiveMatchIfFree(String sid, String gid, int n, Map<String, dynamic> data) =>
      createIfFree(MatchDoc.liveId(sid, gid, n), data);
}

extension CourtQueries on CollectionRepo<CourtDoc> {
  /// The shared directory sorted by name is done by the caller (the web sorts client side)
  Stream<List<CourtDoc>> watchDirectory() => watchAll();
}
