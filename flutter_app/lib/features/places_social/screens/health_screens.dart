import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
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

String _fmtKcal(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');

// ------------------------------------------------------------------------------------------------ overview

/// Health overview (js renderHealthPage): week / month / year, minutes bars, heart rate trend over my zones, zones, workouts.
class HealthScreen extends ConsumerStatefulWidget {
  const HealthScreen({super.key});
  @override
  ConsumerState<HealthScreen> createState() => _HealthScreenState();
}

class _HealthScreenState extends ConsumerState<HealthScreen> {
  String kind = 'week';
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
            Expanded(child: Text(fmtDate(w.date), style: const TextStyle(fontWeight: FontWeight.w700))),
            Text('${hmm(tot)}${kc > 0 ? '  $kc ${t('healthKcalUnit')}' : ''}', style: Theme.of(context).textTheme.bodySmall),
          ]),
        ));
        lastDate = w.date;
      }
      rows.add(GsCard(
        onTap: () => context.push(Routes.workoutPath(w.sid)),
        child: Row(children: [
          Icon(Icons.sports_tennis, color: tk.accent),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('healthBadminton'), style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('${hmm(w.totalMin)}${w.kcal != null ? '  ${_fmtKcal(w.kcal!)} ${t('healthKcalUnit')}' : ''}', style: Theme.of(context).textTheme.bodySmall),
          ])),
          Text(w.time, style: Theme.of(context).textTheme.bodySmall),
        ]),
      ));
    }
    return Scaffold(
      appBar: AppBar(title: Text(t('healthTitle')), leading: BackButton(onPressed: () => context.canPop() ? context.pop() : context.go(Routes.homePath()))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        SegmentedButton<String>(
          segments: [ButtonSegment(value: 'week', label: Text(t('healthWeek'))), ButtonSegment(value: 'month', label: Text(t('healthMonth'))), ButtonSegment(value: 'year', label: Text(t('healthYear')))],
          selected: {kind},
          onSelectionChanged: (s) => setState(() {
            kind = s.first;
            off = 0;
          }),
        ),
        GsCard(
          child: Column(children: [
            Row(children: [
              IconButton(onPressed: () => setState(() => off--), icon: const Icon(Icons.chevron_left), tooltip: t('healthPrev')),
              Expanded(child: Center(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)))),
              IconButton(onPressed: off >= 0 ? null : () => setState(() => off++), icon: const Icon(Icons.chevron_right), tooltip: t('healthNext')),
            ]),
            Text('${hmm(sum.totalMin)} ${t('hShort').trim()}', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _Fact(t('healthKcal'), sum.hasKcal ? _fmtKcal(sum.kcal) : '–', tk.orange),
              _Fact(t('healthAvgBpm'), '${sum.avg ?? '–'}', tk.red),
              _Fact(t('healthSessions'), '${sum.sessions}', null),
              _Fact(t('gamesWord'), '${sum.games}', null),
            ]),
            const SizedBox(height: 8),
            SizedBox(height: 170, child: CustomPaint(size: Size.infinite, painter: _BarsPainter(sum, range, tk.accent, Theme.of(context).colorScheme.onSurfaceVariant, t('healthAvgLine')))),
          ]),
        ),
        GsCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('healthHeartRate'), style: Theme.of(context).textTheme.titleMedium),
            if (zones == null)
              Text(t('healthNoZones'), style: Theme.of(context).textTheme.bodySmall)
            else ...[
              SizedBox(height: 200, child: CustomPaint(size: Size.infinite, painter: _TrendPainter(healthTrendPoints(sum.items, range), zones, Theme.of(context).colorScheme.onSurfaceVariant, tk.accent, tk.red, t('healthNoWorkouts')))),
              Row(children: [Icon(Icons.circle, size: 10, color: tk.accent), Text(' ${t('healthAvgBpm')}   '), Icon(Icons.circle, size: 10, color: tk.red), Text(' ${t('healthPeakBpm')}')]),
            ],
          ]),
        ),
        Wrap(spacing: 8, children: [
          OutlinedButton.icon(onPressed: () => showHealthDetails(context), icon: const Icon(Icons.person_outline, size: 16), label: Text(t('healthDetails'))),
          OutlinedButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _summaryText(label, sum)));
              showToast(context, tx('fl_p6_copied'));
            },
            icon: const Icon(Icons.copy, size: 16),
            label: Text(tx('fl_p6_copySummary')),
          ),
        ]),
        GsCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('healthZonesTitle'), style: Theme.of(context).textTheme.titleMedium),
            if (zones == null) ...[
              Text(t('healthNoZones'), style: Theme.of(context).textTheme.bodySmall),
              OutlinedButton(onPressed: () => showHealthDetails(context), child: Text(t('healthAddDetails'))),
            ] else
              ZoneRows(zones: zones, zoneMin: sum.hasZones ? sum.zoneMin : const [0, 0, 0, 0, 0]),
          ]),
        ),
        if (sum.items.isEmpty) EmptyBox(t('healthEmpty'), icon: Icons.scoreboard_outlined),
        ...rows,
        Padding(padding: const EdgeInsets.all(8), child: Text(t('healthSource'), style: Theme.of(context).textTheme.bodySmall)),
      ]),
    );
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
  Widget build(BuildContext context) => Expanded(
        child: Column(children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis),
          Text(value, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: color)),
        ]),
      );
}

/// Zone rows (js healthZoneRowsHtml): number, name, a bar as long as the time spent, minutes, my own bpm range
class ZoneRows extends StatelessWidget {
  const ZoneRows({super.key, required this.zones, required this.zoneMin});
  final List<HZone> zones;
  final List<int> zoneMin;
  @override
  Widget build(BuildContext context) {
    final top = zoneMin.fold<int>(1, (a, b) => b > a ? b : a);
    return Column(children: [
      for (final z in zones.reversed)
        Builder(builder: (_) {
          final i = int.parse(z.id.substring(1)) - 1;
          final m = zoneMin[i];
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              SizedBox(width: 18, child: Text('${i + 1}', style: const TextStyle(fontWeight: FontWeight.w800))),
              SizedBox(width: 84, child: Text(t('healthZone${i + 1}'), overflow: TextOverflow.ellipsis)),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(widthFactor: m == 0 ? 0 : (m / top).clamp(.06, 1.0), child: Container(height: 10, decoration: BoxDecoration(color: _zc(i), borderRadius: BorderRadius.circular(5)))),
                ),
              ),
              SizedBox(width: 56, child: Text(m > 0 ? '$m ${t('minShort')}' : '', textAlign: TextAlign.right)),
              SizedBox(width: 78, child: Text('${z.lo}-${z.hi} bpm', textAlign: TextAlign.right, style: Theme.of(context).textTheme.bodySmall)),
            ]),
          );
        }),
    ]);
  }
}

// ------------------------------------------------------------------------------------------------ painters

void _label(Canvas c, String text, Offset at, Color color, {TextAlign align = TextAlign.left, double size = 11, FontWeight w = FontWeight.w400}) {
  final tp = TextPainter(text: TextSpan(text: text, style: TextStyle(color: color, fontSize: size, fontWeight: w)), textDirection: TextDirection.ltr, textAlign: align)..layout();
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
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    Widget tile(String label, String val, String unit, [Color? col]) => Expanded(
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(fontSize: 11, color: col ?? muted)),
              Text('$val${unit.isEmpty ? '' : ' $unit'}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ]),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text(t('healthBadminton')), leading: BackButton(onPressed: () => context.canPop() ? context.pop() : context.go('/health'))),
      body: w == null
          ? EmptyBox(t('healthNoWorkouts'), icon: Icons.scoreboard_outlined)
          : ListView(padding: const EdgeInsets.all(12), children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(gradient: LinearGradient(colors: [tk.primary, tk.accent]), borderRadius: BorderRadius.circular(18)),
                child: Column(children: [
                  Text(t('healthBadminton'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  Text(hmm(w.totalMin), style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.w800)),
                  Text('${t('healthOnCourtTile')} ${hmm(w.onCourt)} + ${t('healthRestTile')} ${hmm((w.totalMin - w.onCourt).clamp(0, 99999))}', style: const TextStyle(color: Colors.white70)),
                  Text('${fmtDate(w.date)}${w.time.isEmpty ? '' : ' ${w.time}'}', style: const TextStyle(color: Colors.white70)),
                ]),
              ),
              GsCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('healthWorkoutDetails'), style: Theme.of(context).textTheme.titleMedium),
                  Row(children: [tile(t('healthDuration'), hmm(w.totalMin), '', tk.accent), tile(t('healthActiveEnergy'), w.kcal != null ? _fmtKcal(w.kcal!) : '–', t('healthKcalUnit'), tk.orange)]),
                  Row(children: [
                    tile(t('healthTotalEnergy'), w.d.kcal != null ? _fmtKcal(w.d.kcal!.total) : '–', t('healthKcalUnit'), tk.orange),
                    tile(t('healthAvgHr'), '${w.d.avg ?? '–'}', 'bpm', tk.red),
                  ]),
                  Row(children: [
                    tile(t('healthMaxHrTile'), '${w.d.peak ?? '–'}', 'bpm', tk.red),
                    tile(t('healthRecordTile'), '${w.d.segs.where((g) => g.won).length}–${w.d.segs.where((g) => !g.won).length}', '', tk.accent),
                  ]),
                  if (w.d.kcal == null) OutlinedButton(onPressed: () => showHealthDetails(context), child: Text(t('healthAddDetails'))),
                ]),
              ),
              if (w.d.pts != null) ...[
                GsCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t('healthChartTitle'), style: Theme.of(context).textTheme.titleMedium),
                    Text(t('healthChartLegend'), style: Theme.of(context).textTheme.bodySmall),
                    SizedBox(height: 220, child: CustomPaint(size: Size.infinite, painter: _ZoneChartPainter(w.d, muted, tk.blue, tk.orange))),
                    if (w.d.restAssumed) Text('${t('healthRestAssumed')} ${t('healthNote')}', style: Theme.of(context).textTheme.bodySmall) else Text(t('healthNote'), style: Theme.of(context).textTheme.bodySmall),
                  ]),
                ),
                GsCard(
                  onTap: () => showHealthDetails(context),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t('healthZonesTitle'), style: Theme.of(context).textTheme.titleMedium),
                    ZoneRows(zones: w.d.zones!, zoneMin: w.d.zoneMin!),
                  ]),
                ),
              ],
              GsCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('healthGamesIn'), style: Theme.of(context).textTheme.titleMedium),
                  for (var i = 0; i < w.d.segs.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        SizedBox(width: 24, child: Text('${i + 1}', style: const TextStyle(fontWeight: FontWeight.w800))),
                        Expanded(child: Text('${w.d.segs[i].mine} - ${w.d.segs[i].their}${w.d.segs[i].won ? ' ✔' : ''}', style: TextStyle(fontWeight: FontWeight.w700, color: w.d.segs[i].close ? tk.orange : null))),
                        Text('${w.d.segs[i].len} ${t('minShort')}'),
                        SizedBox(width: 74, child: Text(w.d.segs[i].avg != null ? '${w.d.segs[i].avg} bpm' : '', textAlign: TextAlign.right)),
                      ]),
                    ),
                ]),
              ),
              OutlinedButton.icon(onPressed: () => context.push(Routes.sessionPath(sid, tab: 'games')), icon: const Icon(Icons.event_note, size: 16), label: Text(t('healthOpenSession'))),
              Padding(padding: const EdgeInsets.all(8), child: Text(t('healthSource'), style: Theme.of(context).textTheme.bodySmall)),
            ]),
    );
  }
}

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
    Widget num(TextEditingController c, String label, String hint, String? helper, int max) => TextField(
          controller: c,
          maxLength: max,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: label, hintText: hint, helperText: helper, counterText: ''),
        );
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [const Icon(Icons.lock_outline, size: 16), const SizedBox(width: 6), Expanded(child: Text('${t('healthPrivate')} ${tx('fl_p6_healthPrivateNote')}', style: Theme.of(context).textTheme.bodySmall))]),
        num(weight, '${t('healthWeight')} (kg)', '70', t('healthWeightHint'), 5),
        num(height, '${t('healthHeight')} (cm)', '172', null, 5),
        const SizedBox(height: 8),
        Text(t('healthSex'), style: Theme.of(context).textTheme.labelLarge),
        Wrap(spacing: 6, children: [
          for (final x in [('', 'healthSexNone'), ('m', 'healthSexM'), ('f', 'healthSexF')]) ChoiceChip(label: Text(t(x.$2)), selected: sex == x.$1, onSelected: (_) => setState(() => sex = x.$1)),
        ]),
        num(rest, '${t('healthRest')} (bpm)', '62', t('healthRestHint'), 5),
        num(max, '${t('healthMax')} (bpm)', auto != null ? '$auto' : '184', auto != null && max.text.isEmpty ? t('healthMaxAuto', {'n': auto}) : t('healthMaxHint'), 5),
        num(goal, t('healthGoal'), '2', t('healthGoalHint'), 5),
        TextField(controller: notes, maxLength: 300, minLines: 2, maxLines: 3, decoration: InputDecoration(labelText: t('healthNotes'), hintText: t('healthNotesHint'))),
        FilledButton(
          onPressed: () async {
            final p = validateHealthInput(weight: weight.text, height: height.text, rest: rest.text, max: max.text, goal: goal.text, sex: sex, notes: notes.text);
            if (p == null) return showToast(context, t('healthRange'));
            final repos = ref.read(reposProvider);
            // merge: the owner's other private fields (dob, mine) stay; rules allow only the health keys
            await runWrite(context, () => repos.userPrivate.putMap(uid, {'health': p.toMap()}, merge: true), ok: '${t('save')} ✔');
          },
          child: Text(t('save')),
        ),
        const SizedBox(height: 12),
        Text(t('healthMyZones'), style: Theme.of(context).textTheme.titleMedium),
        if (zones != null) ...[
          for (final z in zones) Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Row(children: [SizedBox(width: 36, child: Text(z.id, style: const TextStyle(fontWeight: FontWeight.w800))), Text('${z.lo} – ${z.hi} bpm')])),
          Text(t(cur.restHr != null && cur.restHr! > 0 ? 'healthZonesKarvonen' : 'healthZonesPct'), style: Theme.of(context).textTheme.bodySmall),
        ] else
          Text(t('healthNoZones'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        Text(t('healthTotals'), style: Theme.of(context).textTheme.titleMedium),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Fact(t('healthSessions'), '${tot.sessions}', null),
          _Fact(t('gamesWord'), '${tot.games}', null),
          _Fact(t('healthMinOnCourt'), '${tot.minutes}', null),
          if (tot.hasKcal) _Fact(t('healthKcal'), '${tot.kcal}', null),
        ]),
        Text(t('healthDisclaimer'), style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }
}
