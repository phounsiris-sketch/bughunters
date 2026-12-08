import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/gs_extras.dart';
import '../theme/gs_text.dart';
import '../theme/type_scale.dart';

/// css `.sheet` bottom sheet: --card, radius 22 22 0 0, padding 10 18 18 (+ safe area), max-width 520, text centred,
/// grab handle 40x4 radius 2 in --border (margin-bottom 12), scrim rgba(0,0,0,.5), slides up 300ms `--ease-out`.
/// Content slots: [title] 16/700, [big] 34/800 accent, [body] 13 muted, [child] free content, [actions] 2-column grid
/// of 48 px buttons (`.sheet-btns`).
/// [useRootNavigator] defaults to true like the web: a sheet covers the header and the bottom bar of the shell.
Future<T?> showGsSheet<T>(BuildContext context, {required WidgetBuilder builder, bool useRootNavigator = true}) {
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    isScrollControlled: true,
    useSafeArea: false,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x80000000),
    constraints: const BoxConstraints(maxWidth: 520),
    sheetAnimationStyle: const AnimationStyle(duration: Gs.dur, reverseDuration: Duration(milliseconds: 160), curve: Gs.easeOut),
    builder: builder,
  );
}

class GsSheet extends StatelessWidget {
  const GsSheet({super.key, this.title, this.big, this.body, this.child, this.actions, this.align = CrossAxisAlignment.center});

  final String? title;
  final String? big;
  final String? body;
  final Widget? child;

  /// 1 or 2 buttons (use GsButton); laid out in a 2-column grid like `.sheet-btns`
  final List<Widget>? actions;
  final CrossAxisAlignment align;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final mq = MediaQuery.of(context);
    return Container(
      width: double.infinity,
      constraints: BoxConstraints(maxHeight: mq.size.height * 0.9),
      padding: EdgeInsets.fromLTRB(18, 10, 18, 18 + mq.padding.bottom + mq.viewInsets.bottom),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(Gs.rSheet)),
      ),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: align, children: [
          Center(child: Container(width: 40, height: 4, margin: const EdgeInsets.only(bottom: Gs.s3), decoration: BoxDecoration(color: t.border, borderRadius: BorderRadius.circular(2)))),
          if (title != null) Text(title!, textAlign: TextAlign.center, style: GsText.sheetTitle.copyWith(color: t.text)),
          if (big != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(big!, textAlign: TextAlign.center, style: GsText.sheetBig.copyWith(color: t.accentText(Theme.of(context).brightness))),
            ),
          if (body != null) Text(body!, textAlign: TextAlign.center, style: GsText.sheetBody.copyWith(color: t.textMuted)),
          ?child,
          if (actions != null && actions!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 18),
              child: IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (var i = 0; i < actions!.length; i++) ...[if (i > 0) const SizedBox(width: Gs.formGap), Expanded(child: actions![i])],
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}
