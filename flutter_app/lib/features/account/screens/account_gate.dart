import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../data/account_service.dart';
import '../logic/auth_logic.dart';
import '../state/account_prefs.dart';
import '../state/lock_controller.dart';
import '../state/providers.dart';
import 'auth_screens.dart';
import 'lock_screen.dart';

/// Wrap the router with this in `MaterialApp.router(builder: (c, child) => AccountGate(child: child))`.
///
/// It draws, above the app, what the web does before the dashboard opens (js initAuth / _afterSignIn / subGate):
///  1. signed in but the e-mail is not verified -> "Check your email" (and writes the profile from the register form)
///  2. verified, no users/{uid} doc -> profile setup
///  3. a new account that has not picked a plan -> the (mock) subscription step
///  4. the Face ID / fingerprint lock (cold start, or back from the background)
/// Signed out is NOT handled here: core's router redirect sends signed-out people to /auth.
class AccountGate extends ConsumerStatefulWidget {
  const AccountGate({super.key, required this.child});
  final Widget? child;
  @override
  ConsumerState<AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends ConsumerState<AccountGate> with WidgetsBindingObserver {
  bool _creating = false;
  int _subTick = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    final ctl = ref.read(lockControllerProvider.notifier);
    final uid = ref.read(currentUidProvider);
    if (s == AppLifecycleState.hidden || s == AppLifecycleState.paused || s == AppLifecycleState.inactive) {
      ctl.onHidden(DateTime.now());
    } else if (s == AppLifecycleState.resumed) {
      ctl.onResumed(DateTime.now(), uid);
    }
  }

  /// js _createProfileFromPending: the register form name becomes the profile
  Future<void> _createFromPending(String uid, String email, PendingProfile p) async {
    if (_creating) return;
    _creating = true;
    try {
      final prefs = ref.read(accountPrefsProvider);
      await ref.read(accountServiceProvider).createProfile(uid, newProfileFields(email: email, name: p.name, phone: p.phone));
      await prefs.clearPending();
      await prefs.markSubNeeded(uid);
      ref.invalidate(myProfileProvider);
    } catch (_) {
      // refused or offline: the profile setup screen asks again
    } finally {
      _creating = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = widget.child ?? const SizedBox.shrink();
    final auth = ref.watch(authUserProvider);
    ref.listen(authUserProvider, (_, n) {
      if (n.hasValue) ref.read(lockControllerProvider.notifier).onAuth(n.value?.uid);
    });
    final user = auth.value;
    final lock = ref.watch(lockControllerProvider);
    // The gate sits above the router's Navigator, so each overlay page gets a Navigator of its own (dialogs need one)
    Widget own(Widget w) => Navigator(onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => w));
    Widget body = child;
    if (user != null) {
      final prefs = ref.watch(accountPrefsProvider);
      final email = user.email ?? '';
      if (!user.emailVerified) {
        final p = prefs.pending;
        // write the profile now so the name is not lost while waiting for the e-mail
        if (p != null && p.matches(user.email)) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _createFromPending(user.uid, email, p));
        }
        body = own(VerifyScreen(email: email));
      } else {
        final prof = ref.watch(myProfileProvider);
        if (prof.hasValue && prof.value == null) {
          final p = prefs.pending;
          if (p != null && p.matches(user.email)) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _createFromPending(user.uid, email, p));
            body = const CoreSplashScreen();
          } else {
            body = own(ProfileSetupScreen(uid: user.uid, email: email));
          }
        } else if (prof.hasValue && prefs.subNeeded(user.uid)) {
          body = own(PaywallScreen(key: ValueKey('paywall$_subTick'), uid: user.uid, onDone: () => setState(() => _subTick++)));
        }
      }
    }
    return Stack(children: [
      Positioned.fill(child: body),
      if (user != null && lock.locked && lock.config != null) Positioned.fill(child: own(const LockScreen())),
    ]);
  }
}
