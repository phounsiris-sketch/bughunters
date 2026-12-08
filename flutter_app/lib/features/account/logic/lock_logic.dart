/// js/applock.js pure logic (v280, v282), kept for the local_auth lock. The web stored a WebAuthn credential id;
/// here the stored value is the uid and the "lock after" choice. Nothing leaves the phone.
library;

import 'dart:convert';

const List<int> lockAfterChoices = [0, 5, 30];
const int lockAfterDefault = 5;
const String lockPrefKey = 'godsmash_lock_v1';

class LockConfig {
  const LockConfig({required this.uid, required this.after});
  final String uid;

  /// minutes; 0 = every open
  final int after;

  String toRaw() => jsonEncode({'uid': uid, 'after': after});

  /// js lockParse: anything malformed counts as no lock
  static LockConfig? parse(String? raw) {
    if (raw == null) return null;
    try {
      final o = jsonDecode(raw);
      if (o is Map && o['uid'] is String && (o['uid'] as String).isNotEmpty && lockAfterChoices.contains(o['after'])) {
        return LockConfig(uid: o['uid'] as String, after: o['after'] as int);
      }
    } catch (_) {}
    return null;
  }
}

/// js lockApplies: a stored lock still applies to the signed-in uid
bool lockApplies(LockConfig? lock, String? uid) => lock != null && uid != null && lock.uid == uid;

/// js lockDue: back from the background; lock when hidden at least `after` minutes (0 = any hide). Never hidden = no lock.
bool lockDue(LockConfig? lock, String? uid, DateTime? hiddenAt, DateTime now) {
  if (lock == null || uid == null || lock.uid != uid || hiddenAt == null) return false;
  return lock.after == 0 || now.difference(hiddenAt).inMilliseconds >= lock.after * 60000;
}
