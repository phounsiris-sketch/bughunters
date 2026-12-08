import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../data/write_guard.dart';
import '../i18n/i18n.dart';
import '../theme/app_tokens.dart';

/// Shared widgets and helpers of every package (one copy; the packages had TEMP copies of toast and askYes).

/// The messenger of the whole app: a toast can be shown without a BuildContext (the write-refused safety net).
final GlobalKey<ScaffoldMessengerState> gsMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// js showToast
void gsToast(BuildContext context, String message, {Duration duration = const Duration(seconds: 3)}) {
  final m = ScaffoldMessenger.maybeOf(context) ?? gsMessengerKey.currentState;
  m?.hideCurrentSnackBar();
  m?.showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating, duration: duration));
}

/// js askYes: a confirm dialog. true = confirmed.
Future<bool> askYes(BuildContext context, String message, {bool danger = false, String? yes}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('cancel'))),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: AppTokens.of(c).red) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(yes ?? t('confirm')),
        ),
      ],
    ),
  );
  return r == true;
}

/// Safety net for a write that nobody caught: shows the read-only toast instead of failing silently.
/// Call once from main(); returns true (handled) only for refused writes, everything else goes on to the next handler.
void installWriteRefusedNet() {
  final previous = PlatformDispatcher.instance.onError;
  PlatformDispatcher.instance.onError = (error, stack) {
    if (isWriteRefused(error)) {
      gsMessengerKey.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(writeRefusedText()), behavior: SnackBarBehavior.floating));
      return true;
    }
    return previous?.call(error, stack) ?? false;
  };
}
