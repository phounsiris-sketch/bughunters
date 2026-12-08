import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/core.dart';
import '../logic/auth_logic.dart';
import '../logic/lock_logic.dart';

/// Local keys of the account package (the web localStorage keys, same names)
class AccKeys {
  AccKeys._();
  static const pendingProfile = 'pendingProfile';
  static String mailMark(String kind) => 'godsmash_mail_$kind';
  static String needSub(String uid) => 'godsmash_needsub_$uid';
  static String sub(String uid) => 'godsmash_sub_$uid';
  static const pendingJoin = 'pendingJoin';
  static const settingsTab = 'settingsTab';
}

/// Account state kept on this phone
class AccountPrefs {
  AccountPrefs(this._p);
  final SharedPreferences _p;

  PendingProfile? get pending {
    final raw = _p.getString(AccKeys.pendingProfile);
    if (raw == null) return null;
    try {
      return PendingProfile.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<void> setPending(PendingProfile p) => _p.setString(AccKeys.pendingProfile, jsonEncode(p.toJson()));
  Future<void> clearPending() => _p.remove(AccKeys.pendingProfile);

  int mailMark(String kind) => _p.getInt(AccKeys.mailMark(kind)) ?? 0;
  Future<void> markMail(String kind, DateTime now) => _p.setInt(AccKeys.mailMark(kind), now.millisecondsSinceEpoch);
  int mailWaitLeft(String kind, DateTime now) => mailWait(mailMark(kind), now);

  // subscription (mock): only the phone remembers it, nothing is charged
  bool subNeeded(String uid) => _p.getString(AccKeys.needSub(uid)) == '1';
  Future<void> markSubNeeded(String uid) => _p.setString(AccKeys.needSub(uid), '1');
  Map<String, dynamic>? subActive(String uid) {
    final s = _p.getString(AccKeys.sub(uid));
    if (s == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(s) as Map);
    } catch (_) {
      return null;
    }
  }

  Future<void> payMock(String uid, String plan, String method, DateTime now) async {
    await _p.setString(AccKeys.sub(uid), jsonEncode({'plan': plan, 'method': method, 'paidAt': now.millisecondsSinceEpoch, 'mock': true}));
    await _p.remove(AccKeys.needSub(uid));
  }

  // invite link kept through sign-up
  String? get pendingJoin => _p.getString(AccKeys.pendingJoin);
  Future<void> setPendingJoin(String v) => _p.setString(AccKeys.pendingJoin, v);
  Future<void> clearPendingJoin() => _p.remove(AccKeys.pendingJoin);

  // app lock
  LockConfig? get lock => LockConfig.parse(_p.getString(lockPrefKey));
  Future<void> saveLock(LockConfig c) => _p.setString(lockPrefKey, c.toRaw());
  Future<void> clearLock() => _p.remove(lockPrefKey);

  String get settingsTab => _p.getString(AccKeys.settingsTab) ?? 'players';
  Future<void> setSettingsTab(String v) => _p.setString(AccKeys.settingsTab, v);
}

final accountPrefsProvider = Provider<AccountPrefs>((ref) => AccountPrefs(ref.watch(sharedPrefsProvider)));
