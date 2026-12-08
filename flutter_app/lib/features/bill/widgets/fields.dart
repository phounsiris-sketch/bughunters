// Form fields shared by the poll and session forms (date, time, court, duration, play mode, repeat, player picker).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import '../_contracts.dart';
import '../logic/format.dart';
import '../state/bill_providers.dart';
import 'common.dart';

/// Tap to pick a date (an in-app picker). [value] and the result are yyyy-mm-dd.
class DateField extends StatelessWidget {
  const DateField({super.key, required this.label, required this.value, required this.onChanged, this.fieldKey});
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: fieldKey,
      onTap: () async {
        final now = DateTime.now();
        final cur = DateTime.tryParse('${value}T00:00:00') ?? now;
        final d = await showDatePicker(context: context, initialDate: cur, firstDate: DateTime(now.year - 2), lastDate: DateTime(now.year + 3));
        if (d != null) onChanged(todayIso(d));
      },
      child: InputDecorator(decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.calendar_today_outlined, size: 18)), child: Text(fmtDate(value))),
    );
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
    return InkWell(
      key: fieldKey,
      onTap: () async {
        final p = value.split(':');
        final init = TimeOfDay(hour: int.tryParse(p.first) ?? 18, minute: p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0);
        final r = await showTimePicker(context: context, initialTime: init, builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: w!));
        if (r != null) onChanged('${r.hour.toString().padLeft(2, '0')}:${r.minute.toString().padLeft(2, '0')}');
      },
      child: InputDecorator(decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.schedule, size: 18)), child: Text(value.isEmpty ? '--:--' : value)),
    );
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
    return InputDecorator(
      decoration: InputDecoration(labelText: '${t('duration')} (h)'),
      child: Row(children: [
        IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.remove), tooltip: '-0.5', onPressed: value > 0.5 ? () => onChanged(value - 0.5) : null),
        Expanded(child: Text(numStr(value), textAlign: TextAlign.center, key: const ValueKey('durationValue'))),
        IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.add), tooltip: '+0.5', onPressed: value < max ? () => onChanged(value + 0.5) : null),
      ]),
    );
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
    return DropdownButtonFormField<String>(
      key: ValueKey('courtField_$selected'),
      isExpanded: true,
      initialValue: selected,
      decoration: InputDecoration(labelText: t('court')),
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
    );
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
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final iso in days)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InkWell(
                key: ValueKey('day_$iso'),
                borderRadius: BorderRadius.circular(Gs.rMd),
                onTap: () => onPick(iso),
                child: Container(
                  width: 52,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(color: iso == selected ? k.primary : k.chipBg, borderRadius: BorderRadius.circular(Gs.rMd)),
                  child: Column(children: [
                    Text(weekdayShort(DateTime.parse('${iso}T00:00:00').weekday % 7), style: TextStyle(fontSize: 11, color: iso == selected ? Colors.white70 : k.textMuted)),
                    Text('${DateTime.parse('${iso}T00:00:00').day}', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: iso == selected ? Colors.white : k.text)),
                  ]),
                ),
              ),
            ),
        ]),
      ),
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
      icon: Icons.emoji_events_outlined,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final m in const ['fun', 'exercise', 'competition'])
            ChoiceChip(key: ValueKey('mode_$m'), label: Text(t('mode_$m')), selected: mode == m, onSelected: (_) => onMode(m)),
        ]),
        Padding(padding: const EdgeInsets.only(top: 6, bottom: 10), child: Text(t('modeHint_${mode.isEmpty ? 'competition' : mode}'), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted))),
        Text(t('gameType'), style: TextStyle(fontSize: Gs.tXs, color: k.textSecondary)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final g in const ['md', 'wd', 'xd', 'singles', 'any'])
            ChoiceChip(key: ValueKey('gameType_$g'), label: Text(t('gameType_$g')), selected: gameType == g, onSelected: (_) => onGameType(g)),
        ]),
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
      icon: Icons.repeat,
      child: Column(children: [
        SegRow<String>(options: [('none', t('repeatNone')), ('weekly', t('repeatWeekly'))], value: repeat, onChanged: onRepeat),
        if (weekly)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(key: const ValueKey('repeatMinus'), icon: const Icon(Icons.remove), onPressed: repeatN > 2 ? () => onN(repeatN - 1) : null),
              Text(t('repeatTimes', {'n': repeatN}), key: const ValueKey('repeatTimes'), style: const TextStyle(fontWeight: FontWeight.w700)),
              IconButton(key: const ValueKey('repeatPlus'), icon: const Icon(Icons.add), onPressed: repeatN < 12 ? () => onN(repeatN + 1) : null),
            ]),
          ),
      ]),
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
