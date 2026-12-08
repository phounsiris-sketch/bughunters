import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/gs_text.dart';
import '../theme/type_scale.dart';

/// css `.toast`: --accent fill, text #0a1628 14/600, padding 12 24, radius 12. Shown through the app's ScaffoldMessenger
/// (floating, centred). [undoLabel] + [onUndo] = the web undo toast (8 s).
void showGsToast(BuildContext context, String message, {String? undoLabel, VoidCallback? onUndo, Duration? duration, ScaffoldMessengerState? messenger}) {
  final m = messenger ?? ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  final t = AppTokens.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    behavior: SnackBarBehavior.floating,
    backgroundColor: t.accent,
    elevation: 0,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Gs.rMd)),
    margin: const EdgeInsets.fromLTRB(Gs.s4, 0, Gs.s4, 96), // clears the raised bottom nav bar
    padding: const EdgeInsets.symmetric(horizontal: Gs.s5, vertical: Gs.s3),
    duration: duration ?? (onUndo != null ? const Duration(seconds: 8) : const Duration(seconds: 3)),
    content: Text(message, textAlign: TextAlign.center, style: GsText.toast.copyWith(color: const Color(0xFF0A1628))),
    action: onUndo == null ? null : SnackBarAction(label: undoLabel ?? 'Undo', textColor: const Color(0xFF0A1628), onPressed: onUndo),
  ));
}
