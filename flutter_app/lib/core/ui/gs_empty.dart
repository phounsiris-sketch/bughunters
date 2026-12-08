import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/gs_text.dart';
import '../theme/type_scale.dart';
import 'gs_icon.dart';

/// css `.empty-state`: centred, padding 40 16; icon 48 at opacity .6, title 16/600, text 13 muted (margin 4 between).
class GsEmpty extends StatelessWidget {
  const GsEmpty({super.key, required this.title, this.text, this.icon = 'other', this.action});

  final String title;
  final String? text;

  /// GsIcon name
  final String icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Gs.s4, vertical: 40),
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Opacity(opacity: Gs.opEmptyIcon, child: GsIcon.auto(icon, size: 30, color: t.textMuted)),
          const SizedBox(height: Gs.s3),
          Text(title, textAlign: TextAlign.center, style: GsText.emptyTitle.copyWith(color: t.text)),
          if (text != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(text!, textAlign: TextAlign.center, style: GsText.emptyText.copyWith(color: t.textMuted))),
          if (action != null) Padding(padding: const EdgeInsets.only(top: Gs.s4), child: action),
        ]),
      ),
    );
  }
}
