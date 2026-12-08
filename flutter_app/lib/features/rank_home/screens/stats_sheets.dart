import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../_contracts.dart';
import '../logic/stats_core.dart';
import '../logic/stats_helpers.dart';
import '../state/providers.dart';
import '../widgets/rh_widgets.dart';

/// js showRankingHelp
Future<void> showRankingHelp(BuildContext context, WidgetRef ref) {
  final cap = ref.read(currentGroupProvider)?.maxPoints ?? 31;
  final text = context
      .t('rankHelpHtml')
      .replaceAll('{start}', '$ratingStart'.replaceAll('.0', ''))
      .replaceAll('{k}', '$ratingK'.replaceAll('.0', ''))
      .replaceAll('{min}', '$rankMinMatches')
      .replaceAll('{pmin}', '$pairMinMatches')
      .replaceAll('{cap}', '$cap');
  return showRhSheet<void>(context, title: context.t('howRankingWorks'), builder: (ctx) => SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), child: HtmlLite(text)));
}

/// js openBadgesSheet: every badge, earned in colour, locked in grey with its progress
Future<void> showBadgesSheet(BuildContext context, WidgetRef ref, String uid) {
  return showRhSheet<void>(
    context,
    title: context.t('badges'),
    icon: Icons.military_tech_outlined,
    full: false,
    builder: (ctx) => Consumer(builder: (ctx, ref, _) {
      final k = AppTokens.of(ctx);
      final e = ref.watch(statsEngineProvider);
      final list = badgesFor(e, uid, ref.watch(currentSessionsProvider));
      return GridView.count(
        key: const ValueKey('badgeGrid'),
        shrinkWrap: true,
        crossAxisCount: 2,
        childAspectRatio: 2.1,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        children: [
          for (final b in list)
            Container(
              key: ValueKey('badge-${b.key}'),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: b.earned ? k.primaryLight : k.border)),
              child: Opacity(
                opacity: b.earned ? 1 : 0.6,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Row(children: [
                    GsIcon(b.icon, size: 22, color: b.earned ? const Color(0xFFF59E0B) : k.textMuted),
                    const SizedBox(width: 8),
                    Expanded(child: Text(ctx.t('badge_${b.key}'), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: k.text, fontWeight: FontWeight.w700, fontSize: 13))),
                  ]),
                  const SizedBox(height: 6),
                  ClipRRect(borderRadius: BorderRadius.circular(3), child: LinearProgressIndicator(value: b.percent / 100, minHeight: 5, color: b.earned ? const Color(0xFFF59E0B) : k.accent, backgroundColor: k.chipBg)),
                  const SizedBox(height: 4),
                  Text(b.earned ? ctx.t('badgeEarned') : badgeProgress(ctx, b), style: TextStyle(color: k.textMuted, fontSize: 12)),
                ]),
              ),
            ),
        ],
      );
    }),
  );
}

/// js badgeProgText
String badgeProgress(BuildContext context, BadgeState b) {
  if (b.earned) return '✔';
  if (b.best) return context.t('badgeBestN', {'n': b.value});
  return b.need > 1 ? '${b.value}/${b.need}' : '–';
}

/// js openProgress: rating and results of one player in a period (a sheet since v257)
Future<void> showProgressSheet(BuildContext context, WidgetRef ref, String uid) {
  return showRhSheet<void>(
    context,
    title: context.t('progress'),
    icon: Icons.show_chart,
    builder: (ctx) => ProgressBody(initialUid: uid),
  );
}

class ProgressBody extends ConsumerStatefulWidget {
  const ProgressBody({super.key, required this.initialUid});
  final String initialUid;
  @override
  ConsumerState<ProgressBody> createState() => _ProgressBodyState();
}

class _ProgressBodyState extends ConsumerState<ProgressBody> {
  late String uid = widget.initialUid;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final e = ref.watch(statsEngineProvider);
    final scope = ref.watch(statsScopeProvider);
    final nameOf = ref.watch(userNameProvider);
    final uids = e.elo.players.keys.toList();
    if (!uids.contains(uid)) uids.insert(0, uid);
    final f = e.from(scope);
    final p = e.elo.players[uid];
    final games = e.myGames(uid, f);
    final all = e.matches.where((m) => m.has(uid) && (f.isEmpty || m.date.compareTo(f) >= 0)).toList();
    final children = <Widget>[
      RhCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DropdownButtonFormField<String>(
            key: const ValueKey('progressPlayer'),
            initialValue: uid,
            isExpanded: true,
            items: [for (final u in uids) DropdownMenuItem(value: u, child: Text(nameOf(u), overflow: TextOverflow.ellipsis))],
            onChanged: (v) => setState(() => uid = v ?? uid),
          ),
          const SizedBox(height: 10),
          ScopeChips(scope: scope, onChanged: (s) => setStatsScope(ref, s)),
        ]),
      ),
    ];
    if (p == null || all.isEmpty) {
      children.add(EmptyBox(context.t('noGamesInPeriod'), icon: 'chart'));
      return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), shrinkWrap: true, children: children);
    }
    var startR = ratingStart;
    for (final h in p.history) {
      if (h.at.compareTo(f) < 0) startR = h.r;
    }
    final inP = [for (final h in p.history) if (h.at.compareTo(f) >= 0) h];
    final endR = inP.isNotEmpty ? inP.last.r : startR;
    final sfp = e.statsFor(uid, scope);
    final w = games.where((x) => x.won).length, l = games.length - w;
    final mins = all.fold<int>(0, (s, m) => s + m.minutes);
    final pts = games.fold<int>(0, (s, x) => s + x.pts);
    children.add(RhCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(context.t('ratingWord'), style: TextStyle(color: k.textMuted, fontSize: 12)),
          Text('${pct(w, games.length)} ${context.t('winRate')}', style: TextStyle(color: k.textMuted, fontSize: 12)),
        ]),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.end, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${jsRound(endR).toInt()}', key: const ValueKey('progressRating'), style: TextStyle(color: k.text, fontSize: 32, fontWeight: FontWeight.w800)),
            const SizedBox(width: 8),
            Padding(padding: const EdgeInsets.only(bottom: 6), child: TrendText(trendDelta(endR, startR))),
          ]),
          Text(fmtWL(w, l), key: const ValueKey('progressWl'), style: TextStyle(color: k.text, fontSize: 24, fontWeight: FontWeight.w800)),
        ]),
        SparkChart([startR, ...inP.map((h) => h.r)], height: 90, startHollow: true),
        Wrap(spacing: 12, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.circle_outlined, size: 10, color: k.accent),
            const SizedBox(width: 4),
            Text('${context.t('startWord')} ${jsRound(startR).toInt()}', style: TextStyle(color: k.textMuted, fontSize: 12)),
          ]),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.circle, size: 10, color: k.accent),
            const SizedBox(width: 4),
            Text(context.t('gamesDots', {'n': inP.length}), style: TextStyle(color: k.textMuted, fontSize: 12)),
          ]),
        ]),
      ]),
    ));
    Widget stat(String v, String lab) => Expanded(child: Column(children: [Text(v, style: TextStyle(color: k.text, fontSize: 18, fontWeight: FontWeight.w800)), Text(lab, style: TextStyle(color: k.textMuted, fontSize: 12))]));
    String streak(int s) => s > 0 ? '$s${context.t('winShort')}' : s < 0 ? '${-s}${context.t('lossShort')}' : '–';
    children.add(RhCard(
      child: Row(children: [
        stat('${all.length}', context.t('gamesWord')),
        stat('$mins', context.t('minShort')),
        stat(games.isNotEmpty ? '${pts / games.length >= 0 ? '+' : ''}${(pts / games.length).toStringAsFixed(1)}' : '0', context.t('ptsPerGame')),
        stat(streak(sfp.streakNow), context.t('streak')),
      ]),
    ));
    final ins = pairInsights(e, uid, games, scope);
    if (ins != null) {
      Widget pairRow(PartnerRow x, String label, bool good) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              RhAvatarStack([uid, x.uid], size: 28),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: TextStyle(color: good ? k.stSettled : k.cRemind, fontSize: 12, fontWeight: FontWeight.w700)),
                Text('${nameOf(uid)} & ${nameOf(x.uid)}', style: TextStyle(color: k.text, fontWeight: FontWeight.w700)),
                Text('${fmtWL(x.w, x.l)} · ${pct(x.w, x.n)}', style: TextStyle(color: k.textMuted, fontSize: 12)),
              ])),
            ]),
          );
      children.add(RhCard(
        key: const ValueKey('pairInsights'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [GsIcon('users', size: 14, color: k.textSecondary), const SizedBox(width: 6), Text(context.t('bestWorstPair'), style: TextStyle(color: k.textSecondary, fontWeight: FontWeight.w700))]),
          const SizedBox(height: 6),
          if (ins.best == null) Text(context.t('bestPartnerNone', {'n': minPartnerGames}), style: TextStyle(color: k.textMuted)) else ...[pairRow(ins.best!, context.t('bestPartner'), true), if (ins.worst != null) pairRow(ins.worst!, context.t('worstPartner'), false)],
          const SizedBox(height: 8),
          Row(children: [GsIcon('chart', size: 13, color: k.textSecondary), const SizedBox(width: 6), Text(context.t('insTipsTitle'), style: TextStyle(color: k.textSecondary, fontWeight: FontWeight.w700, fontSize: 13))]),
          for (final tip in ins.tips)
            Padding(padding: const EdgeInsets.only(top: 4), child: Text('• ${context.t(tip.key, {'name': tip.uid == null ? '' : nameOf(tip.uid!)})}', style: TextStyle(color: k.textSecondary, fontSize: 14))),
        ]),
      ));
    }
    final buckets = progressBuckets(e, uid, scope);
    final byWeek = scope == 'month';
    children.add(SectionTitle(context.t(byWeek ? 'byWeek' : 'byMonth')));
    children.add(RhCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Column(children: [
        for (final b in buckets)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(byWeek ? context.t('weekOf', {'d': fmtDateIso(b.key, lang: context.lang)}) : monthYearOf(int.parse(b.key.substring(0, 4)), int.parse(b.key.substring(5, 7)) - 1, lang: context.lang), style: TextStyle(color: k.text, fontWeight: FontWeight.w700)),
                Text('${b.n} ${context.t('gamesWord')} · ${fmtWL(b.w, b.l)}${b.w + b.l > 0 ? ' · ${pct(b.w, b.w + b.l)}' : ''}${b.min > 0 ? ' · ${b.min} ${context.t('minShort')}' : ''}', style: TextStyle(color: k.textMuted, fontSize: 12)),
              ])),
              Text('${jsRound(b.rating).toInt()}', style: TextStyle(color: k.text, fontWeight: FontWeight.w700)),
              const SizedBox(width: 6),
              TrendText(trendDelta(b.rating, b.prev)),
            ]),
          ),
      ]),
    ));
    return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), shrinkWrap: true, children: children);
  }
}

/// The row of scope buttons (js scopeChipsHtml)
class ScopeChips extends StatelessWidget {
  const ScopeChips({super.key, required this.scope, required this.onChanged});
  final String scope;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => SegChips<String>(
        value: scope,
        options: [for (final s in statsScopes) (s.$1, context.t(s.$2))],
        onChanged: onChanged,
      );
}
