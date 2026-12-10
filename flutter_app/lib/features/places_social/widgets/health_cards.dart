import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../logic/dates.dart';
import '../logic/health_engine.dart';
import '../screens/health_screens.dart' show myWorkoutsProvider;
import '../strings.dart';

/// Path of the Health overview for a range (web openHealth(kind)): week | month | year
String healthPath([String kind = 'week']) => '/health?k=$kind';

/// Web healthDashCardHtml: this week at a glance (bars per day) with paths to the Health pages.
class HealthDashCard extends ConsumerWidget {
  const HealthDashCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final ws = ref.watch(myWorkoutsProvider);
    final sum = healthRangeSummary(ws, healthRangeBounds('week', 0, DateTime.now()));
    final top = sum.buckets.fold<num>(0, (a, b) => b.min > a ? b.min : a);
    final m = top == 0 ? 1 : top;
    Widget path(String icon, String label, String to) => GsPressable(
          onTap: () => context.push(to),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Gs.s2),
            child: Row(children: [
              GsIcon(icon, size: 16, color: k.accent),
              const SizedBox(width: Gs.s2),
              Expanded(child: Text(label, style: GsText.body.copyWith(color: k.text))),
              GsIcon('chevron', size: 14, color: k.textMuted),
            ]),
          ),
        );
    return GsCard(
      key: const ValueKey('healthDashCard'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GsPressable(
          key: const ValueKey('healthDashHead'),
          onTap: () => context.push(healthPath('week')),
          child: Row(children: [
            GsIcon('chart', size: 14, color: k.text),
            const SizedBox(width: 6),
            Expanded(child: Text(tx('healthTitle'), style: GsText.bodyMedium.copyWith(color: k.text, fontWeight: FontWeight.w700))),
            GsIcon('chevron', size: 16, color: k.textMuted),
          ]),
        ),
        const SizedBox(height: Gs.s3),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tx('healthThisWeek'), style: GsText.small.copyWith(color: k.textMuted)),
              Text('${hmm(sum.totalMin)} ${tx('hShort').trim()}', key: const ValueKey('healthDashTotal'), style: GsText.sheetTitle.copyWith(color: k.text, fontWeight: FontWeight.w800)),
              Text(
                '${sum.hasKcal ? '${sum.kcal} ${tx('healthKcalUnit')} · ' : ''}${sum.sessions} ${tx('healthSessions')}${sum.avg != null && sum.avg! > 0 ? ' · ${sum.avg} bpm' : ''}',
                style: GsText.small.copyWith(color: k.textMuted),
              ),
            ]),
          ),
          SizedBox(
            height: 44,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (final b in sum.buckets)
                Container(
                  width: 8,
                  height: (b.min > 0 ? 12 : 4) + (b.min / m) * 32,
                  margin: const EdgeInsets.only(left: 4),
                  decoration: BoxDecoration(color: b.min > 0 ? k.accent : k.fieldBorder, borderRadius: BorderRadius.circular(3)),
                ),
            ]),
          ),
        ]),
        const SizedBox(height: Gs.s2),
        path('calendar', tx('healthWeek'), healthPath('week')),
        path('history', tx('healthMonth'), healthPath('month')),
        path('scoreboard', tx('healthWorkouts'), healthPath('week')),
        path('chart', tx('healthZonesTitle'), healthPath('week')),
        path('user', tx('healthDetails'), Routes.profileSubPath('health')),
      ]),
    );
  }
}

/// Web healthLatestCardHtml: my most recent workout; nothing until I have a timed game.
class HealthLatestCard extends ConsumerWidget {
  const HealthLatestCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ws = ref.watch(myWorkoutsProvider);
    if (ws.isEmpty) return const SizedBox.shrink();
    final w = ws.first, d = w.d, k = AppTokens.of(context);
    String fmtM(num m) => (m / 60).floor() > 0 ? '${(m / 60).floor()} ${tx('hShort')} ${(m % 60).round()} ${tx('minShort')}' : '${m.round()} ${tx('minShort')}';
    Widget tile(String v, String l, {bool hot = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(border: Border.all(color: hot ? k.red : k.fieldBorder), borderRadius: BorderRadius.circular(12)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(v, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: hot ? k.red : k.text)),
            Text(l, style: GsText.small.copyWith(color: k.textMuted)),
          ]),
        );
    final z = d.zoneMin;
    return GsCard(
      key: const ValueKey('healthLatestCard'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          GsIcon('chart', size: 14, color: k.text),
          const SizedBox(width: 6),
          Expanded(child: Text('${tx('healthLatestWorkout')} · ${fmtDate(w.date)} · ${tx('healthEstimate')}', style: GsText.bodyMedium.copyWith(color: k.text, fontWeight: FontWeight.w700))),
        ]),
        const SizedBox(height: Gs.s3),
        Wrap(spacing: Gs.s2, runSpacing: Gs.s2, children: [
          tile(fmtM(d.onCourt), tx('healthOnCourt', {'n': d.segs.length})),
          if (d.kcal != null) tile('${d.kcal!.active}', tx('healthKcal')),
          if (d.pts != null) tile('${d.avg ?? '–'}', tx('healthAvgBpm')),
          if (d.pts != null) tile('${d.peak ?? '–'}', tx('healthPeakBpm'), hot: true),
          if (z != null) tile('${z[2] + z[3] + z[4]} ${tx('minShort')}', tx('healthZ3Up')),
        ]),
        const SizedBox(height: Gs.s3),
        GsButton(key: const ValueKey('healthSeeWorkout'), label: tx('healthSeeWorkout'), kind: GsButtonKind.secondary, onPressed: () => context.push(Routes.workoutPath(w.sid))),
      ]),
    );
  }
}
