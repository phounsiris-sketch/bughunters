import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/gs_doc.dart';
import 'guarded_writer.dart';

typedef DocParser<T> = T Function(String id, Map<String, dynamic> data);

/// Server Timestamps become DateTime so the models stay free of Firebase types (see flexMillis).
Object? plainValue(Object? v) {
  if (v is Timestamp) return v.toDate();
  if (v is Map) return <String, dynamic>{for (final e in v.entries) e.key.toString(): plainValue(e.value)};
  if (v is List) return v.map(plainValue).toList();
  return v;
}

Map<String, dynamic> plainMap(Map<String, dynamic> m) => plainValue(m)! as Map<String, dynamic>;

/// Typed reads and guarded writes for one collection (or sub-collection, `name` may be a path like
/// `groups/g1/hallOfFame`). Reads go to Firestore directly. Every write goes through the [GuardedWriter], so
/// the env guard applies in one place. Method names for writes (`put`, `patch`, `remove`, `create`) avoid the
/// Firestore names on purpose: test/core/no_raw_writes_test.dart greps for those.
class CollectionRepo<T extends GsDoc> {
  CollectionRepo({required this.name, required this.parse, required FirebaseFirestore Function() db, required this.writer})
      : _db = db;

  final String name;
  final DocParser<T> parse;
  final GuardedWriter writer;
  final FirebaseFirestore Function() _db;

  CollectionReference<Map<String, dynamic>> get _col => _db().collection(name);

  T _doc(DocumentSnapshot<Map<String, dynamic>> d) => parse(d.id, plainMap(d.data() ?? <String, dynamic>{}));

  /// Path of a document of this collection
  String pathOf(String id) => '$name/$id';

  // ------------------------------------------------------------------ reads

  /// Live list of every document (only for collections the rules let any signed-in user list)
  Stream<List<T>> watchAll() => _col.snapshots().map((s) => s.docs.map(_doc).toList());

  /// Live list with equality filters (and optional `whereIn`, order, limit). A list query on a group-scoped
  /// collection MUST filter by its group field or the rules refuse it: use [watchGroup].
  Stream<List<T>> watchWhere(
    Map<String, Object?> equals, {
    Map<String, List<Object?>> whereIn = const {},
    String? orderBy,
    bool descending = false,
    int? limit,
  }) =>
      _query(equals, whereIn, orderBy, descending, limit).snapshots().map((s) => s.docs.map(_doc).toList());

  /// One-time list with the same filters
  Future<List<T>> getWhere(
    Map<String, Object?> equals, {
    Map<String, List<Object?>> whereIn = const {},
    String? orderBy,
    bool descending = false,
    int? limit,
  }) async =>
      (await _query(equals, whereIn, orderBy, descending, limit).get()).docs.map(_doc).toList();

  /// Everything of one group (`groupId == gid`), the web groupScoped()
  Stream<List<T>> watchGroup(String groupId, {String field = 'groupId'}) => watchWhere({field: groupId});

  /// Live single document; null when it does not exist
  Stream<T?> watchDoc(String id) => _col.doc(id).snapshots().map((d) => d.exists ? _doc(d) : null);

  /// One-time read; null when it does not exist
  Future<T?> getDoc(String id) async {
    final d = await _col.doc(id).get();
    return d.exists ? _doc(d) : null;
  }

  Query<Map<String, dynamic>> _query(
    Map<String, Object?> equals,
    Map<String, List<Object?>> whereIn,
    String? orderBy,
    bool descending,
    int? limit,
  ) {
    Query<Map<String, dynamic>> q = _col;
    for (final e in equals.entries) {
      q = q.where(e.key, isEqualTo: e.value);
    }
    for (final e in whereIn.entries) {
      q = q.where(e.key, whereIn: e.value);
    }
    if (orderBy != null) q = q.orderBy(orderBy, descending: descending);
    if (limit != null) q = q.limit(limit);
    return q;
  }

  // ------------------------------------------------------------------ writes (all guarded)

  /// A new auto id (no write)
  String newId() => writer.newId(name);

  /// Write a whole model (`merge: true` keeps fields that are not in it)
  Future<void> put(T doc, {bool merge = false}) => writer.setDoc(pathOf(doc.id), doc.toMap(), merge: merge);

  /// Write a map to a document id (the web `set(data)` / `set(data, {merge: true})`)
  Future<void> putMap(String id, Map<String, dynamic> data, {bool merge = false}) => writer.setDoc(pathOf(id), data, merge: merge);

  /// Change only these fields (the web `update(fields)`). Dotted keys and `FieldOp` values are allowed.
  /// Prefer this over [put] where the rules say `changed().hasOnly([...])`.
  Future<void> patch(String id, Map<String, dynamic> fields) => writer.updateDoc(pathOf(id), fields);

  Future<void> remove(String id) => writer.deleteDoc(pathOf(id));

  /// New document with an auto id (the web `add(data)`). Returns the id.
  Future<String> create(Map<String, dynamic> data) => writer.addDoc(name, data);

  /// Create only if the id is free (a transaction). False = it existed. For `matches/{sid}_{gid}_{n}`.
  Future<bool> createIfFree(String id, Map<String, dynamic> data) => writer.createIfAbsent(pathOf(id), data);
}
