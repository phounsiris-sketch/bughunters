import 'package:cloud_firestore/cloud_firestore.dart';

import 'write_ops.dart';

/// THE ONLY FILE in lib/ that calls a Firestore write method. Everything reaches it through `GuardedWriter`,
/// which checks `WriteGuard` first. test/core/no_raw_writes_test.dart fails if a write call appears anywhere else.
class FirebaseWriteBackend implements WriteBackend {
  FirebaseWriteBackend(this._db);
  final FirebaseFirestore _db;

  @override
  String newId(String collectionPath) => _db.collection(collectionPath).doc().id;

  /// Turns the marker values ([FieldOp], plain maps and lists) into what Firestore wants.
  static Object? _encode(Object? v) {
    if (v == FieldOp.serverTimestamp) return FieldValue.serverTimestamp();
    if (v == FieldOp.delete) return FieldValue.delete();
    if (v is Map) return <String, dynamic>{for (final e in v.entries) e.key.toString(): _encode(e.value)};
    if (v is List) return v.map(_encode).toList();
    return v;
  }

  static Map<String, dynamic> _map(Map<String, dynamic> m) => _encode(m)! as Map<String, dynamic>;

  @override
  Future<void> commit(List<WriteOp> ops) async {
    final batch = _db.batch();
    for (final op in ops) {
      final ref = _db.doc(op.path);
      switch (op) {
        case SetOp():
          batch.set(ref, _map(op.data), op.merge ? SetOptions(merge: true) : null);
        case UpdateOp():
          batch.update(ref, _map(op.fields));
        case DeleteOp():
          batch.delete(ref);
      }
    }
    await batch.commit();
  }

  @override
  Future<bool> createIfAbsent(String path, Map<String, dynamic> data) {
    final ref = _db.doc(path);
    return _db.runTransaction<bool>((tx) async {
      final snap = await tx.get(ref);
      if (snap.exists) return false;
      tx.set(ref, _map(data));
      return true;
    });
  }
}
