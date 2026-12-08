import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../data/auth_api.dart';
import '../state/lock_controller.dart';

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
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gs.s4),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('\u{1F3F8}', style: TextStyle(fontSize: 56)),
                const SizedBox(height: 20),
                Text('Godsmash', style: TextStyle(fontSize: Gs.tXl - 4, fontWeight: FontWeight.w700, color: tk.text)),
                const SizedBox(height: Gs.s2),
                Text(t('lockedSub'), textAlign: TextAlign.center, style: GsText.body.copyWith(color: tk.textSecondary)),
                const SizedBox(height: 32),
                GsButton(key: const ValueKey('lockUnlock'), label: t('lockUnlock'), icon: 'lock', onPressed: () => ctl.unlock(t('lockedSub'))),
                if (msg.isNotEmpty) Padding(padding: const EdgeInsets.only(top: Gs.s3), child: Text(msg, key: const ValueKey('lockMsg'), textAlign: TextAlign.center, style: GsText.body.copyWith(color: tk.dangerText(Theme.of(context).brightness)))),
                if (st.fails >= 2)
                  Padding(
                    padding: const EdgeInsets.only(top: Gs.s2),
                    child: GsButton(
                      key: const ValueKey('lockReset'),
                      label: t('lockReset'),
                      kind: GsButtonKind.ghost,
                      onPressed: () async {
                        if (await askYes(context, t('lockResetAsk'), yes: t('lockResetYes'))) {
                          await ctl.clearAndUnlock();
                          await ref.read(authApiProvider).signOut();
                        }
                      },
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: Gs.s2),
                  child: GsButton(
                    label: t('logout'),
                    kind: GsButtonKind.ghost,
                    onPressed: () async {
                      if (await askYes(context, t('confirmSignOut'), yes: t('logout'))) {
                        await ctl.clearAndUnlock();
                        await ref.read(authApiProvider).signOut();
                      }
                    },
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
