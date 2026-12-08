import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/gs_text.dart';
import '../theme/type_scale.dart';
import 'gs_icon.dart';

/// css .form-select: a bordered r10 box with the chosen value and a chevron. [label] sits above (css .form-label).
class GsSelect<T> extends StatelessWidget {
  const GsSelect({super.key, required this.value, required this.items, required this.onChanged, this.label, this.leading, this.fieldKey});
  final T value;
  final List<(T, String)> items;
  final ValueChanged<T?> onChanged;
  final String? label;
  final Widget? leading;
  final Key? fieldKey;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final box = Container(
      constraints: const BoxConstraints(minHeight: 46),
      padding: const EdgeInsets.symmetric(horizontal: Gs.s3),
      decoration: BoxDecoration(color: k.inputBg, borderRadius: BorderRadius.circular(Gs.rInput), border: Border.all(color: k.controlBorder, width: Gs.bw)),
      child: Row(children: [
        if (leading != null) ...[leading!, const SizedBox(width: Gs.s3)],
        Expanded(
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              key: fieldKey,
              value: value,
              isExpanded: true,
              dropdownColor: k.card,
              borderRadius: BorderRadius.circular(Gs.rMenu),
              icon: Transform.rotate(angle: 1.5708, child: GsIcon('chevron', size: 18, color: k.textMuted)),
              style: GsText.body.copyWith(color: k.text, fontSize: 16, fontWeight: FontWeight.w600, fontFamily: Gs.fontFamily, fontFamilyFallback: Gs.fontFallback),
              items: [for (final i in items) DropdownMenuItem<T>(value: i.$1, child: Text(i.$2, maxLines: 1, overflow: TextOverflow.ellipsis))],
              onChanged: onChanged,
            ),
          ),
        ),
      ]),
    );
    if (label == null) return box;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(bottom: 4, left: 2), child: Text(label!, style: GsText.formLabel.copyWith(color: k.textMuted, fontWeight: FontWeight.w500))),
      box,
    ]);
  }
}
