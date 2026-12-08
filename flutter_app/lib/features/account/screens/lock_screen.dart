import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../data/auth_api.dart';
import '../state/lock_controller.dart';
import '../widgets/gs_widgets.dart';

/// Route `lock` and the overlay of [AccountGate]: Face ID / fingerprint lock screen (js lockShow)
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key, this.auto = true});

  /// one automatic try when the screen opens (js v282)
  final bool auto;
  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  bool _autoTried = false;

  @override
  void initState() {
    super.initState();
    if (widget.auto) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted || _autoTried) return;
        _autoTried = true;
        await ref.read(lockControllerProvider.notifier).unlock(t('lockedSub'));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final st = ref.watch(lockControllerProvider);
    final ctl = ref.read(lockControllerProvider.notifier);
    final msg = switch (st.message) {
      '' => '',
      'cancelled' => t('lockCancelled'),
      _ => t('lockFailed'),
    };
    return Scaffold(
      backgroundColor: tk.bg,
      body: SafeArea(
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 96, height: 96, decoration: BoxDecoration(color: tk.primary, borderRadius: BorderRadius.circular(24)), child: const Icon(Icons.sports_tennis, color: Colors.white, size: 52)),
            const SizedBox(height: 16),
            Text('Godsmash', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: tk.text)),
            const SizedBox(height: 6),
            Text(t('lockedSub'), style: TextStyle(color: tk.textSecondary)),
            const SizedBox(height: 28),
            FilledButton.icon(
              key: const ValueKey('lockUnlock'),
              onPressed: () => ctl.unlock(t('lockedSub')),
              icon: const Icon(Icons.face_unlock_outlined),
              label: Text(t('lockUnlock')),
            ),
            if (msg.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Text(msg, key: const ValueKey('lockMsg'), style: TextStyle(color: tk.red))),
            if (st.fails >= 2)
              TextButton(
                key: const ValueKey('lockReset'),
                onPressed: () async {
                  if (await askYes(context, t('lockResetAsk'), yes: t('lockResetYes'))) {
                    await ctl.clearAndUnlock();
                    await ref.read(authApiProvider).signOut();
                  }
                },
                child: Text(t('lockReset')),
              ),
            TextButton(
              onPressed: () async {
                if (await askYes(context, t('confirmSignOut'), yes: t('logout'))) {
                  await ctl.clearAndUnlock();
                  await ref.read(authApiProvider).signOut();
                }
              },
              child: Text(t('logout')),
            ),
          ]),
        ),
      ),
    );
  }
}
