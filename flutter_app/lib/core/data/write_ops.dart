/// Marker values that the Firebase write backend turns into FieldValue. Models and screens use these so
/// they never import cloud_firestore (and so models stay testable without Firebase).
enum FieldOp {
  /// FieldValue.serverTimestamp(): needed for liveGames.hbAt (the rules require hbAt == request.time) and
  /// users.createdAt / courts.createdAt.
  serverTimestamp,

  /// FieldValue.delete(): remove a field on update / merge-set
  delete,
}

/// One write of a batch
sealed class WriteOp {
  const WriteOp(this.path);

  /// Full document path, e.g. `sessions/abc`
  final String path;
}

class SetOp extends WriteOp {
  const SetOp(super.path, this.data, {this.merge = false});
  final Map<String, dynamic> data;
  final bool merge;
}

class UpdateOp extends WriteOp {
  const UpdateOp(super.path, this.fields);

  /// Field -> value. A dotted key ("tokens.abc") updates a nested field, [FieldOp.delete] removes one.
  final Map<String, dynamic> fields;
}

class DeleteOp extends WriteOp {
  const DeleteOp(super.path);
}

/// What actually talks to Firestore for writes. The only implementation is `FirebaseWriteBackend`.
/// Tests use a recording fake.
abstract class WriteBackend {
  /// A new auto id for [collectionPath] (no write happens)
  String newId(String collectionPath);

  /// Commit all ops atomically (a batch). One op is a one-op batch.
  Future<void> commit(List<WriteOp> ops);

  /// Create [path] only if it does not exist yet (a transaction). Returns false when it was already there.
  /// Used for matches with a fixed id: a game saved twice is one match.
  Future<bool> createIfAbsent(String path, Map<String, dynamic> data);
}
