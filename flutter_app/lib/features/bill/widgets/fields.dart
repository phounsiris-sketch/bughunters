// Form fields shared by the poll and session forms (date, time, court, duration, play mode, repeat, player picker).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

import '../_contracts.dart';
import '../logic/format.dart';
import '../state/bill_providers.dart';
import 'common.dart';

/// "Tue, 8 Dec 2026"
String _longDate(String iso) {
  final d = DateTime.tryParse('${iso}T00:00:00');
  return d == null ? fmtDate(iso) : '${weekdayShort(d.weekday % 7)}, ${fmtDate(iso)}';
}

/// Tap to pick a date (an in-app picker). [value] and the result are yyyy-mm-dd.
class DateField extends StatelessWidget {
  const DateField({super.key, required this.label, required this.value, required this.onChanged, this.fieldKey});
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FieldLabel(label),
      KeyedSubtree(
        key: fieldKey,
        child: FieldBox(
          leading: IconPlate('calendar', size: 28, color: k.shareGreen),
          child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value.isEmpty ? '' : _longDate(value), maxLines: 1, style: GsText.input.copyWith(fontSize: Gs.tMd - 2, color: k.text))),
          onTap: () async {
        final now = DateTime.now();
        final cur = DateTime.tryParse('${value}T00:00:00') ?? now;
        final d = await showDatePicker(context: context, initialDate: cur, firstDate: DateTime(now.year - 2), lastDate: DateTime(now.year + 3));
        if (d != null) onChanged(todayIso(d));
          },
        ),
      ),
    ]);
  }
}

class TimeField extends StatelessWidget {
  const TimeField({super.key, required this.label, required this.value, required this.onChanged, this.fieldKey});
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FieldLabel(label),
      KeyedSubtree(
        key: fieldKey,
        child: FieldBox(
          leading: IconPlate('clock', size: 30, color: k.red),
          child: Text(value.isEmpty ? '--:--' : value, style: GsText.input.copyWith(fontSize: Gs.tMd, color: k.text)),
          onTap: () async {
        final p = value.split(':');
        final init = TimeOfDay(hour: int.tryParse(p.first) ?? 18, minute: p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0);
        final r = await showTimePicker(context: context, initialTime: init, builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: w!));
        if (r != null) onChanged('${r.hour.toString().padLeft(2, '0')}:${r.minute.toString().padLeft(2, '0')}');
          },
        ),
      ),
    ]);
  }
}

/// Hours stepper, 0.5 steps (js duration input min 0.5 step 0.5)
class DurationField extends StatelessWidget {
  const DurationField({super.key, required this.value, required this.onChanged, this.max = 12});
  final double value;
  final ValueChanged<double> onChanged;
  final double max;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    Widget btn(String icon, String tip, VoidCallback? onTap) => GsPressable(
          onTap: onTap,
          semanticLabel: tip,
          child: Opacity(opacity: onTap == null ? Gs.opDisabled : 1, child: SizedBox(width: 30, height: 34, child: Center(child: GsIcon(icon, size: 16, color: k.textSecondary)))),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FieldLabel('${t('duration')} (h)'),
      FieldBox(
        child: Row(children: [
          btn('minus', '-0.5', value > 0.5 ? () => onChanged(value - 0.5) : null),
          Expanded(child: Text(numStr(value), textAlign: TextAlign.center, key: const ValueKey('durationValue'), style: GsText.input.copyWith(fontSize: Gs.tMd, color: k.text))),
          btn('plus', '+0.5', value < max ? () => onChanged(value + 0.5) : null),
        ]),
      ),
    ]);
  }
}

/// A whole-number stepper in a field box (minimum players of a poll)
class CountField extends StatelessWidget {
  const CountField({super.key, required this.label, required this.value, required this.onChanged, this.min = 2, this.max = 40, this.valueKey});
  final String label;
  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    Widget btn(String icon, VoidCallback? onTap) => GsPressable(
          onTap: onTap,
          semanticLabel: icon,
          child: Opacity(opacity: onTap == null ? Gs.opDisabled : 1, child: SizedBox(width: 30, height: 34, child: Center(child: GsIcon(icon, size: 16, color: k.textSecondary)))),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FieldLabel(label),
      FieldBox(
        child: Row(children: [
          btn('minus', value > min ? () => onChanged(value - 1) : null),
          Expanded(child: Text('$value', textAlign: TextAlign.center, key: valueKey, style: GsText.input.copyWith(fontSize: Gs.tMd, color: k.text))),
          btn('plus', value < max ? () => onChanged(value + 1) : null),
        ]),
      ),
    ]);
  }
}

/// Court dropdown with the price per hour (js court select). P6 may replace it through [courtPickerBuilderProvider].
class CourtField extends ConsumerWidget {
  const CourtField({super.key, required this.value, required this.onChanged, this.showPrice = true});
  final String? value;
  final ValueChanged<String> onChanged;
  final bool showPrice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final courts = ref.watch(groupCourtListProvider);
    final look = ref.watch(courtLookupProvider);
    final money = ref.watch(groupMoneyProvider);
    final custom = ref.watch(courtPickerBuilderProvider);
    if (custom != null) return custom(context, courts, value, onChanged);
    final selected = courts.any((c) => c.id == value) ? value : null;
    final k = AppTokens.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FieldLabel(t('court')),
      DropdownButtonFormField<String>(
      key: ValueKey('courtField_$selected'),
      isExpanded: true,
      initialValue: selected,
      icon: dropChevron(k.textSecondary),
      dropdownColor: k.card,
      borderRadius: BorderRadius.circular(Gs.rMenu),
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: k.text, fontSize: Gs.tMd),
      decoration: const InputDecoration(contentPadding: EdgeInsets.symmetric(horizontal: Gs.s3, vertical: 13)),
      items: [
        for (final c in courts)
          DropdownMenuItem(
            value: c.id,
            child: Text(
              showPrice ? '${c.name} (${fmtLak(look.price(c), money.symbol)}/h)' : '${c.name}${c.location.isEmpty ? '' : ' - ${c.location}'}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    ),
    ]);
  }
}

/// Seven days from today as buttons (js dayStripHtml)
class DayStrip extends StatelessWidget {
  const DayStrip({super.key, required this.selected, required this.onPick});
  final String selected;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final base = DateTime.now();
    final days = [for (var i = 0; i < 7; i++) todayIso(base.add(Duration(days: i)))];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        for (final iso in days) ...[
          if (iso != days.first) const SizedBox(width: 6),
          Expanded(
            child: GsPressable(
              key: ValueKey('day_$iso'),
              onTap: () => onPick(iso),
              child: AnimatedContainer(
                duration: Gs.dur,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(color: iso == selected ? k.primary : Colors.transparent, borderRadius: BorderRadius.circular(Gs.rMenu), border: Border.all(color: iso == selected ? k.primary : k.border, width: Gs.bw)),
                child: Column(children: [
                  Text(weekdayShort(DateTime.parse('${iso}T00:00:00').weekday % 7), style: TextStyle(fontSize: Gs.tSm, fontWeight: FontWeight.w500, color: iso == selected ? Colors.white : k.textMuted)),
                  const SizedBox(height: 2),
                  Text('${DateTime.parse('${iso}T00:00:00').day}', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20, color: iso == selected ? Colors.white : k.text)),
                ]),
              ),
            ),
          ),
        ],
      ]),
      if (!days.contains(selected) && selected.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(fmtDate(selected), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted))),
    ]);
  }
}

/// Play mode and game type (js playModeFieldsHtml)
class PlayModeFields extends StatelessWidget {
  const PlayModeFields({super.key, required this.mode, required this.gameType, required this.onMode, required this.onGameType});
  final String mode;
  final String gameType;
  final ValueChanged<String> onMode;
  final ValueChanged<String> onGameType;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return BillCard(
      title: t('playMode'),
      icon: 'scoreboard',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SegWrap<String>(
          options: [for (final m in const ['fun', 'exercise', 'competition']) (m, t('mode_$m'), ValueKey('mode_$m'))],
          value: mode,
          onChanged: onMode,
        ),
        Padding(padding: const EdgeInsets.only(top: 6, bottom: 10), child: Text(t('modeHint_${mode.isEmpty ? 'competition' : mode}'), style: TextStyle(fontSize: Gs.tSm, color: k.textMuted))),
        FieldLabel(t('gameType')),
        SegWrap<String>(
          options: [for (final g in const ['md', 'wd', 'xd', 'singles', 'any']) (g, t('gameType_$g'), ValueKey('gameType_$g'))],
          value: gameType,
          onChanged: onGameType,
        ),
      ]),
    );
  }
}

/// "Repeat" control of the create forms (js repeatFieldHtml)
class RepeatField extends StatelessWidget {
  const RepeatField({super.key, required this.repeat, required this.repeatN, required this.onRepeat, required this.onN});
  final String repeat;
  final int repeatN;
  final ValueChanged<String> onRepeat;
  final ValueChanged<int> onN;

  @override
  Widget build(BuildContext context) {
    final weekly = repeat == 'weekly';
    return BillCard(
      title: t('repeatLabel'),
      icon: 'history',
      child: Column(children: [
        SegRow<String>(options: [('none', t('repeatNone')), ('weekly', t('repeatWeekly'))], value: repeat, onChanged: onRepeat),
        if (weekly)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              KeyedSubtree(key: const ValueKey('repeatMinus'), child: _RoundBtn('minus', repeatN > 2 ? () => onN(repeatN - 1) : null)),
              Padding(padding: const EdgeInsets.symmetric(horizontal: Gs.s4), child: Text(t('repeatTimes', {'n': repeatN}), key: const ValueKey('repeatTimes'), style: GsText.stepperNum.copyWith(fontSize: Gs.tMd, color: AppTokens.of(context).text))),
              KeyedSubtree(key: const ValueKey('repeatPlus'), child: _RoundBtn('plus', repeatN < 12 ? () => onN(repeatN + 1) : null)),
            ]),
          ),
      ]),
    );
  }
}

class _RoundBtn extends StatelessWidget {
  const _RoundBtn(this.icon, this.onTap);
  final String icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return GsPressable(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? Gs.opDisabled : 1,
        child: Container(width: 40, height: 40, alignment: Alignment.center, decoration: BoxDecoration(color: k.chipBg, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: k.border, width: Gs.bw)), child: GsIcon(icon, size: 18, color: k.text)),
      ),
    );
  }
}

/// Roster chips to pick players (photo and name)
class PlayerPicker extends ConsumerWidget {
  const PlayerPicker({super.key, required this.selected, required this.onToggle, this.extra = const []});
  final List<String> selected;
  final ValueChanged<String> onToggle;

  /// uids that are not in the roster but must be pickable (people already on the session)
  final List<String> extra;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final roster = ref.watch(rosterProvider);
    final ids = [for (final u in roster) u.id, for (final e in extra) if (!roster.any((u) => u.id == e)) e];
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final id in ids) PersonChip(id, selected: selected.contains(id), onTap: () => onToggle(id)),
    ]);
  }
}

/// js `.rc-add`: dashed accent button "Attach bill photo" with a camera icon. Asks camera or gallery, then hands the
/// compressed photo (data URL) to [onPicked].
class ReceiptAttachButton extends ConsumerStatefulWidget {
  const ReceiptAttachButton({super.key, required this.onPicked});
  final ValueChanged<String> onPicked;

  @override
  ConsumerState<ReceiptAttachButton> createState() => _ReceiptAttachState();
}

class _ReceiptAttachState extends ConsumerState<ReceiptAttachButton> {
  bool busy = false;

  Future<void> _tap() async {
    final port = ref.read(receiptPortProvider);
    if (port == null || busy) return;
    final camera = await showGsSheet<bool>(
      context,
      builder: (ctx) => GsSheet(
        align: CrossAxisAlignment.stretch,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t('attachReceipt'), textAlign: TextAlign.center, style: GsText.sheetTitle.copyWith(color: AppTokens.of(ctx).text)),
          const SizedBox(height: 12),
          GsButton(key: const ValueKey('receiptCamera'), label: t('fl_bill_camera'), icon: 'camera', onPressed: () => Navigator.of(ctx).pop(true)),
          const SizedBox(height: 8),
          GsButton(key: const ValueKey('receiptGallery'), label: t('fl_bill_gallery'), kind: GsButtonKind.secondary, onPressed: () => Navigator.of(ctx).pop(false)),
        ]),
      ),
    );
    if (camera == null || !mounted) return;
    setState(() => busy = true);
    try {
      final v = await port.pick(camera: camera);
      if (v != null && mounted) widget.onPicked(v);
    } catch (_) {
      if (mounted) billToast(context, t('fl_p6_photoFailed'));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tap,
      child: GsDashedBox(
        color: k.accent,
        radius: Gs.rMd,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : GsIcon('camera', size: 16, color: k.accent),
              const SizedBox(width: 6),
              Text(t('attachReceipt'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: k.accent)),
            ]),
          ),
        ),
      ),
    );
  }
}
