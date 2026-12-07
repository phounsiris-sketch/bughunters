import 'field_utils.dart';

/// Base of every Firestore document model.
///
/// Design: a model is a typed VIEW over the raw map. The raw map is kept whole, so
///  - fields the web adds later are never lost (a read-modify-write keeps them), and
///  - [toMap] never contains a key that was not in the data, which matters because several
///    firestore.rules use strict `hasOnly` key lists (users.health, userPrivate.mine, hallOfFame,
///    liveGames.scorer). To write a change use [merged] and write only that partial map with
///    the repository `update` (so `changed().hasOnly([...])` rules hold).
abstract class GsDoc {
  GsDoc(this.id, Map<String, dynamic> raw) : _raw = deepCopy(raw) as Map<String, dynamic>;

  /// Firestore document id (empty for a doc that is not saved yet)
  final String id;
  final Map<String, dynamic> _raw;

  /// Read-only view of the raw map (do not mutate; use [toMap] for a copy)
  Map<String, dynamic> get raw => Map<String, dynamic>.unmodifiable(_raw);

  /// A deep copy of the data, exactly the fields that were read (plus nothing).
  Map<String, dynamic> toMap() => deepCopy(_raw) as Map<String, dynamic>;

  /// The data with [changes] applied on top (a map, not a model: write it with the repository).
  Map<String, dynamic> merged(Map<String, dynamic> changes) => {...toMap(), ...changes};

  @override
  String toString() => '$runtimeType($id, $_raw)';
}
