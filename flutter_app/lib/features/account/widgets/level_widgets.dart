import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';

/// css .lv-* colours
Color levelColor(Level l) => switch (l) {
      Level.bg => const Color(0xFF64748B),
      Level.n => const Color(0xFF0D9488),
      Level.s => const Color(0xFF2563EB),
      Level.p => const Color(0xFF7C3AED),
      Level.cl => const Color(0xFFD97706),
      Level.ba => const Color(0xFFDC2626),
    };

/// js levelBadgeHtml
class LevelBadge extends StatelessWidget {
  const LevelBadge({super.key, required this.level, this.small = true});
  final Level? level;
  final bool small;
  @override
  Widget build(BuildContext context) {
    final l = level;
    if (l == null) return const SizedBox.shrink();
    return Tooltip(
      message: t('lvName_${l.wire}'),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: small ? 6 : 9, vertical: small ? 1 : 3),
        decoration: BoxDecoration(color: levelColor(l), borderRadius: BorderRadius.circular(8)),
        child: Text(l.short, style: TextStyle(color: Colors.white, fontSize: small ? 11 : 13, fontWeight: FontWeight.w800)),
      ),
    );
  }
}

/// js levelButtonsHtml: six buttons, tap again to clear, a hint with the level name and a link to the guide
class LevelPicker extends StatelessWidget {
  const LevelPicker({super.key, required this.selected, required this.onChanged});
  final Level? selected;
  final ValueChanged<Level?> onChanged;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final l in Level.values)
          GestureDetector(
            key: ValueKey('level_${l.wire}'),
            onTap: () => onChanged(selected == l ? null : l),
            child: Container(
              width: 52,
              padding: const EdgeInsets.symmetric(vertical: 9),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected == l ? levelColor(l) : tk.chipBg,
                borderRadius: BorderRadius.circular(Gs.rMd),
                border: Border.all(color: selected == l ? levelColor(l) : tk.border),
              ),
              child: Text(l.short, style: TextStyle(fontWeight: FontWeight.w800, color: selected == l ? Colors.white : tk.text)),
            ),
          ),
      ]),
      const SizedBox(height: 6),
      Text.rich(TextSpan(children: [
        if (selected != null) TextSpan(text: '${t('lvName_${selected!.wire}')} - ${t('lvDesc_${selected!.wire}')} · ', style: TextStyle(fontWeight: FontWeight.w600, color: tk.textSecondary)),
        TextSpan(text: t('levelGuideLink'), style: TextStyle(color: tk.accent, decoration: TextDecoration.underline)),
      ]), style: const TextStyle(fontSize: 12)),
      Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: () => showLevelGuide(context), child: Text(t('levelGuideTitle')))),
    ]);
  }
}

/// js showLevelGuide: the level table as a sheet
Future<void> showLevelGuide(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) {
        final tk = AppTokens.of(c);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(t('levelGuideTitle'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17))),
                IconButton(onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close), tooltip: t('close')),
              ]),
              for (final l in Level.values)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    LevelBadge(level: l, small: false),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t('lvName_${l.wire}'), style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(t('lvDesc_${l.wire}'), style: TextStyle(fontSize: 13, color: tk.textSecondary)),
                    ])),
                  ]),
                ),
              Padding(padding: const EdgeInsets.only(top: 8), child: Text(t('levelGuideNote'), style: TextStyle(fontSize: 12, color: tk.textMuted))),
            ]),
          ),
        );
      },
    );
