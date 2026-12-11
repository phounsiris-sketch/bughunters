import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../../tournament/my_card_health.dart';
import '../../tournament/my_card_parts.dart' show HrSeries;
import '../../tournament/my_card_week.dart';
import '../../tournament/my_cards_base.dart' show showMyCardSheet;
import '../widgets/ps_ui.dart';
import '../_contracts.dart';
import '../logic/buddy_logic.dart' show ageFromDob;
import '../logic/dates.dart';
import '../logic/health_engine.dart';
import '../providers.dart';
import '../strings.dart';

// Health data is private: it is read only from the owner's userPrivate/{uid}.health, shown only on these screens and
// written only back to that doc. Nothing here is logged, shared, or sent anywhere else (the "copy summary" button puts
// numbers on the clipboard only when the owner presses it).

final myHealthProvider = Provider<HealthProfile>((ref) {
  final p = ref.watch(myPrivateProvider).value;
  return p == null ? HealthProfile.empty : HealthProfile.fromMap(p.health);
});

/// js _healthAge: age from my date of birth (private), else from my birth year
final myAgeProvider = Provider<int?>((ref) {
  final dob = ageFromDob(ref.watch(myPrivateProvider).value?.dob, DateTime.now());
  if (dob != null) return dob;
  final by = ref.watch(myUserDocProvider)?.about['birthYear'];
  return by is num && by > 0 ? DateTime.now().year - by.toInt() : null;
});

/// My workouts (js myWorkouts): one row per session where I have timed games, newest first
final myWorkoutsProvider = Provider<List<Workout>>((ref) {
  final uid = ref.watch(currentUidProvider);
  final gid = ref.watch(currentGroupIdProvider);
  if (uid == null || gid == null) return const [];
  final ms = ref.watch(groupMatchesProvider(gid)).value ?? const <MatchDoc>[];
  final ss = ref.watch(groupSessionsProvider(gid)).value ?? const <SessionDoc>[];
  return healthWorkouts(
    ref.watch(myHealthProvider),
    ref.watch(myAgeProvider),
    uid,
    [for (final m in ms) HMatch.fromDoc(m)],
    [for (final s in ss) HSession(id: s.id, date: s.date, time: s.time)],
  );
});

Color _zc(int k) => Color(healthZoneColors[k]);

/// Page padding of the health pages (same as the other pages)
const EdgeInsets kPagePadHealth = EdgeInsets.fromLTRB(Gs.s4, Gs.s3, Gs.s4, Gs.s5);

String _fmtKcal(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');

// ------------------------------------------------------------------------------------------------ overview

/// Health overview (js renderHealthPage): week / month / year, minutes bars, heart rate trend over my zones, zones, workouts.
class HealthScreen extends ConsumerStatefulWidget {
  const HealthScreen({super.key, this.initialKind});

  /// week | month | year (web openHealth(kind))
  final String? initialKind;
  @override
  ConsumerState<HealthScreen> createState() => _HealthScreenState();
}

class _HealthScreenState extends ConsumerState<HealthScreen> {
  late String kind = const ['week', 'month', 'year'].contains(widget.initialKind) ? widget.initialKind! : 'week';
  int off = 0;

  @override
  Widget build(BuildContext context) {
    final h = ref.watch(myHealthProvider), age = ref.watch(myAgeProvider), ws = ref.watch(myWorkoutsProvider);
    final range = healthRangeBounds(kind, off, DateTime.now());
    final sum = healthRangeSummary(ws, range);
    final zones = healthZones(h, age);
    final tk = AppTokens.of(context);
    final label = switch (kind) {
      'week' => '${range.fromDate.day} ${monthShort(range.fromDate.month - 1)} – ${range.toDate.day} ${monthShort(range.toDate.month - 1)}',
      'month' => '${monthName(range.fromDate.month - 1)} ${range.fromDate.year}',
      _ => '${range.fromDate.year}',
    };
    String lastDate = '';
    final rows = <Widget>[];
    for (final w in sum.items) {
      if (w.date != lastDate) {
        final day = ws.where((x) => x.date == w.date);
        final tot = day.fold<int>(0, (s, x) => s + x.totalMin), kc = day.fold<int>(0, (s, x) => s + (x.kcal ?? 0));
        rows.add(Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
          child: Row(children: [
            Expanded(child: Text(fmtDate(w.date), style: GsText.body.copyWith(fontWeight: FontWeight.w700, color: tk.text))),
            Text('${hmm(tot)}${kc > 0 ? '  $kc ${t('healthKcalUnit')}' : ''}', style: GsText.small.copyWith(color: tk.textMuted)),
          ]),
        ));
        lastDate = w.date;
      }
      rows.add(GsCard(
        onTap: () => context.push(Routes.workoutPath(w.sid)),
        child: Row(children: [
          const PsRoundIcon('shuttle', size: 40),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('healthBadminton'), style: GsText.body.copyWith(fontWeight: FontWeight.w700, color: tk.text)),
            Text('${hmm(w.totalMin)}${w.kcal != null ? '  ${_fmtKcal(w.kcal!)} ${t('healthKcalUnit')}' : ''}', style: GsText.small.copyWith(color: tk.textMuted)),
          ])),
          Text(w.time, style: GsText.small.copyWith(color: tk.textMuted)),
        ]),
      ));
    }
    Widget stat(String label, String value, Color? c) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: tk.border))),
            child: Row(children: [
              Expanded(child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: GsText.body.copyWith(fontSize: 13, color: tk.textSecondary))),
              Text(value, style: GsText.body.copyWith(fontSize: Gs.tLg, fontWeight: FontWeight.w800, color: c ?? tk.text)),
            ]),
          ),
        );
    Widget navBtn(String icon, VoidCallback? onTap, String tip) => GsPressable(
          onTap: onTap,
          semanticLabel: tip,
          child: Opacity(
            opacity: onTap == null ? Gs.opDisabled : 1,
            child: Container(width: 44, height: 44, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: tk.fieldBorder)), child: GsIcon(icon, size: 18, color: tk.text)),
          ),
        );
    final hrs = hmm(sum.totalMin);
    return ListView(padding: kPagePadHealth, children: [
      PsCrumbs([t('navHome'), t('navDashboard'), t('healthTitle')], routes: [() => context.go(Routes.homePath()), () => context.go(Routes.homePath())]),
      PsTitle(t('healthTitle'), icon: 'dashboard'),
      GsSegmented<String>(
        tabs: true,
        options: {'week': t('healthWeek'), 'month': t('healthMonth'), 'year': t('healthYear')},
        value: kind,
        onChanged: (v) => setState(() {
          kind = v;
          off = 0;
        }),
      ),
      const SizedBox(height: Gs.s2),
      GsCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            navBtn('back', () => setState(() => off--), t('healthPrev')),
            Expanded(child: Center(child: Text(label, style: GsText.body.copyWith(fontSize: 18, fontWeight: FontWeight.w700, color: tk.text)))),
            navBtn('chevron', off >= 0 ? null : () => setState(() => off++), t('healthNext')),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 14, 0, 8),
            child: Text.rich(TextSpan(children: [
              TextSpan(text: hrs, style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
              TextSpan(text: '  ${t('hShort').trim()}', style: const TextStyle(fontSize: Gs.tMd, fontWeight: FontWeight.w600)),
            ]), style: TextStyle(color: tk.text)),
          ),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            stat(t('healthKcal'), sum.hasKcal ? _fmtKcal(sum.kcal) : '–', tk.orange),
            const SizedBox(width: Gs.s4),
            stat(t('healthAvgBpm'), '${sum.avg ?? '–'}', tk.red),
          ]),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            stat(t('healthSessions'), '${sum.sessions}', null),
            const SizedBox(width: Gs.s4),
            stat(t('gamesWord'), '${sum.games}', null),
          ]),
          const SizedBox(height: Gs.s3),
          Semantics(label: t('healthBarsAria'), image: true, child: SizedBox(height: 170, child: CustomPaint(size: Size.infinite, painter: _BarsPainter(sum, range, tk.accent, tk.textMuted, t('healthAvgLine'))))),
        ]),
      ),
      GsCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PsCardTitle(t('healthHeartRate'), icon: 'chart'),
          if (zones == null)
            Text(t('healthNoZones'), style: GsText.body.copyWith(color: tk.textMuted))
          else ...[
            SizedBox(height: 200, child: CustomPaint(size: Size.infinite, painter: _TrendPainter(healthTrendPoints(sum.items, range), zones, tk.textMuted, tk.accent, tk.red, t('healthNoWorkouts')))),
            const SizedBox(height: Gs.s2),
            Row(children: [
              Icon(Icons.circle, size: 10, color: tk.accent),
              Text(' ${t('healthAvgBpm')}   ', style: GsText.small.copyWith(color: tk.textSecondary)),
              Icon(Icons.circle, size: 10, color: tk.red),
              Text(' ${t('healthPeakBpm')}', style: GsText.small.copyWith(color: tk.textSecondary)),
            ]),
          ],
        ]),
      ),
      Row(children: [
        Expanded(child: GsButton(label: t('healthDetails'), icon: 'user', kind: GsButtonKind.secondary, onPressed: () => showHealthDetails(context))),
        const SizedBox(width: Gs.s3),
        Expanded(
          child: GsButton(
            label: tx('fl_p6_copySummary'),
            icon: 'shareOut',
            kind: GsButtonKind.secondary,
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _summaryText(label, sum)));
              showToast(context, tx('fl_p6_copied'));
            },
          ),
        ),
      ]),
      const SizedBox(height: Gs.s2),
      GsButton(
        key: const ValueKey('healthShareCard'),
        label: t('shareMyCard'),
        icon: 'shareOut',
        kind: GsButtonKind.secondary,
        onPressed: () => showMyCardSheet(context, ref, overviewCardFor(label, kind, sum), picks: weekPicksFor(label, kind, sum)),
      ),
      const SizedBox(height: Gs.s3),
      GsCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PsCardTitle(t('healthZonesTitle'), icon: 'target'),
          if (zones == null) ...[
            Text(t('healthNoZones'), style: GsText.body.copyWith(color: tk.textMuted)),
            const SizedBox(height: Gs.s3),
            GsButton(label: t('healthAddDetails'), kind: GsButtonKind.secondary, onPressed: () => showHealthDetails(context)),
          ] else
            ZoneRows(zones: zones, zoneMin: sum.hasZones ? sum.zoneMin : const [0, 0, 0, 0, 0]),
        ]),
      ),
      if (sum.items.isEmpty) EmptyBox(t('healthEmpty'), icon: 'scoreboard'),
      ...rows,
      Padding(padding: const EdgeInsets.all(8), child: Text(t('healthSource'), textAlign: TextAlign.center, style: GsText.small.copyWith(color: tk.textMuted))),
    ]);
  }

  String _summaryText(String label, RangeSummary s) =>
      '${t('healthTitle')} · $label\n${hmm(s.totalMin)} ${t('hShort').trim()} · ${s.sessions} ${t('healthSessions')} · ${s.games} ${t('gamesWord')}'
      '${s.hasKcal ? ' · ${s.kcal} ${t('healthKcalUnit')}' : ''}${s.avg != null ? ' · ${s.avg} bpm' : ''}';
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value, this.color);
  final String label;
  final String value;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Expanded(
      child: Column(children: [
        Text(label, style: GsText.small.copyWith(color: tk.textMuted), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
        Text(value, style: GsText.body.copyWith(fontWeight: FontWeight.w800, fontSize: Gs.tMd, color: color ?? tk.text)),
      ]),
    );
  }
}

/// Zone rows (js healthZoneRowsHtml): number, name, a bar as long as the time spent, minutes, my own bpm range
class ZoneRows extends StatelessWidget {
  const ZoneRows({super.key, required this.zones, required this.zoneMin});
  final List<HZone> zones;
  final List<int> zoneMin;
  @override
  Widget build(BuildContext context) {
    final top = zoneMin.fold<int>(1, (a, b) => b > a ? b : a);
    final tk = AppTokens.of(context);
    return Column(children: [
      for (final z in zones.reversed)
        Builder(builder: (_) {
          final i = int.parse(z.id.substring(1)) - 1;
          final m = zoneMin[i];
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              SizedBox(width: 18, child: Text('${i + 1}', style: GsText.body.copyWith(fontWeight: FontWeight.w800, color: tk.text))),
              SizedBox(width: 84, child: Text(t('healthZone${i + 1}'), overflow: TextOverflow.ellipsis, style: GsText.small.copyWith(fontSize: 13, color: tk.textSecondary))),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(widthFactor: m == 0 ? 0 : (m / top).clamp(.06, 1.0), child: Container(height: 10, decoration: BoxDecoration(color: _zc(i), borderRadius: BorderRadius.circular(5)))),
                ),
              ),
              SizedBox(width: 56, child: Text(m > 0 ? '$m ${t('minShort')}' : '', textAlign: TextAlign.right, style: GsText.small.copyWith(fontSize: 13, color: tk.text))),
              SizedBox(width: 78, child: Text('${z.lo}-${z.hi} bpm', textAlign: TextAlign.right, style: GsText.small.copyWith(color: tk.textMuted))),
            ]),
          );
        }),
    ]);
  }
}

// ------------------------------------------------------------------------------------------------ painters

void _label(Canvas c, String text, Offset at, Color color, {TextAlign align = TextAlign.left, double size = 11, FontWeight w = FontWeight.w400}) {
  final tp = TextPainter(text: TextSpan(text: text, style: TextStyle(color: color, fontSize: size, fontWeight: w, fontFamily: Gs.fontFamily, fontFamilyFallback: Gs.fontFallback)), textDirection: TextDirection.ltr, textAlign: align)..layout();
  final dx = switch (align) { TextAlign.right => -tp.width, TextAlign.center => -tp.width / 2, _ => 0.0 };
  tp.paint(c, at + Offset(dx, 0));
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.sum, this.range, this.color, this.muted, this.avgLabel);
  final RangeSummary sum;
  final HRange range;
  final Color color;
  final Color muted;
  final String avgLabel;

  @override
  void paint(Canvas c, Size s) {
    const l = 4.0, r = 4.0, top = 16.0, bot = 22.0;
    final n = sum.buckets.length;
    var max = 60.0;
    for (final b in sum.buckets) {
      if (b.min > max) max = b.min.toDouble();
    }
    max = (max / 60).ceil() * 60.0;
    final slot = (s.width - l - r) / n, bw = (slot * .62).clamp(2.0, 46.0);
    double y(num m) => top + (s.height - top - bot) * (1 - m / max);
    final axis = Paint()..color = muted.withValues(alpha: .3);
    c.drawLine(Offset(l, y(0)), Offset(s.width - r, y(0)), axis);
    final bar = Paint()..color = color;
    for (var i = 0; i < n; i++) {
      final b = sum.buckets[i];
      final x = l + i * slot + (slot - bw) / 2;
      if (b.min > 0) c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(x, y(b.min), x + bw, y(0)), Radius.circular(bw / 2 < 6 ? bw / 2 : 6)), bar);
      final label = range.kind == 'week' ? weekdayShort(b.date.weekday % 7) : range.kind == 'year' ? monthShort(b.date.month - 1) : ((i + 1) % 7 == 1 || i == n - 1 ? '${i + 1}' : '');
      if (label.isNotEmpty) _label(c, label.length > 3 ? label.substring(0, 3) : label, Offset(x + bw / 2, s.height - 16), muted, align: TextAlign.center);
    }
    if (sum.avgBucket > 0) {
      final p = Paint()..color = muted..strokeWidth = 1;
      for (var x = l; x < s.width - r; x += 8) {
        c.drawLine(Offset(x, y(sum.avgBucket)), Offset(x + 4, y(sum.avgBucket)), p);
      }
      _label(c, '$avgLabel ${hmm(sum.avgBucket)}', Offset(s.width - r, y(sum.avgBucket) - 14), muted, align: TextAlign.right, w: FontWeight.w700);
    }
    _label(c, '${hmm(max)} h', const Offset(l, 0), muted);
  }

  @override
  bool shouldRepaint(_BarsPainter o) => o.sum != sum || o.color != color;
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.pts, this.zones, this.muted, this.avgC, this.peakC, this.emptyText);
  final List<TrendPoint> pts;
  final List<HZone> zones;
  final Color muted;
  final Color avgC;
  final Color peakC;
  final String emptyText;

  @override
  void paint(Canvas c, Size s) {
    const l = 40.0, r = 8.0, top = 8.0, bot = 8.0;
    final lo = (((zones[0].lo - 6) / 10).floor() * 10).toDouble(), hi = (((zones[4].hi + 4) / 10).ceil() * 10).toDouble();
    double x(double f) => l + (s.width - l - r) * f;
    double y(num v) => top + (s.height - top - bot) * (1 - (v - lo) / (hi - lo));
    for (var k = 0; k < 5; k++) {
      final a = zones[k].lo < lo ? lo : zones[k].lo.toDouble(), b = zones[k].hi > hi ? hi : zones[k].hi.toDouble();
      if (b > a) {
        c.drawRect(Rect.fromLTRB(l, y(b), s.width - r, y(a)), Paint()..color = _zc(k).withValues(alpha: .16));
        _label(c, 'Z${k + 1} ${zones[k].lo}-${zones[k].hi}', Offset(s.width - r - 4, y(b) + 2), muted, align: TextAlign.right);
      }
    }
    for (var v = (lo / 20).ceil() * 20; v <= hi; v += 20) {
      c.drawLine(Offset(l, y(v)), Offset(s.width - r, y(v)), Paint()..color = muted.withValues(alpha: .25));
      _label(c, '$v', Offset(l - 6, y(v) - 6), muted, align: TextAlign.right);
    }
    void line(int Function(TrendPoint) f, Color col) {
      if (pts.length > 1) {
        final p = Path()..moveTo(x(pts.first.x), y(f(pts.first)));
        for (final q in pts.skip(1)) {
          p.lineTo(x(q.x), y(f(q)));
        }
        c.drawPath(p, Paint()..color = col..style = PaintingStyle.stroke..strokeWidth = 2);
      }
      for (final q in pts) {
        c.drawCircle(Offset(x(q.x), y(f(q))), 5, Paint()..color = col);
      }
    }

    line((q) => q.peak, peakC);
    line((q) => q.avg, avgC);
    if (pts.isEmpty) _label(c, emptyText, Offset(s.width / 2, s.height / 2 - 8), muted, align: TextAlign.center, size: 15, w: FontWeight.w700);
  }

  @override
  bool shouldRepaint(_TrendPainter o) => o.pts != pts;
}

class _ZoneChartPainter extends CustomPainter {
  _ZoneChartPainter(this.d, this.muted, this.gameColor, this.closeColor);
  final HSessionResult d;
  final Color muted;
  final Color gameColor;
  final Color closeColor;

  @override
  void paint(Canvas c, Size s) {
    const l = 8.0, r = 8.0, top = 20.0, bot = 24.0;
    final pts = d.pts!, total = d.totalMin;
    final vals = pts.map((p) => p[1]);
    final lo = (((vals.reduce((a, b) => a < b ? a : b) - 4) / 10).floor() * 10).toDouble(), hi = (((d.peak! + 6) / 10).ceil() * 10).toDouble();
    double x(double m) => l + (s.width - l - r) * m / total;
    double y(double v) => top + (s.height - top - bot) * (1 - (v - lo) / (hi - lo));
    for (var i = 0; i < d.segs.length; i++) {
      final g = d.segs[i];
      c.drawRect(Rect.fromLTRB(x(g.s), top, x(g.e).clamp(x(g.s) + 1, s.width), s.height - bot), Paint()..color = (g.close ? closeColor : gameColor).withValues(alpha: .15));
      _label(c, '${i + 1}', Offset((x(g.s) + x(g.e)) / 2, top - 16), g.close ? closeColor : muted, align: TextAlign.center, w: g.close ? FontWeight.w800 : FontWeight.w400);
    }
    Color colour(double v) {
      var col = const Color(healthBelowColor);
      for (var k = 0; k < d.zones!.length; k++) {
        if (v >= d.zones![k].lo) col = _zc(k);
      }
      return col;
    }

    var run = <List<double>>[];
    Color? cur;
    void flush() {
      if (run.length > 1) {
        final p = Path()..moveTo(x(run.first[0]), y(run.first[1]));
        for (final q in run.skip(1)) {
          p.lineTo(x(q[0]), y(q[1]));
        }
        c.drawPath(p, Paint()..color = cur!..style = PaintingStyle.stroke..strokeWidth = 3..strokeJoin = StrokeJoin.round);
      }
    }

    for (var k = 0; k < pts.length; k++) {
      final cc = colour((pts[k][1] + (k + 1 < pts.length ? pts[k + 1][1] : pts[k][1])) / 2);
      if (cc != cur) {
        flush();
        run = run.isNotEmpty ? [run.last] : [];
        cur = cc;
      }
      run.add(pts[k]);
    }
    flush();
    c.drawLine(Offset(l, s.height - bot), Offset(s.width - r, s.height - bot), Paint()..color = muted.withValues(alpha: .3));
    final step = total > 150 ? 45 : 30;
    for (var m = 0; m <= total; m += step) {
      _label(c, hmm(m), Offset(x(m.toDouble()).clamp(l + 14, s.width - r - 18), s.height - 18), muted, align: TextAlign.center);
    }
  }

  @override
  bool shouldRepaint(_ZoneChartPainter o) => o.d != d;
}

// ------------------------------------------------------------------------------------------------ workout

/// One workout (js renderWorkoutPage). Route /workout/:id (id = session id).
class WorkoutScreen extends ConsumerWidget {
  const WorkoutScreen({super.key, required this.sid});
  final String sid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ws = ref.watch(myWorkoutsProvider);
    Workout? w;
    for (final x in ws) {
      if (x.sid == sid) w = x;
    }
    final tk = AppTokens.of(context);
    final muted = tk.textMuted;
    Widget tile(String label, String val, String unit, [Color? col]) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(border: Border.all(color: tk.fieldBorder), borderRadius: BorderRadius.circular(14)),
            child: Column(children: [
              Text(label, textAlign: TextAlign.center, style: GsText.small.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: col ?? muted)),
              const SizedBox(height: 4),
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: val, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
                  if (unit.isNotEmpty) TextSpan(text: ' $unit', style: GsText.small.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: tk.textSecondary)),
                ]),
                style: TextStyle(color: tk.text),
              ),
            ]),
          ),
        );
    Widget pair(Widget a, Widget b) => Padding(padding: const EdgeInsets.only(bottom: Gs.s2), child: Row(children: [a, const SizedBox(width: Gs.s2), b]));
    return w == null
        ? ListView(padding: kPagePadHealth, children: [
            PsCrumbs([t('navHome'), t('navDashboard'), t('healthTitle'), t('healthBadminton')]),
            EmptyBox(t('healthNoWorkouts'), icon: 'scoreboard'),
          ])
        : ListView(padding: kPagePadHealth, children: [
            PsCrumbs([t('navHome'), t('navDashboard'), t('healthTitle'), t('healthBadminton')], routes: [() => context.go(Routes.homePath()), () => context.go(Routes.homePath()), () => context.go('/health')]),
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 22),
              decoration: BoxDecoration(gradient: const LinearGradient(begin: Alignment(-.3, -1), end: Alignment(.3, 1), colors: _wkHero, stops: [0, .55, 1]), borderRadius: BorderRadius.circular(20)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    key: const ValueKey('workoutShare'),
                    tooltip: t('shareMyCard'),
                    onPressed: () => showMyCardSheet(context, ref, workoutCardFor(w!, fmtDate(w.date))),
                    icon: const GsIcon('shareOut', size: 20, color: Colors.white),
                  ),
                ),
                Text(t('healthBadminton'), style: GsText.body.copyWith(fontSize: Gs.tMd, fontWeight: FontWeight.w700, color: Colors.white.withValues(alpha: .95))),
                Text(hmm(w.totalMin), style: const TextStyle(color: Colors.white, fontSize: 52, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
                Text('${fmtDate(w.date)}${w.time.isEmpty ? '' : ' ${w.time}'}', style: GsText.small.copyWith(fontSize: 13, color: Colors.white.withValues(alpha: .92))),
                const SizedBox(height: 4),
                Text('${t('healthOnCourtTile')} ${hmm(w.onCourt)} + ${t('healthRestTile')} ${hmm((w.totalMin - w.onCourt).clamp(0, 99999))}', style: GsText.small.copyWith(fontSize: 13, color: Colors.white.withValues(alpha: .85))),
              ]),
            ),
            GsCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                PsCardTitle(t('healthWorkoutDetails'), icon: 'chart'),
                pair(tile(t('healthDuration'), hmm(w.totalMin), '', tk.accent), tile(t('healthActiveEnergy'), w.kcal != null ? _fmtKcal(w.kcal!) : '–', t('healthKcalUnit'), tk.orange)),
                pair(tile(t('healthTotalEnergy'), w.d.kcal != null ? _fmtKcal(w.d.kcal!.total) : '–', t('healthKcalUnit'), tk.orange), tile(t('healthAvgHr'), '${w.d.avg ?? '–'}', 'bpm', tk.red)),
                pair(tile(t('healthMaxHrTile'), '${w.d.peak ?? '–'}', 'bpm', tk.red), tile(t('healthRecordTile'), '${w.d.segs.where((g) => g.won).length}–${w.d.segs.where((g) => !g.won).length}', '', tk.accent)),
                if (w.d.kcal == null) GsButton(label: t('healthAddDetails'), kind: GsButtonKind.secondary, onPressed: () => showHealthDetails(context)),
              ]),
            ),
            if (w.d.pts != null) ...[
              GsCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  PsCardTitle(t('healthChartTitle'), icon: 'chart'),
                  Semantics(label: t('healthChartAria'), image: true, child: SizedBox(height: 220, child: CustomPaint(size: Size.infinite, painter: _ZoneChartPainter(w.d, muted, tk.blue, tk.orange)))),
                  // css .hc-legend: match swatch (accent .35) and close match swatch (amber .5)
                  Padding(
                    key: const ValueKey('healthLegend'),
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(width: 12, height: 12, decoration: BoxDecoration(color: tk.accent.withValues(alpha: .35), borderRadius: BorderRadius.circular(3))),
                        const SizedBox(width: 4),
                        Text(t('healthLegendGame'), style: GsText.small.copyWith(color: tk.textSecondary)),
                      ]),
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(width: 12, height: 12, decoration: BoxDecoration(color: const Color(0xFFF59E0B).withValues(alpha: .5), borderRadius: BorderRadius.circular(3))),
                        const SizedBox(width: 4),
                        Flexible(child: Text(t('healthLegendClose'), style: GsText.small.copyWith(color: tk.textSecondary))),
                      ]),
                    ]),
                  ),
                  PsHint(w.d.restAssumed ? '${t('healthRestAssumed')} ${t('healthNote')}' : t('healthNote')),
                ]),
              ),
              GsCard(
                onTap: () => showHealthDetails(context),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  PsCardTitle(t('healthZonesTitle'), icon: 'target'),
                  ZoneRows(zones: w.d.zones!, zoneMin: w.d.zoneMin!),
                ]),
              ),
            ],
            GsCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                PsCardTitle(t('healthGamesIn'), icon: 'scoreboard'),
                for (var i = 0; i < w.d.segs.length; i++)
                  PsRow(
                    last: i == w.d.segs.length - 1,
                    child: Row(children: [
                      SizedBox(width: 24, child: Text('${i + 1}', style: GsText.body.copyWith(fontWeight: FontWeight.w800, color: tk.text))),
                      Expanded(child: Text('${w.d.segs[i].mine} - ${w.d.segs[i].their}${w.d.segs[i].won ? ' ✔' : ''}', style: GsText.body.copyWith(fontWeight: FontWeight.w700, color: w.d.segs[i].close ? tk.orange : tk.text))),
                      Text('${w.d.segs[i].len} ${t('minShort')}', style: GsText.small.copyWith(fontSize: 13, color: tk.textSecondary)),
                      SizedBox(width: 74, child: Text(w.d.segs[i].avg != null ? '${w.d.segs[i].avg} bpm' : '', textAlign: TextAlign.right, style: GsText.small.copyWith(color: tk.textMuted))),
                    ]),
                  ),
              ]),
            ),
            GsButton(label: t('healthOpenSession'), icon: 'sessions', kind: GsButtonKind.secondary, onPressed: () => context.push(Routes.sessionPath(sid, tab: 'games'))),
            Padding(padding: const EdgeInsets.all(8), child: Text(t('healthSource'), textAlign: TextAlign.center, style: GsText.small.copyWith(color: muted))),
          ]);
  }
}

/// css `.wk-hero` gradient (160deg #14532d, #15803d 55%, #0f766e): a fixed web colour, not a palette token
const List<Color> _wkHero = [Color(0xFF14532D), Color(0xFF15803D), Color(0xFF0F766E)];

// ------------------------------------------------------------------------------------------------ health details (private)

/// The private "Health details" form (js healthDetailsHtml / saveHealth). Embedded by P1 as profile sub page `health`
/// (`HealthDetailsCard()`), also opened as a sheet from here. Writes only userPrivate/{uid}.health.
Future<void> showHealthDetails(BuildContext context) => showSheet<void>(context, (c) => const SizedBox(height: 640, child: SingleChildScrollView(child: HealthDetailsCard())));

class HealthDetailsCard extends ConsumerStatefulWidget {
  const HealthDetailsCard({super.key});
  @override
  ConsumerState<HealthDetailsCard> createState() => _HealthDetailsState();
}

class _HealthDetailsState extends ConsumerState<HealthDetailsCard> {
  late final HealthProfile h = ref.read(myHealthProvider);
  String num0(double? v) => v == null ? '' : (v == v.roundToDouble() ? '${v.toInt()}' : '$v');
  late final weight = TextEditingController(text: num0(h.weightKg));
  late final height = TextEditingController(text: num0(h.heightCm));
  late final rest = TextEditingController(text: num0(h.restHr));
  late final max = TextEditingController(text: num0(h.maxHr));
  late final goal = TextEditingController(text: num0(h.weeklyGoal));
  late final notes = TextEditingController(text: h.notes);
  late String sex = h.sex;

  @override
  Widget build(BuildContext context) {
    final age = ref.watch(myAgeProvider);
    final cur = HealthProfile(maxHr: double.tryParse(max.text.replaceAll(',', '.')), restHr: double.tryParse(rest.text.replaceAll(',', '.')));
    final zones = healthZones(cur, age), auto = healthMaxHr(const HealthProfile(), age);
    final gid = ref.watch(currentGroupIdProvider), uid = ref.watch(currentUidProvider) ?? '';
    final ms = gid == null ? const <MatchDoc>[] : (ref.watch(groupMatchesProvider(gid)).value ?? const <MatchDoc>[]);
    final ss = gid == null ? const <SessionDoc>[] : (ref.watch(groupSessionsProvider(gid)).value ?? const <SessionDoc>[]);
    final tot = healthTotals(h, uid, [for (final m in ms) HMatch.fromDoc(m)], [for (final s in ss) HSession(id: s.id, date: s.date, time: s.time)], '');
    final tk = AppTokens.of(context);
    Widget num(TextEditingController c, String label, String hint, String? helper, int max) => Padding(
          padding: const EdgeInsets.only(bottom: Gs.groupGap),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            GsInput(controller: c, label: label, hint: hint, group: false, inputFormatters: [LengthLimitingTextInputFormatter(max)], keyboardType: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => setState(() {})),
            if (helper != null) PsHint(helper),
          ]),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GsIcon('lock', size: 16, color: tk.textMuted),
          const SizedBox(width: 6),
          Expanded(child: Text('${t('healthPrivate')} ${tx('fl_p6_healthPrivateNote')}', style: GsText.small.copyWith(color: tk.textMuted))),
        ]),
        const SizedBox(height: Gs.s3),
        num(weight, '${t('healthWeight')} (kg)', '70', t('healthWeightHint'), 5),
        num(height, '${t('healthHeight')} (cm)', '172', null, 5),
        Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(t('healthSex'), style: GsText.formLabel.copyWith(color: tk.textSecondary))),
        GsChips(children: [
          for (final x in [('', 'healthSexNone'), ('m', 'healthSexM'), ('f', 'healthSexF')]) GsChip(t(x.$2), selected: sex == x.$1, onTap: () => setState(() => sex = x.$1)),
        ]),
        num(rest, '${t('healthRest')} (bpm)', '62', t('healthRestHint'), 5),
        num(max, '${t('healthMax')} (bpm)', auto != null ? '$auto' : '184', auto != null && max.text.isEmpty ? t('healthMaxAuto', {'n': auto}) : t('healthMaxHint'), 5),
        num(goal, t('healthGoal'), '2', t('healthGoalHint'), 5),
        GsInput(controller: notes, label: t('healthNotes'), hint: t('healthNotesHint'), maxLines: 3, inputFormatters: [LengthLimitingTextInputFormatter(300)]),
        GsButton(
          label: t('save'),
          onPressed: () async {
            final p = validateHealthInput(weight: weight.text, height: height.text, rest: rest.text, max: max.text, goal: goal.text, sex: sex, notes: notes.text);
            if (p == null) return showToast(context, t('healthRange'));
            final repos = ref.read(reposProvider);
            // merge: the owner's other private fields (dob, mine) stay; rules allow only the health keys
            await runWrite(context, () => repos.userPrivate.putMap(uid, {'health': p.toMap()}, merge: true), ok: '${t('save')} ✔');
          },
        ),
        const SizedBox(height: Gs.s4),
        GsSectionTitle(t('healthMyZones')),
        if (zones != null) ...[
          for (final z in zones)
            Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Row(children: [SizedBox(width: 36, child: Text(z.id, style: GsText.body.copyWith(fontWeight: FontWeight.w800, color: tk.text))), Text('${z.lo} – ${z.hi} bpm', style: GsText.body.copyWith(color: tk.textSecondary))])),
          PsHint(t(cur.restHr != null && cur.restHr! > 0 ? 'healthZonesKarvonen' : 'healthZonesPct')),
        ] else
          Text(t('healthNoZones'), style: GsText.small.copyWith(color: tk.textMuted)),
        const SizedBox(height: Gs.s3),
        GsSectionTitle(t('healthTotals')),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Fact(t('healthSessions'), '${tot.sessions}', null),
          _Fact(t('gamesWord'), '${tot.games}', null),
          _Fact(t('healthMinOnCourt'), '${tot.minutes}', null),
          if (tot.hasKcal) _Fact(t('healthKcal'), '${tot.kcal}', null),
        ]),
        PsHint(t('healthDisclaimer'), top: 8),
      ]),
    );
  }
}

/// Workout (js shareWorkoutNow) as the card data
WorkoutCard workoutCardFor(Workout w, String dateLabel) => WorkoutCard(
      date: dateLabel,
      time: w.time,
      totalMin: w.totalMin,
      onCourt: w.onCourt,
      games: w.games,
      wins: w.d.segs.where((g) => g.won).length,
      kcal: w.kcal,
      avg: w.avg,
      peak: w.peak,
      zoneMin: w.zoneMin,
      segs: [for (final g in w.d.segs) (g.won, g.close)],
      segScores: [for (final g in w.d.segs) (g.mine, g.their)],
      close: w.d.close,
      hr: hrSeriesFor(w),
    );

/// Heart-rate line data of a workout (null without a pulse series)
HrSeries? hrSeriesFor(Workout w) {
  final pts = w.d.pts, zones = w.d.zones, peak = w.peak;
  if (pts == null || pts.length < 2 || peak == null) return null;
  return HrSeries(
    pts: pts,
    zoneLo: [for (final z in zones ?? const <HZone>[]) z.lo],
    spans: [for (final g in w.d.segs) (g.s, g.e, g.close)],
    timeMin: w.timeMin > 0 ? w.timeMin : w.totalMin,
    peak: peak,
  );
}

/// Week / month / year on the Health page (js shareOverviewNow) as the card data
OverviewCard overviewCardFor(String title, String kind, RangeSummary sum) {
  final n = sum.buckets.length;
  String lab(HBucket b, int i) => kind == 'week'
      ? const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][b.date.weekday - 1]
      : kind == 'year'
          ? monthShort(b.date.month - 1)
          : ((i + 1) % 7 == 1 ? '${i + 1}' : '');
  final days = {for (final w in sum.items) kind == 'year' ? w.date.substring(0, 7) : w.date};
  return OverviewCard(
    title: title,
    kind: kind,
    totalMin: sum.totalMin,
    sessions: sum.sessions,
    games: sum.games,
    kcal: sum.hasKcal ? sum.kcal : null,
    avg: sum.avg,
    zoneMin: sum.hasZones ? sum.zoneMin : null,
    active: days.length,
    avgBucket: sum.avgBucket,
    buckets: [for (var i = 0; i < n; i++) (lab(sum.buckets[i], i), sum.buckets[i].min)],
  );
}

/// One card per game day of the range, oldest first (js shareOverviewNow list + drawWeekSessionCard)
List<(String, WeekSessionCard)> weekPicksFor(String title, String kind, RangeSummary sum) {
  final items = [...sum.items]..sort((a, b) => ('${a.date}${a.time}').compareTo('${b.date}${b.time}'));
  final buckets = [
    for (var i = 0; i < sum.buckets.length; i++)
      (
        sum.buckets[i].key,
        kind == 'week'
            ? const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][sum.buckets[i].date.weekday - 1]
            : kind == 'year'
                ? monthShort(sum.buckets[i].date.month - 1)
                : ((i + 1) % 7 == 1 ? '${i + 1}' : ''),
        sum.buckets[i].min,
      ),
  ];
  return [
    for (var i = 0; i < items.length; i++)
      (
        '${fmtDate(items[i].date)}${items[i].time.isEmpty ? '' : ' · ${items[i].time}'}',
        WeekSessionCard(
          workout: workoutCardFor(items[i], fmtDate(items[i].date)),
          dateKey: items[i].date,
          title: title,
          kind: kind,
          totalMin: sum.totalMin,
          buckets: buckets,
          index: i,
          count: items.length,
        ),
      ),
  ];
}
