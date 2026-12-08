import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../data/write_guard.dart';
import '../i18n/i18n.dart';
import '../theme/app_tokens.dart';
import '../theme/gs_extras.dart';
import '../theme/gs_text.dart';
import '../ui/ui.dart';

/// Shared widgets and helpers of every package (one copy; the packages had TEMP copies of toast and askYes).

/// The messenger of the whole app: a toast can be shown without a BuildContext (the write-refused safety net).
final GlobalKey<ScaffoldMessengerState> gsMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// js showToast
void gsToast(BuildContext context, String message, {Duration duration = const Duration(seconds: 3)}) {
  final m = ScaffoldMessenger.maybeOf(context) ?? gsMessengerKey.currentState;
  m?.hideCurrentSnackBar();
  m?.showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating, duration: duration));
}

/// js askYes / askConfirm: the web ask sheet (`.sheet.ask`): round icon (trash red / warning orange / question accent), title 17,
/// optional detail chip and body, then a full-width yes button (danger = red) and a plain "cancel" text button under it. true = confirmed.
Future<bool> askYes(BuildContext context, String message, {bool danger = false, bool warn = false, String? yes, String? no, String? body, String? detail}) async {
  final r = await showGsSheet<bool>(
    context,
    builder: (c) {
      final k = AppTokens.of(c);
      final b = Theme.of(c).brightness;
      final fg = danger ? k.dangerText(b) : (warn ? k.orange : k.accentText(b));
      final bg = danger ? const Color(0x29EF4444) : (warn ? const Color(0x2EF59E0B) : k.accent.withValues(alpha: .16));
      return GsSheet(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(
            child: Container(
              width: 60,
              height: 60,
              margin: const EdgeInsets.only(top: 6, bottom: 12),
              decoration: BoxDecoration(shape: BoxShape.circle, color: bg),
              alignment: Alignment.center,
              child: GsIcon(danger ? 'trash' : (warn ? 'warning' : 'question'), size: 28, color: fg),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(message, textAlign: TextAlign.center, style: GsText.sheetTitle.copyWith(fontSize: 17, height: 1.35, color: k.text)),
          ),
          if (detail != null)
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(color: k.chipBg, borderRadius: BorderRadius.circular(999), border: Border.all(color: k.controlBorder)),
                child: Text(detail, style: GsText.formLabel.copyWith(color: k.text)),
              ),
            ),
          if (body != null)
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(body, textAlign: TextAlign.center, style: GsText.body.copyWith(color: k.textSecondary, height: 1.45))),
          const SizedBox(height: 20),
          if (danger)
            // css `.ask-btns .btn-danger`: solid #dc2626, 50 high, radius 14, 16/700 white
            GsPressable(
              onTap: () => Navigator.pop(c, true),
              semanticLabel: yes ?? t('confirm'),
              child: Container(
                height: 50,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: const Color(0xFFDC2626), borderRadius: BorderRadius.circular(14)),
                child: Text(yes ?? t('confirm'), style: GsText.btn.copyWith(color: Colors.white)),
              ),
            )
          else
            GsButton(label: yes ?? t('confirm'), onPressed: () => Navigator.pop(c, true)),
          const SizedBox(height: 8),
          GsButton(label: no ?? t('cancel'), kind: GsButtonKind.ghost, onPressed: () => Navigator.pop(c, false)),
        ]),
      );
    },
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
