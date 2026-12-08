import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../_contracts.dart';
import 'ps_ui.dart';
import '../logic/push_contract.dart';
import '../providers.dart';
import '../strings.dart';

/// Settings row "Notifications" with a switch (js pushSettingsRows). Embedded by P1 in Settings.
/// On: asks the permission, saves this phone's token into pushTokens/{uid}.tokens. Off: removes it.
class PushSettingsTile extends ConsumerWidget {
  const PushSettingsTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(pushOnProvider);
    final tk = AppTokens.of(context);
    return GsCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: PsSwitchRow(
        leading: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: tk.chipBg, borderRadius: BorderRadius.circular(Gs.rMd)),
          child: GsIcon('bell', size: 22, color: tk.accent),
        ),
        title: t('pushTitle'),
        subtitle: t(on ? 'pushOn' : 'pushHintShort'),
        value: on,
        onChanged: (v) async {
          final n = ref.read(pushOnProvider.notifier), lang = I18n.instance.lang;
          try {
            if (v) {
              final ok = await n.turnOn(lang);
              if (!ok && context.mounted) showToast(context, tx('fl_p6_pushDenied'));
            } else {
              await n.turnOff();
            }
          } catch (e) {
            if (context.mounted) showToast(context, errorText(e));
          }
        },
      ),
    );
  }
}

/// Put this once above the router's pages (for example around the shell child). Routes notification taps: app killed
/// (getInitialMessage), background (onMessageOpenedApp) and foreground local banners. `route: group` switches group first.
class PushTapRouter extends ConsumerStatefulWidget {
  const PushTapRouter({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<PushTapRouter> createState() => _PushTapRouterState();
}

class _PushTapRouterState extends ConsumerState<PushTapRouter> {
  StreamSubscription<void>? _sub;

  @override
  void initState() {
    super.initState();
    // Only when push was switched on on this phone: nothing is started for people who never enabled it
    if (ref.read(pushOnProvider)) {
      ref.read(pushServiceProvider).attachTapRouting(_open).then((s) => _sub = s, onError: (_) {});
    }
  }

  void _open(PushTarget t) {
    if (!mounted) return;
    if (t.switchGroupId != null) ref.read(selectedGroupIdProvider.notifier).select(t.switchGroupId);
    GoRouter.of(context).go(t.path);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
