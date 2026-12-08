import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';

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
        decoration: BoxDecoration(color: levelColor(l), borderRadius: BorderRadius.circular(Gs.rSm)),
        child: Text(l.short, style: GsText.pill.copyWith(letterSpacing: 0, color: Colors.white, fontSize: small ? Gs.tXs : 13)),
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
          GsPressable(
            key: ValueKey('level_${l.wire}'),
            onTap: () => onChanged(selected == l ? null : l),
            child: Container(
              width: 52,
              padding: const EdgeInsets.symmetric(vertical: 9),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected == l ? levelColor(l) : tk.chipBg,
                borderRadius: BorderRadius.circular(Gs.rMd),
                border: Border.all(color: selected == l ? levelColor(l) : tk.controlBorder, width: Gs.bw),
              ),
              child: Text(l.short, style: GsText.seg.copyWith(fontWeight: FontWeight.w700, color: selected == l ? Colors.white : tk.text)),
            ),
          ),
      ]),
      const SizedBox(height: 6),
      Text.rich(TextSpan(children: [
        if (selected != null) TextSpan(text: '${t('lvName_${selected!.wire}')} - ${t('lvDesc_${selected!.wire}')} · ', style: TextStyle(fontWeight: FontWeight.w600, color: tk.textSecondary)),
        TextSpan(text: t('levelGuideLink'), style: TextStyle(color: tk.primaryLight)),
      ]), style: GsText.small),
      GsPressable(
        onTap: () => showLevelGuide(context),
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(t('levelGuideTitle'), style: GsText.chip.copyWith(fontWeight: FontWeight.w400, color: tk.primaryLight))),
      ),
    ]);
  }
}

/// js showLevelGuide: the level table as a sheet
Future<void> showLevelGuide(BuildContext context) => showGsSheet<void>(
      context,
      builder: (c) {
        final tk = AppTokens.of(c);
        return GsSheet(
          title: t('levelGuideTitle'),
          align: CrossAxisAlignment.start,
          actions: [GsButton(label: t('close'), kind: GsButtonKind.ghost, onPressed: () => Navigator.pop(c))],
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: Gs.s3),
            for (final l in Level.values)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  LevelBadge(level: l, small: false),
                  const SizedBox(width: Gs.s3),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t('lvName_${l.wire}'), style: GsText.body.copyWith(fontWeight: FontWeight.w700, color: tk.text)),
                    Text(t('lvDesc_${l.wire}'), style: GsText.sheetBody.copyWith(color: tk.textSecondary)),
                  ])),
                ]),
              ),
            Padding(padding: const EdgeInsets.symmetric(vertical: Gs.s2), child: Text(t('levelGuideNote'), style: GsText.small.copyWith(color: tk.textMuted))),
          ]),
        );
      },
    );
