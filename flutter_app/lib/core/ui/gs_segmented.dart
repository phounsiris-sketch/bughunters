import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/gs_text.dart';
import '../theme/type_scale.dart';
import 'gs_pressable.dart';

/// Size of a segmented control.
///  - normal = css `.seg-btn` 13/600, padding 9 x 8
///  - label  = the larger label text of wrapping option rows (15/600, padding 9 x 12)
///  - small  = css `.seg.ls-seg-sm`: track padding 3, gap 2, buttons 36 high, 12/600
enum GsSegSize { normal, label, small }

/// css `.seg` (theme / language pickers) and the `.dash-tab` row: a --surface track (1px --border, radius 12, padding 4,
/// gap 4) holding equal buttons; the active one is --primary with white text.
/// [tabs] true = the `.dash-tab` look (radius 10, padding 8x12, 13/500, muted when idle).
/// [grow] segments grow with their label (css flex 1 1 auto) instead of being equal; [wrap] lets options flow onto more lines
/// (css `.seg-wrap`); [tooltips] / [itemKeys] attach a tooltip or a Key to one option.
class GsSegmented<T> extends StatelessWidget {
  const GsSegmented({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.tabs = false,
    this.size = GsSegSize.normal,
    this.grow = false,
    this.wrap = false,
    this.tooltips,
    this.itemKeys,
  });

  /// value -> label
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool tabs;
  final GsSegSize size;
  final bool grow;
  final bool wrap;
  final Map<T, String>? tooltips;
  final Map<T, Key>? itemKeys;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final small = size == GsSegSize.small;
    final gap = small ? 2.0 : 4.0;
    Widget seg(MapEntry<T, String> e) {
      Widget w = _Seg(label: e.value, active: e.key == value, tabs: tabs, size: size, onTap: () => onChanged(e.key), key: itemKeys?[e.key]);
      final tip = tooltips?[e.key];
      return tip == null ? w : Tooltip(message: tip, child: w);
    }

    final Widget body;
    if (wrap) {
      body = SizedBox(
        width: double.infinity,
        child: Wrap(alignment: WrapAlignment.spaceEvenly, runSpacing: gap, spacing: gap, children: [for (final e in options.entries) seg(e)]),
      );
    } else {
      body = Row(children: [
        for (final e in options.entries) ...[
          if (e.key != options.keys.first) SizedBox(width: gap),
          Expanded(flex: grow ? (e.value.runes.length < 4 ? 4 : e.value.runes.length) : 1, child: seg(e)),
        ],
      ]);
    }
    return Container(
      padding: EdgeInsets.all(small ? 3 : 4),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(Gs.rMd),
        border: Border.all(color: t.border, width: Gs.bw),
      ),
      child: body,
    );
  }
}

class _Seg extends StatelessWidget {
  const _Seg({super.key, required this.label, required this.active, required this.tabs, required this.size, required this.onTap});

  final String label;
  final bool active;
  final bool tabs;
  final GsSegSize size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    var base = tabs ? GsText.tab : GsText.seg;
    var pad = tabs ? const EdgeInsets.symmetric(horizontal: Gs.s3, vertical: Gs.s2) : const EdgeInsets.symmetric(horizontal: Gs.s2, vertical: 9);
    if (size == GsSegSize.label) {
      base = base.copyWith(fontSize: Gs.tMd - 2);
      pad = const EdgeInsets.symmetric(horizontal: 12, vertical: 9);
    } else if (size == GsSegSize.small) {
      base = base.copyWith(fontSize: 12);
      pad = const EdgeInsets.symmetric(horizontal: 2, vertical: 8);
    }
    final fg = active ? Colors.white : (tabs ? t.textMuted : t.textSecondary);
    return Semantics(
      button: true,
      selected: active,
      child: GsPressable(
        onTap: onTap,
        semanticLabel: label,
        child: AnimatedContainer(
          duration: Gs.dur,
          alignment: Alignment.center,
          constraints: size == GsSegSize.small ? const BoxConstraints(minHeight: 36) : null,
          padding: pad,
          decoration: BoxDecoration(color: active ? t.primary : Colors.transparent, borderRadius: BorderRadius.circular(tabs ? Gs.rInput : Gs.rSeg)),
          child: Text(label, maxLines: size == GsSegSize.label ? null : 1, overflow: TextOverflow.ellipsis, style: base.copyWith(color: fg, fontWeight: active && tabs ? FontWeight.w600 : base.fontWeight)),
        ),
      ),
    );
  }
}
