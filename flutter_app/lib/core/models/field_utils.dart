/// Safe readers for Firestore maps. Firestore data is untyped and the web app is lax, so every
/// getter on a model goes through these and never throws on a missing or odd value.
library;

String asStr(Object? v, [String fallback = '']) => v is String ? v : fallback;

String? asStrOrNull(Object? v) => v is String ? v : null;

num? asNumOrNull(Object? v) => v is num ? v : null;

double asDouble(Object? v, [double fallback = 0]) => v is num ? v.toDouble() : fallback;

int asInt(Object? v, [int fallback = 0]) => v is num ? v.toInt() : fallback;

int? asIntOrNull(Object? v) => v is num ? v.toInt() : null;

bool asBool(Object? v, [bool fallback = false]) => v is bool ? v : fallback;

List<String> asStrList(Object? v) => v is List ? v.whereType<String>().toList() : <String>[];

List<int> asIntList(Object? v) => v is List ? v.whereType<num>().map((e) => e.toInt()).toList() : <int>[];

/// A copy of a map (null when [v] is not a map). Keys are stringified.
Map<String, dynamic>? asMapOrNull(Object? v) => v is Map ? deepCopy(v) as Map<String, dynamic> : null;

Map<String, dynamic> asMap(Object? v) => asMapOrNull(v) ?? <String, dynamic>{};

List<Map<String, dynamic>> asMapList(Object? v) =>
    v is List ? v.whereType<Map>().map((e) => deepCopy(e) as Map<String, dynamic>).toList() : <Map<String, dynamic>>[];

/// Deep copy of maps and lists (leaves stay as they are). Models copy on the way in and on the way out,
/// so nobody can change a model by changing a map they hold.
Object? deepCopy(Object? v) {
  if (v is Map) {
    return <String, dynamic>{for (final e in v.entries) e.key.toString(): deepCopy(e.value)};
  }
  if (v is List) return v.map(deepCopy).toList();
  return v;
}

/// The web stores times two ways: epoch milliseconds (`createdAt: Date.now()`) and server Timestamps
/// (courts.createdAt, liveGames.hbAt). The repository layer turns Timestamps into DateTime. This reads
/// both (and `{seconds, nanoseconds}` maps from JSON) into epoch milliseconds. Null when it is neither.
int? flexMillis(Object? v) {
  if (v is num) return v.toInt();
  if (v is DateTime) return v.millisecondsSinceEpoch;
  if (v is Map) {
    final s = v['seconds'] ?? v['_seconds'];
    if (s is num) {
      final ns = v['nanoseconds'] ?? v['_nanoseconds'];
      return s.toInt() * 1000 + (ns is num ? ns.toInt() ~/ 1000000 : 0);
    }
  }
  return null;
}

DateTime? flexTime(Object? v) {
  final ms = flexMillis(v);
  return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
}

/// Deep equality of two JSON-like values (maps, lists, scalars). Used by tests and by the write guard.
bool jsonEquals(Object? a, Object? b) {
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (!b.containsKey(k) || !jsonEquals(a[k], b[k])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!jsonEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}
