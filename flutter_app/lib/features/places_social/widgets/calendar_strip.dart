import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../logic/dates.dart';
import '../logic/public_rules.dart';

/// js calendarHtml: a week strip (or the whole month when expanded) with a count under each day; tap a day to filter.
class CalendarStrip extends StatelessWidget {
  const CalendarStrip({
    super.key,
    required this.month,
    required this.anchor,
    required this.expanded,
    required this.counts,
    required this.selected,
    required this.onPick,
    required this.onNav,
    required this.onToggle,
  });

  /// "yyyy-mm"
  final String month;

  /// any ISO day inside the shown week
  final String anchor;
  final bool expanded;
  final Map<String, int> counts;
  final String selected;
  final ValueChanged<String> onPick;
  final ValueChanged<int> onNav;
  final VoidCallback onToggle;

  /// Cells shown (null = a blank lead cell): the Sunday-first week of [anchor], or the whole month with blanks before the 1st
  /// (js calendarHtml).
  List<String?> cells() {
    String sunday(String iso) {
      final p = iso.split('-').map(int.parse).toList();
      return addDays(iso, -(DateTime.utc(p[0], p[1], p[2]).weekday % 7));
    }

    if (!expanded) {
      final m = sunday(anchor);
      return [for (var i = 0; i < 7; i++) addDays(m, i)];
    }
    final p = month.split('-').map(int.parse).toList();
    final lead = DateTime.utc(p[0], p[1], 1).weekday % 7;
    final last = DateTime.utc(p[0], p[1] + 1, 0).day;
    return [for (var i = 0; i < lead; i++) null, for (var d = 1; d <= last; d++) '$month-${d.toString().padLeft(2, '0')}'];
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = tk.accentText(Theme.of(context).brightness);
    final today = DateTime.now();
    final todayIso = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final cs = cells();
    // title: the month shown; a week strip names the month its first day (Sunday) is in
    final tp = (expanded ? month : cs.whereType<String>().first.substring(0, 7)).split('-').map(int.parse).toList();
    Widget cell(String? d) {
      if (d == null) return const SizedBox(height: 40);
      final n = counts[d] ?? 0;
      final sel = d == selected;
      final fg = sel ? Colors.white : (n > 0 ? tk.text : tk.textSecondary);
      return GsPressable(
        onTap: () => onPick(d),
        child: Container(
          height: 40,
          decoration: BoxDecoration(
            color: sel ? tk.primary : (n > 0 ? tk.accent.withValues(alpha: dark ? .12 : .1) : null),
            borderRadius: BorderRadius.circular(Gs.rInput),
            border: d == todayIso && !sel ? Border.all(color: tk.border, width: 1.5) : null,
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('${int.parse(d.substring(8, 10))}', style: TextStyle(fontSize: 13, fontWeight: n > 0 ? FontWeight.w800 : FontWeight.w500, color: fg)),
            SizedBox(
              height: 7,
              child: n > 0
                  ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      for (var i = 0; i < (n > 3 ? 3 : n); i++) Container(width: 6, height: 6, margin: const EdgeInsets.symmetric(horizontal: 1.5), decoration: BoxDecoration(shape: BoxShape.circle, color: sel ? Colors.white : tk.accent)),
                    ])
                  : null,
            ),
          ]),
        ),
      );
    }

    Widget nav(String icon, int delta, String label) => GsPressable(
          onTap: () => onNav(delta),
          semanticLabel: label,
          child: SizedBox(width: 44, height: 44, child: Center(child: Transform.rotate(angle: 0, child: GsIcon(icon, size: 18, color: tk.text)))),
        );
    final rows = <Widget>[];
    for (var r = 0; r < cs.length; r += 7) {
      final row = cs.sublist(r, (r + 7) > cs.length ? cs.length : r + 7);
      rows.add(Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Row(children: [
          for (var i = 0; i < 7; i++) ...[if (i > 0) const SizedBox(width: 2), Expanded(child: i < row.length ? cell(row[i]) : const SizedBox(height: 40))],
        ]),
      ));
    }
    return GsCard(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          nav('back', -1, t('prev')),
          Text('${monthShort(tp[1] - 1)} ${tp[0]}', style: const TextStyle(fontSize: Gs.tMd, fontWeight: FontWeight.w700).copyWith(color: tk.text)),
          nav('chevron', 1, t('next')),
        ]),
        Row(children: [
          for (var i = 0; i < 7; i++) ...[
            if (i > 0) const SizedBox(width: 2),
            Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Center(child: Text(weekdayNarrow(i), style: GsText.small.copyWith(fontWeight: FontWeight.w700, color: tk.textMuted))))),
          ],
        ]),
        ...rows,
        GsPressable(
          onTap: onToggle,
          child: SizedBox(
            height: 36,
            width: double.infinity,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(t(expanded ? 'calWeek' : 'calMonth'), style: GsText.small.copyWith(fontWeight: FontWeight.w600, color: accent)),
              const SizedBox(width: 4),
              Transform.rotate(angle: expanded ? -1.5708 : 1.5708, child: GsIcon('chevron', size: 14, color: accent)),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// State of one calendar (public games and buddies each keep one): shown week / month, picked day, expanded
class CalState {
  const CalState({this.month = '', this.anchor = '', this.sel = '', this.exp = false});
  final String month;
  final String anchor;
  final String sel;
  final bool exp;

  CalState init(String today) => anchor.isEmpty ? CalState(month: today.substring(0, 7), anchor: today, sel: sel, exp: exp) : this;

  /// js setPubDay: picking the picked day clears it
  CalState pick(String iso) => sel == iso ? CalState(month: month, anchor: anchor, exp: exp) : CalState(month: iso.substring(0, 7), anchor: iso, sel: iso, exp: exp);

  /// js pubNav
  CalState nav(int delta, String today) {
    if (exp) {
      final p = (month.isEmpty ? today.substring(0, 7) : month).split('-').map(int.parse).toList();
      final d = DateTime.utc(p[0], p[1] + delta, 1);
      return CalState(month: d.toIso8601String().substring(0, 7), anchor: anchor, sel: sel, exp: exp);
    }
    final a = addDays(anchor.isEmpty ? today : anchor, 7 * delta);
    return CalState(month: a.substring(0, 7), anchor: a, sel: sel, exp: exp);
  }

  /// js pubToggleCal
  CalState toggle(String today) => CalState(month: (anchor.isEmpty ? today : anchor).substring(0, 7), anchor: anchor, sel: sel, exp: !exp);
}
