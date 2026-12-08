import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/gs_extras.dart';
import '../theme/gs_text.dart';
import '../theme/type_scale.dart';
import 'gs_icon.dart';
import 'gs_text_util.dart';

/// css `.section-title` (margin 4 2 8) and `.card-title` (inside a card, margin-bottom 12):
/// 12 px, 700, letter-spacing 1, UPPERCASE, accent colour. Lao text is not uppercased or spaced.
class GsSectionTitle extends StatelessWidget {
  const GsSectionTitle(this.text, {super.key, this.card = false, this.trailing, this.icon});

  /// glyph name: drawn as the icon-style plate (24 px) before the title, like the web card titles
  final String? icon;

  final String text;

  /// true = the `.card-title` spacing (bottom 12, no side margin)
  final bool card;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final lao = hasLao(text);
    final style = (lao ? GsText.lao(GsText.cardTitle) : GsText.cardTitle).copyWith(color: t.accentText(Theme.of(context).brightness));
    final label = Text(lao ? text : text.toUpperCase(), style: style);
    final title = icon == null ? label : Row(children: [GsIcon.auto(icon!, size: 14), const SizedBox(width: 10), Expanded(child: label)]);
    return Padding(
      padding: card ? const EdgeInsets.only(bottom: Gs.s3) : const EdgeInsets.fromLTRB(2, 4, 2, Gs.s2),
      child: trailing == null ? title : Row(children: [Expanded(child: title), trailing!]),
    );
  }
}
