import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import '../logic/lock_logic.dart';
import 'account_prefs.dart';

/// Seam over local_auth (Face ID / Touch ID / fingerprint). Local presence check only: nothing leaves the phone.
abstract class DeviceAuth {
  /// Does this device have a biometric or a device passcode check?
  Future<bool> available();

  /// Shows the system prompt. Returns null on success, else an error name ('cancelled', 'failed', ...).
  Future<String?> authenticate(String reason);
}

class LocalDeviceAuth implements DeviceAuth {
  final LocalAuthentication _a = LocalAuthentication();

  @override
  Future<bool> available() async {
    try {
      return await _a.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> authenticate(String reason) async {
    try {
      final ok = await _a.authenticate(localizedReason: reason);
      return ok ? null : 'cancelled';
    } catch (e) {
      final s = e.toString();
      return s.contains('userCanceled') || s.contains('cancel') ? 'cancelled' : 'failed';
    }
  }
}

final deviceAuthProvider = Provider<DeviceAuth>((ref) => LocalDeviceAuth());

final lockAvailableProvider = FutureProvider<bool>((ref) => ref.watch(deviceAuthProvider).available());

class LockState {
  const LockState({this.locked = false, this.fails = 0, this.message = '', this.config});
  final bool locked;
  final int fails;
  final String message;
  final LockConfig? config;

  LockState copyWith({bool? locked, int? fails, String? message, LockConfig? config, bool clearConfig = false}) =>
      LockState(locked: locked ?? this.locked, fails: fails ?? this.fails, message: message ?? this.message, config: clearConfig ? null : (config ?? this.config));
}

/// js applock.js: the lock setting, the lock screen state and the unlock calls.
class LockController extends Notifier<LockState> {
  DateTime? _hiddenAt;
  bool _busy = false;

  AccountPrefs get _prefs => ref.read(accountPrefsProvider);

  @override
  LockState build() {
    final cfg = _prefs.lock;
    // Cold start: a stored lock shows the screen at once
    return LockState(locked: cfg != null, config: cfg);
  }

  /// js lockOnAuth: signed out or another person drops the old lock
  void onAuth(String? uid) {
    final cfg = _prefs.lock;
    if (cfg != null && !lockApplies(cfg, uid)) {
      _prefs.clearLock();
      state = const LockState();
    }
  }

  void onHidden(DateTime now) {
    if (_busy || state.locked) return;
    _hiddenAt = now;
  }

  void onResumed(DateTime now, String? uid) {
    if (_busy) return;
    if (lockDue(_prefs.lock, uid, _hiddenAt, now)) state = state.copyWith(locked: true, fails: 0, message: '');
  }

  /// js lockToggle: turn on = one successful check, then save
  Future<String?> enable(String uid, String reason) async {
    _busy = true;
    final err = await ref.read(deviceAuthProvider).authenticate(reason);
    _busy = false;
    if (err != null) return err;
    final cfg = LockConfig(uid: uid, after: lockAfterDefault);
    await _prefs.saveLock(cfg);
    _hiddenAt = null;
    state = state.copyWith(config: cfg, locked: false);
    return null;
  }

  /// js lockToggle off: ask the check first, then clear
  Future<String?> disable(String reason) async {
    _busy = true;
    final err = await ref.read(deviceAuthProvider).authenticate(reason);
    _busy = false;
    if (err != null) return err;
    await _prefs.clearLock();
    state = const LockState();
    return null;
  }

  Future<void> setAfter(int minutes) async {
    final c = _prefs.lock;
    if (c == null || !lockAfterChoices.contains(minutes)) return;
    final n = LockConfig(uid: c.uid, after: minutes);
    await _prefs.saveLock(n);
    state = state.copyWith(config: n);
  }

  /// js lockUnlock
  Future<void> unlock(String reason) async {
    if (_busy) return;
    _busy = true;
    final err = await ref.read(deviceAuthProvider).authenticate(reason);
    _busy = false;
    if (err == null) {
      _hiddenAt = null;
      state = state.copyWith(locked: false, fails: 0, message: '');
    } else {
      state = state.copyWith(fails: state.fails + 1, message: err);
    }
  }

  /// js lockResetSignIn / lockSignOut: the lock goes with the sign-out
  Future<void> clearAndUnlock() async {
    await _prefs.clearLock();
    state = const LockState();
  }
}

final lockControllerProvider = NotifierProvider<LockController, LockState>(LockController.new);
