import 'rule_keys.dart';
import 'write_guard.dart';
import 'write_ops.dart';

/// Every write of the app goes through here. Each method first asks the [WriteGuard] (so a live read-only
/// build fails with [LiveWriteBlocked] before anything reaches the backend) and then checks the strict rule
/// key lists ([RuleKeys]). All methods are async: a refusal is always a failed Future, never a sync throw.
class GuardedWriter {
  GuardedWriter(this.guard, this.backend);
  final WriteGuard guard;
  final WriteBackend backend;

  /// A new auto id for a collection (not a write, always allowed)
  String newId(String collectionPath) => backend.newId(collectionPath);

  /// Write a whole document (or merge into it)
  Future<void> setDoc(String path, Map<String, dynamic> data, {bool merge = false}) async {
    guard.check('set', path);
    RuleKeys.check(path, data);
    await backend.commit([SetOp(path, data, merge: merge)]);
  }

  /// Change only the fields given. Dotted keys ("tokens.abc") reach into maps; [FieldOp.delete] removes a field.
  Future<void> updateDoc(String path, Map<String, dynamic> fields) async {
    guard.check('update', path);
    RuleKeys.checkUpdate(path, fields);
    await backend.commit([UpdateOp(path, fields)]);
  }

  Future<void> deleteDoc(String path) async {
    guard.check('delete', path);
    await backend.commit([DeleteOp(path)]);
  }

  /// A new document with an auto id. Returns the id.
  Future<String> addDoc(String collectionPath, Map<String, dynamic> data) async {
    final id = backend.newId(collectionPath);
    await setDoc('$collectionPath/$id', data);
    return id;
  }

  /// Several writes as one atomic batch (e.g. trash entry + delete of the original)
  Future<void> commitBatch(List<WriteOp> ops) async {
    if (ops.isEmpty) return;
    for (final op in ops) {
      guard.check(switch (op) {
        SetOp() => 'set',
        UpdateOp() => 'update',
        DeleteOp() => 'delete',
      }, op.path);
      if (op is SetOp) RuleKeys.check(op.path, op.data);
      if (op is UpdateOp) RuleKeys.checkUpdate(op.path, op.fields);
    }
    await backend.commit(ops);
  }

  /// Create a document only when it does not exist (transaction). False = it was already there.
  Future<bool> createIfAbsent(String path, Map<String, dynamic> data) async {
    guard.check('createIfAbsent', path);
    RuleKeys.check(path, data);
    return backend.createIfAbsent(path, data);
  }
}
