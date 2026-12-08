import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/gs_text.dart';
import '../theme/type_scale.dart';
import 'gs_pressable.dart';

/// css `.seg` (theme / language pickers) and the `.dash-tab` row: a --surface track (1px --border, radius 12, padding 4,
/// gap 4) holding equal buttons; the active one is --primary with white text.
/// [tabs] true = the `.dash-tab` look (radius 10, padding 8x12, 13/500, muted when idle).
class GsSegmented<T> extends StatelessWidget {
  const GsSegmented({super.key, required this.options, required this.value, required this.onChanged, this.tabs = false});

  /// value -> label
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool tabs;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(Gs.rMd),
        border: Border.all(color: t.border, width: Gs.bw),
      ),
      child: Row(children: [
        for (final e in options.entries) ...[
          if (e.key != options.keys.first) const SizedBox(width: 4),
          Expanded(child: _Seg(label: e.value, active: e.key == value, tabs: tabs, onTap: () => onChanged(e.key))),
        ],
      ]),
    );
  }
}

class _Seg extends StatelessWidget {
  const _Seg({required this.label, required this.active, required this.tabs, required this.onTap});

  final String label;
  final bool active;
  final bool tabs;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppTokens.of(context);
    final base = tabs ? GsText.tab : GsText.seg;
    final fg = active ? Colors.white : (tabs ? t.textMuted : t.textSecondary);
    return GsPressable(
      onTap: onTap,
      semanticLabel: label,
      child: AnimatedContainer(
        duration: Gs.dur,
        alignment: Alignment.center,
        padding: tabs ? const EdgeInsets.symmetric(horizontal: Gs.s3, vertical: Gs.s2) : const EdgeInsets.symmetric(horizontal: Gs.s2, vertical: 9),
        decoration: BoxDecoration(color: active ? t.primary : Colors.transparent, borderRadius: BorderRadius.circular(tabs ? Gs.rInput : Gs.rSeg)),
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: base.copyWith(color: fg, fontWeight: active && tabs ? FontWeight.w600 : base.fontWeight)),
      ),
    );
  }
}
