// Themed date and time pickers (web js/datepicker.js): a small popover next to the field, not a stock dialog.
// Date: month grid, Monday first, Today button. Time: hour column 00-23 and minute column in steps of 5, Done button.
// Look: css `.dp-pop`, `.dp-head`, `.dp-day`, `.dp-cell`.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';
import '../theme/app_tokens.dart';
import '../theme/type_scale.dart';
import 'gs_button.dart';
import 'gs_icon.dart';
import 'gs_pressable.dart';

const List<String> _monthsEn = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const List<String> _monthsLa = ['ມັງກອນ', 'ກຸມພາ', 'ມີນາ', 'ເມສາ', 'ພຶດສະພາ', 'ມິຖຸນາ', 'ກໍລະກົດ', 'ສິງຫາ', 'ກັນຍາ', 'ຕຸລາ', 'ພະຈິກ', 'ທັນວາ'];
const List<String> _wdNarrowEn = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
const List<String> _wdNarrowLa = ['ອາ', 'ຈ', 'ອ', 'ພ', 'ພຫ', 'ສຸ', 'ສ'];

String _iso(int y, int m, int d) => '$y-${(m + 1).toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
String _two(int v) => v.toString().padLeft(2, '0');

/// Pick a date (yyyy-mm-dd). Null when closed without a pick. The popover sits at [context]'s widget.
/// [min] / [max] (yyyy-mm-dd, inclusive) grey out days outside the range; null = no limit.
Future<String?> showGsDatePicker(BuildContext context, String value, {String? min, String? max}) =>
    _showPop<String>(context, (close, set) => _MonthView(value: value, min: min, max: max, onPick: (v) {
          set(v);
          close();
        }));

/// Pick a time (HH:mm), minutes in steps of 5. Every tap counts at once like the web; null when nothing was tapped.
Future<String?> showGsTimePicker(BuildContext context, String value) =>
    _showPop<String>(context, (close, set) => _TimeView(value: value, onChange: set, onDone: close));

Future<T?> _showPop<T>(BuildContext context, Widget Function(VoidCallback close, void Function(T v) set) build) async {
  final box = context.findRenderObject();
  final anchor = box is RenderBox && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : Rect.zero;
  T? last;
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: const Color(0x00000000),
    transitionDuration: const Duration(milliseconds: 120),
    transitionBuilder: (c, a, _, child) => FadeTransition(opacity: a, child: child),
    pageBuilder: (ctx, _, _) {
      final k = AppTokens.of(ctx);
      return CustomSingleChildLayout(
        delegate: _PopLayout(anchor, MediaQuery.of(ctx).size),
        child: Material(
          color: const Color(0x00000000),
          child: Container(
            key: const ValueKey('gsPickerPop'),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: k.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: k.border, width: Gs.bw),
              boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 32, offset: Offset(0, 12))],
            ),
            child: build(() => Navigator.of(ctx).pop(), (v) => last = v),
          ),
        ),
      );
    },
  );
  return last;
}

/// css: width min(300, screen - 16), left kept 8px inside the screen, below the field, above it when there is no room
class _PopLayout extends SingleChildLayoutDelegate {
  _PopLayout(this.anchor, this.screen);
  final Rect anchor;
  final Size screen;

  double get _w => math.min(300, screen.width - 16);

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => BoxConstraints.tightFor(width: _w).copyWith(maxHeight: screen.height - 16);

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final left = math.min(math.max(8.0, anchor.left), screen.width - childSize.width - 8);
    final h = childSize.height;
    if (screen.height - anchor.bottom - 12 < h && anchor.top > h + 12) return Offset(left, anchor.top - h - 6);
    return Offset(left, math.max(8.0, math.min(anchor.bottom + 6, screen.height - h - 8)));
  }

  @override
  bool shouldRelayout(_PopLayout old) => old.anchor != anchor || old.screen != screen;
}

class _MonthView extends StatefulWidget {
  const _MonthView({required this.value, required this.onPick, this.min, this.max});
  final String value;
  final String? min, max;
  final ValueChanged<String> onPick;
  @override
  State<_MonthView> createState() => _MonthViewState();
}

class _MonthViewState extends State<_MonthView> {
  late int year, month;

  @override
  void initState() {
    super.initState();
    final d = DateTime.tryParse('${widget.value}T00:00:00') ?? DateTime.now();
    year = d.year;
    month = d.month - 1;
  }

  void _nav(int by) => setState(() {
        final m = month + by;
        year += (m / 12).floor();
        month = (m % 12 + 12) % 12;
      });

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final lao = I18n.instance.isLao;
    final now = DateTime.now();
    final today = _iso(now.year, now.month - 1, now.day);
    final first = (DateTime(year, month + 1, 1).weekday + 6) % 7; // Monday first
    final days = DateTime(year, month + 2, 0).day;
    final wd = lao ? _wdNarrowLa : _wdNarrowEn;
    Widget nav(String icon, int by, String label) => GsPressable(
          onTap: () => _nav(by),
          semanticLabel: label,
          child: Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: k.border, width: Gs.bw)),
            child: GsIcon(icon, size: 18, color: k.text),
          ),
        );
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          nav('prev', -1, t('prevMonth')),
          Text('${lao ? _monthsLa[month] : _monthsEn[month]} $year', key: const ValueKey('dpTitle'), style: TextStyle(color: k.text, fontSize: 14, fontWeight: FontWeight.w700)),
          nav('next', 1, t('nextMonth')),
        ]),
      ),
      Row(children: [
        for (var w = 0; w < 7; w++)
          Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(wd[(w + 1) % 7], textAlign: TextAlign.center, style: TextStyle(color: k.textMuted, fontSize: 12)))),
      ]),
      GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 7,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        children: [
          for (var b = 0; b < first; b++) const SizedBox.shrink(),
          for (var d = 1; d <= days; d++) _day(k, d, today),
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Align(
          alignment: Alignment.centerRight,
          child: GsPressable(
            key: const ValueKey('dpToday'),
            onTap: _ok(today) ? () => widget.onPick(today) : null,
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6), child: Text(t('today'), style: TextStyle(color: _ok(today) ? k.accent : k.textMuted, fontSize: 13, fontWeight: FontWeight.w700))),
          ),
        ),
      ),
    ]);
  }

  bool _ok(String iso) => (widget.min == null || iso.compareTo(widget.min!) >= 0) && (widget.max == null || iso.compareTo(widget.max!) <= 0);

  Widget _day(AppTokens k, int d, String today) {
    final iso = _iso(year, month, d);
    final ok = _ok(iso);
    final sel = iso == widget.value, isToday = iso == today;
    return GsPressable(
      key: ValueKey('dpDay_$iso'),
      scale: 1,
      onTap: ok ? () => widget.onPick(iso) : null,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: sel ? k.primary : k.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: sel ? k.primary : (isToday ? k.accent : const Color(0x00000000)), width: Gs.bw),
        ),
        child: Text('$d', style: TextStyle(color: sel ? const Color(0xFFFFFFFF) : (ok ? k.text : k.textMuted.withValues(alpha: 0.4)), fontSize: 13, fontWeight: FontWeight.w500)),
      ),
    );
  }
}

class _TimeView extends StatefulWidget {
  const _TimeView({required this.value, required this.onChange, required this.onDone});
  final String value;
  final ValueChanged<String> onChange;
  final VoidCallback onDone;
  @override
  State<_TimeView> createState() => _TimeViewState();
}

class _TimeViewState extends State<_TimeView> {
  late int hh, mm; // mm is what the field holds; the column marks the nearest 5
  static const double _cell = 40; // 8 + 8 padding + text, plus the 4 gap

  @override
  void initState() {
    super.initState();
    final p = (widget.value.isEmpty ? '18:00' : widget.value).split(':');
    hh = (int.tryParse(p.first) ?? 0).clamp(0, 23);
    mm = (p.length > 1 ? int.tryParse(p[1]) : null) ?? 0;
    mm = mm.clamp(0, 59);
  }

  int get _mark => mm % 5 == 0 ? mm : (mm / 5).round() * 5 % 60;

  void _apply() => widget.onChange('${_two(hh)}:${_two(mm)}');

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          GsIcon('clock', size: 16, color: k.text),
          const SizedBox(width: 6),
          Text('${_two(hh)}:${_two(mm)}', key: const ValueKey('dpTimeLabel'), style: TextStyle(color: k.text, fontSize: 14, fontWeight: FontWeight.w700)),
        ]),
      ),
      SizedBox(
        height: 200,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(child: _col(k, 'h', 24, 1, hh, (v) => setState(() { hh = v; _apply(); }))),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Center(child: Text(':', style: TextStyle(color: k.textMuted, fontSize: 20, fontWeight: FontWeight.w700)))),
          Expanded(child: _col(k, 'm', 60, 5, _mark, (v) => setState(() { mm = v; _apply(); }))),
        ]),
      ),
      Padding(padding: const EdgeInsets.only(top: 10), child: GsButton(key: const ValueKey('dpDone'), label: t('done'), onPressed: () {
        _apply();
        widget.onDone();
      })),
    ]);
  }

  Widget _col(AppTokens k, String kind, int max, int step, int cur, ValueChanged<int> onPick) {
    final n = (max / step).ceil();
    final off = math.max(0.0, (cur ~/ step) * _cell - 100 + _cell / 2);
    return ListView.builder(
      key: ValueKey('dpCol_$kind'),
      controller: ScrollController(initialScrollOffset: off),
      itemCount: n,
      itemExtent: _cell,
      itemBuilder: (c, i) {
        final v = i * step;
        final sel = v == cur;
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: GsPressable(
            key: ValueKey('dp_$kind$v'),
            scale: 1,
            onTap: () => onPick(v),
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(color: sel ? k.primary : k.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: sel ? k.primary : k.border, width: Gs.bw)),
              child: Text(_two(v), style: TextStyle(color: sel ? const Color(0xFFFFFFFF) : k.text, fontSize: 15, fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ),
        );
      },
    );
  }
}
