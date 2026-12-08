import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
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

  /// Days shown: the Monday-first week of [anchor], or whole weeks covering the month
  List<String> days() {
    String monday(String iso) {
      final p = iso.split('-').map(int.parse).toList();
      final d = DateTime.utc(p[0], p[1], p[2]);
      return addDays(iso, -((d.weekday + 6) % 7));
    }

    if (!expanded) {
      final m = monday(anchor);
      return [for (var i = 0; i < 7; i++) addDays(m, i)];
    }
    final p = month.split('-').map(int.parse).toList();
    final first = '$month-01';
    final last = DateTime.utc(p[0], p[1] + 1, 0).day;
    final start = monday(first);
    final end = '$month-${last.toString().padLeft(2, '0')}';
    final out = <String>[];
    var d = start;
    while (d.compareTo(end) <= 0 || out.length % 7 != 0) {
      out.add(d);
      d = addDays(d, 1);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final p = month.split('-').map(int.parse).toList();
    final today = DateTime.now();
    final todayIso = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final ds = days();
    return GsCardLite(
      child: Column(children: [
        Row(children: [
          IconButton(onPressed: () => onNav(-1), icon: const Icon(Icons.chevron_left)),
          Expanded(child: Center(child: Text('${monthName(p[1] - 1)} ${p[0]}', style: const TextStyle(fontWeight: FontWeight.w700)))),
          IconButton(onPressed: () => onNav(1), icon: const Icon(Icons.chevron_right)),
          IconButton(onPressed: onToggle, icon: Icon(expanded ? Icons.expand_less : Icons.expand_more)),
        ]),
        Row(children: [
          for (final wd in [1, 2, 3, 4, 5, 6, 0]) Expanded(child: Center(child: Text(weekdayNarrow(wd), style: Theme.of(context).textTheme.labelSmall))),
        ]),
        for (var r = 0; r < ds.length; r += 7)
          Row(children: [
            for (final d in ds.sublist(r, r + 7))
              Expanded(
                child: InkWell(
                  onTap: () => onPick(d),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    margin: const EdgeInsets.all(2),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: d == selected ? tk.primary : null,
                      border: d == todayIso ? Border.all(color: tk.accent) : null,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(children: [
                      Text(
                        '${int.parse(d.substring(8, 10))}',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: d == selected ? Colors.white : (d.startsWith(month) ? null : Theme.of(context).disabledColor),
                        ),
                      ),
                      SizedBox(
                        height: 14,
                        child: (counts[d] ?? 0) > 0
                            ? Text('${counts[d]}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: d == selected ? Colors.white : tk.accent))
                            : null,
                      ),
                    ]),
                  ),
                ),
              ),
          ]),
      ]),
    );
  }
}

class GsCardLite extends StatelessWidget {
  const GsCardLite({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: tk.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: tk.border)),
      child: child,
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
