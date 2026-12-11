import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/gs_text_util.dart';
import '../../../core/ui/ui.dart';
import '../_contracts.dart';
import '../logic/stats_core.dart';
import '../logic/stats_helpers.dart';
import '../state/providers.dart';
import '../widgets/rh_widgets.dart';
import 'stats_sheets.dart';

/// Level of a player (js playerLevel): the group level set by an admin, else the player's own choice
final playerLevelProvider = Provider<Level? Function(String)>((ref) {
  final gid = ref.watch(currentGroupIdProvider);
  final members = gid == null ? const <MemberDoc>[] : ref.watch(groupMembersProvider(gid)).value ?? const <MemberDoc>[];
  final byUid = {for (final m in members) m.uid: m};
  final users = ref.watch(usersByIdProvider);
  return (uid) => byUid[uid]?.level ?? users[uid]?.selfLevel;
});

/// js renderStats: Ranking | Rivals | Hall of fame tabs (Progress is a sheet)
class StatsScreen extends ConsumerWidget {
  const StatsScreen({super.key, this.initialTab});
  final String? initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final tab = ref.watch(statsTabProvider);
    final group = ref.watch(currentGroupProvider);
    final hof = ref.watch(hofTabBuilderProvider);
    Widget body;
    switch (tab) {
      case 'h2h':
        body = const RivalsTab();
      case 'hof':
        body = hof != null ? hof(context) : EmptyBox(context.t('hofTab'), icon: 'trophy');
      default:
        body = const RankingTab();
    }
    return ListView(
      key: PageStorageKey('stats-$tab'),
      padding: const EdgeInsets.fromLTRB(Gs.s4, 0, Gs.s4, Gs.s5),
      children: [
        PageTitle(icon: 'ranking', text: context.t('navRankings')),
        _StatsTabs(tab: tab, onTab: (t) => ref.read(statsTabProvider.notifier).set(t)),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          child: Row(children: [GsIcon('lock', size: 16, color: k.textMuted), const SizedBox(width: Gs.s2), Expanded(child: Text(context.t('statsPrivate', {'group': group?.name ?? ''}), style: GsText.small.copyWith(color: k.textMuted, fontSize: 13)))]),
        ),
        body,
      ],
    );
  }
}

/// css .seg with icons: three tabs in a bordered box, the active one a solid primary r10
class _StatsTabs extends StatelessWidget {
  const _StatsTabs({required this.tab, required this.onTab});
  final String tab;
  final ValueChanged<String> onTab;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final tabs = [('ranking', 'statsRanking', 'ranking'), ('h2h', 'headToHead', 'users'), ('hof', 'hofTab', 'trophy')];
    return Container(
      padding: const EdgeInsets.all(Gs.s1),
      decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: k.border, width: Gs.bw)),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final x in tabs)
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(left: x == tabs.first ? 0 : Gs.s1),
                child: Semantics(
                  selected: tab == x.$1,
                  button: true,
                  child: GsPressable(
                    key: ValueKey('statsTab-${x.$1}'),
                    onTap: () => onTab(x.$1),
                    child: AnimatedContainer(
                      duration: Gs.dur,
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.symmetric(horizontal: Gs.s2, vertical: 8),
                      decoration: BoxDecoration(color: tab == x.$1 ? k.primary : Colors.transparent, borderRadius: BorderRadius.circular(Gs.rInput)),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        GsIcon(x.$3, size: 18, color: tab == x.$1 ? Colors.white : k.textMuted),
                        const SizedBox(width: 6),
                        Flexible(child: Text(context.t(x.$2), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: GsText.tab.copyWith(color: tab == x.$1 ? Colors.white : k.textMuted, fontWeight: tab == x.$1 ? FontWeight.w600 : FontWeight.w500))),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

// ======================================================================================= Ranking tab

class RankingTab extends ConsumerWidget {
  const RankingTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = ref.watch(statsEngineProvider);
    final scope = ref.watch(statsScopeProvider);
    final expand = ref.watch(rankExpandProvider);
    final me = ref.watch(currentUidProvider) ?? '';
    final recs = e.pairRecordsFor(scope);
    final all = scope == 'all';
    final pairs = stableSorted<PairStats>(e.elo.pairs.values.where((p) => p.comp > 0 && (all || recs.containsKey(p.key))), (a, b) {
      final r = signOf(b.rating - a.rating);
      return r != 0 ? r : b.comp - a.comp;
    });
    final ranked = e.rankedFor(scope);
    final best = bestScoreOf(e, scope);
    final k = AppTokens.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      MyHeroCard(me: me),
      Padding(padding: const EdgeInsets.fromLTRB(4, 4, 0, Gs.s3), child: Row(children: [GsIcon('chart', size: 16, color: k.textMuted), const SizedBox(width: Gs.s2), Text(_scopeLabel(context, scope), style: GsText.body.copyWith(color: k.textMuted))])),
      if (best != null) _BestScoreCard(best),
      SectionTitle('1. ${context.t('pairRank')}'),
      RhCard(
        key: const ValueKey('pairRank'),
        padding: const EdgeInsets.symmetric(vertical: Gs.s2),
        child: pairs.isEmpty
            ? Padding(padding: const EdgeInsets.all(12), child: Text(context.t('noPairsYet', {'n': pairMinMatches}), style: GsText.body.copyWith(color: k.textMuted)))
            : RankList<PairStats>(
                kind: 'pairs',
                list: pairs,
                full: expand.pairs,
                isMine: (p) => p.key.split('+').contains(me),
                isProv: (p) => p.comp < pairMinMatches,
                min: pairMinMatches,
                onToggle: () => ref.read(rankExpandProvider.notifier).set((pairs: !expand.pairs, players: expand.players)),
                row: (p, i) {
                  final us = p.key.split('+');
                  final r = all ? (w: p.wins, l: p.losses) : recs[p.key]!;
                  final nameOf = ref.read(userNameProvider);
                  return RankRow(
                    no: i + 1,
                    mine: us.contains(me),
                    prov: p.comp < pairMinMatches,
                    lead: RhAvatarStack(us, size: 30),
                    title: us.map(nameOf).join(' & '),
                    sub: '${jsRound(p.rating).toInt()} · ${fmtWL(r.w, r.l)}',
                    trend: trendDelta(p.rating, p.monthStart),
                    onTap: () => _openPair(context, ref, us, scope),
                  );
                },
              ),
      ),
      SectionTitle('2. ${context.t('playerRank')}'),
      RhCard(
        key: const ValueKey('playerRank'),
        padding: const EdgeInsets.symmetric(vertical: Gs.s2),
        child: ranked.isEmpty
            ? Padding(padding: const EdgeInsets.all(12), child: Text(context.t('noRankYet', {'n': rankMinMatches}), style: GsText.body.copyWith(color: k.textMuted)))
            : RankList<PlayerStats>(
                kind: 'players',
                list: ranked,
                full: expand.players,
                isMine: (p) => p.uid == me,
                isProv: (p) => p.comp < rankMinMatches,
                min: rankMinMatches,
                onToggle: () => ref.read(rankExpandProvider.notifier).set((pairs: expand.pairs, players: !expand.players)),
                row: (p, i) {
                  final sf = e.statsFor(p.uid, scope);
                  final lvl = ref.read(playerLevelProvider)(p.uid);
                  return RankRow(
                    no: i + 1,
                    mine: p.uid == me,
                    prov: p.comp < rankMinMatches,
                    lead: RhAvatar(p.uid, size: 32),
                    title: ref.read(userNameProvider)(p.uid),
                    level: lvl?.short,
                    sub: '${jsRound(p.rating).toInt()} · ${pct(sf.wins, sf.decided)} · ${fmtWL(sf.wins, sf.losses)}',
                    trend: trendDelta(p.rating, p.monthStart),
                    onTap: () => showProgressSheet(context, ref, p.uid),
                  );
                },
              ),
      ),
    ]);
  }

  static String _scopeLabel(BuildContext c, String scope) => c.t(statsScopes.firstWhere((s) => s.$1 == scope, orElse: () => statsScopes.first).$2);

  /// js statsPairGo: All matches of the pair's first member, partner = the second, same period (3m and 6m have no slot: all time)
  void _openPair(BuildContext context, WidgetRef ref, List<String> us, String scope) {
    if (us.length < 2) return;
    ref.read(maStateProvider.notifier).set(MaState(user: us[0] == ref.read(currentUidProvider) ? null : us[0], partner: us[1]));
    ref.read(maPeriodProvider.notifier).set(scope == 'month' || scope == '1y' ? scope : 'all');
    context.go('/matches-all');
  }
}

/// A short list (top 3 + last 3, or everything when 10 or fewer) with gaps, the faded note and See all (js _rankListHtml)
class RankList<T> extends StatelessWidget {
  const RankList({super.key, required this.kind, required this.list, required this.full, required this.isMine, required this.isProv, required this.min, required this.onToggle, required this.row});
  final String kind;
  final List<T> list;
  final bool full;
  final bool Function(T) isMine;
  final bool Function(T) isProv;
  final int min;
  final VoidCallback onToggle;
  final Widget Function(T, int) row;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final meIdx = list.indexWhere(isMine);
    final items = full ? [for (var i = 0; i < list.length; i++) RankSlice.row(i)] : rankSliceIdx(list.length, meIdx);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final it in items)
        if (it.isGap)
          Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text('· · · ${context.t('rankMore', {'n': it.gap})} · · ·', textAlign: TextAlign.center, style: TextStyle(color: k.textMuted, fontSize: 12)))
        else
          row(list[it.i], it.i),
      if (list.any(isProv)) Padding(padding: const EdgeInsets.fromLTRB(14, 6, 14, 2), child: Text(context.t('provFadedNote', {'min': min}), style: GsText.small.copyWith(color: k.textMuted))),
      if (list.length > rankFullMax)
        GsPressable(
          key: ValueKey('seeAll-$kind'),
          onTap: onToggle,
          child: Padding(padding: const EdgeInsets.symmetric(vertical: Gs.s3), child: Center(child: Text(full ? context.t('seeLess') : context.t('seeAllN', {'n': list.length}), style: GsText.btnSm.copyWith(color: k.accentText(Theme.of(context).brightness))))),
        ),
    ]);
  }
}

class RankRow extends StatelessWidget {
  const RankRow({super.key, required this.no, required this.lead, required this.title, required this.sub, required this.trend, required this.onTap, this.mine = false, this.prov = false, this.level});
  final int no;
  final Widget lead;
  final String title;
  final String sub;
  final int? trend;
  final VoidCallback onTap;
  final bool mine;
  final bool prov;
  final String? level;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Opacity(
      opacity: prov ? 0.6 : 1,
      child: GsPressable(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          color: mine ? k.primary.withValues(alpha: 0.12) : null,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(children: [
            SizedBox(width: 26, child: Text('$no', style: GsText.bodyMedium.copyWith(color: k.textMuted, fontWeight: FontWeight.w700))),
            lead,
            const SizedBox(width: Gs.s3),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: GsText.bodyMedium.copyWith(color: k.text, fontWeight: FontWeight.w700))),
                  if (level != null) ...[const SizedBox(width: 6), LevelTag(level!)],
                ]),
                Text(sub, style: GsText.small.copyWith(color: k.textMuted)),
              ]),
            ),
            Tooltip(message: context.t('ratingMonthHint'), child: TrendText(trend)),
          ]),
        ),
      ),
    );
  }
}

class LevelTag extends StatelessWidget {
  const LevelTag(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1), decoration: BoxDecoration(color: k.chipBg, borderRadius: BorderRadius.circular(Gs.rSm - 2)), child: Text(text, style: GsText.badge.copyWith(color: k.textSecondary, fontSize: 11)));
  }
}

class _BestScoreCard extends ConsumerWidget {
  const _BestScoreCard(this.b);
  final BestScore b;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final nameOf = ref.watch(userNameProvider);
    final m = b.match;
    final g = m.games.isNotEmpty ? m.games.first : const MatchGame(null, null);
    final win = b.winnerIsA ? m.teamA : m.teamB, lose = b.winnerIsA ? m.teamB : m.teamA;
    String names(List<String> team) => (List<String>.of(team)..sort((x, y) => localeCompare(nameOf(x), nameOf(y)))).map(nameOf).join(' & ');
    final hi = (g.a ?? 0) > (g.b ?? 0) ? (g.a ?? 0) : (g.b ?? 0), lo = (g.a ?? 0) > (g.b ?? 0) ? (g.b ?? 0) : (g.a ?? 0);
    return RhCard(
      key: const ValueKey('bestScore'),
      child: Row(children: [
        GsIcon.auto('chart', size: 20),
        const SizedBox(width: Gs.s3),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${context.t('bestScore')}${m.date.isNotEmpty ? ' · ${fmtDateIso(m.date, lang: context.lang)}' : ''}', style: GsText.small.copyWith(color: k.textMuted)),
            Text('${names(win)} $hi–$lo', style: GsText.bodyMedium.copyWith(color: k.text, fontWeight: FontWeight.w700)),
            Text('${context.t('vsWord')} ${names(lose)} · +${b.margin}', style: GsText.small.copyWith(color: k.textMuted)),
          ]),
        ),
      ]),
    );
  }
}

// ======================================================================================= hero card

class MyHeroCard extends ConsumerWidget {
  const MyHeroCard({super.key, required this.me});
  final String me;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final e = ref.watch(statsEngineProvider);
    final scope = ref.watch(statsScopeProvider);
    final nameOf = ref.watch(userNameProvider);
    final p = e.elo.players[me];
    final sf = e.statsFor(me, scope);
    final rk = e.rankOf(me, scope);
    final lvl = ref.watch(playerLevelProvider)(me);
    final ins = e.insightFor(me, scope), tr = e.ratingTrend(me, scope);
    final last = e.formStrip(me, 5);
    final badges = badgesFor(e, me, ref.watch(currentSessionsProvider));
    final got = badges.where((b) => b.earned).length;
    final line = context.t(ins.key, {'n': ins.n ?? '', 'pct': ins.pct ?? '', 'name': ins.uid == null ? '' : nameOf(ins.uid!)});
    String streak() => sf.streakNow > 0 ? '${sf.streakNow}${context.t('winShort')}' : sf.streakNow < 0 ? '${-sf.streakNow}${context.t('lossShort')}' : '–';
    final accent = k.accentText(Theme.of(context).brightness);
    Widget chip(String ic, String v, String label) => Expanded(
          child: Tooltip(
            message: label,
            child: Container(
              height: 48,
              margin: const EdgeInsets.only(right: Gs.s2),
              padding: const EdgeInsets.symmetric(horizontal: Gs.s3),
              decoration: BoxDecoration(color: k.bg, borderRadius: BorderRadius.circular(Gs.rMd)),
              child: Row(children: [
                GsIcon(ic, size: 20, color: k.text),
                const SizedBox(width: Gs.s2),
                Flexible(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [Text(v, maxLines: 1, style: TextStyle(color: k.text, fontSize: 18, fontWeight: FontWeight.w800, height: 1.1)), Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: k.textMuted, fontSize: 13, height: 1.1))])),
              ]),
            ),
          ),
        );
    Widget round(String key, String tip, String icon, VoidCallback on, {Color? fill, Color? fg, bool outlined = true, Widget? child}) => Tooltip(
          message: tip,
          child: GsPressable(
            key: ValueKey(key),
            onTap: on,
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: fill, border: outlined ? Border.all(color: k.border, width: Gs.bwStrong) : null),
              child: child ?? GsIcon(icon, size: 18, color: fg ?? k.textSecondary),
            ),
          ),
        );
    return RhCard(
      key: const ValueKey('myHero'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          RhAvatar(me, size: 56),
          const SizedBox(width: Gs.s3),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(nameOf(me), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: k.text, fontSize: 20, fontWeight: FontWeight.w700)),
              Row(children: [
                if (lvl != null) ...[LevelTag(lvl.short), const SizedBox(width: 6)],
                if (rk > 0) ...[Text('#$rk', key: const ValueKey('heroRank'), style: TextStyle(color: k.text, fontSize: 20, fontWeight: FontWeight.w800)), const Spacer(), TrendText(p == null ? null : trendDelta(p.rating, p.monthStart)), const SizedBox(width: Gs.s3)] else Flexible(child: Text(context.t('notRankedYet'), style: GsText.small.copyWith(color: k.textMuted, fontSize: 13))),
              ]),
            ]),
          ),
          // badges pill, share, help
          GsPressable(
            key: const ValueKey('badgeBtn'),
            semanticLabel: context.t('badgesBtnLabel', {'n': got, 'm': badges.length}),
            onTap: () => showBadgesSheet(context, ref, me),
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: Gs.s3),
              decoration: BoxDecoration(color: k.chipBg, borderRadius: BorderRadius.circular(Gs.rPill)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [GsIcon('medal', size: 18, color: k.text), const SizedBox(width: 4), Text('$got', style: TextStyle(color: k.cRemind, fontSize: 16, fontWeight: FontWeight.w800))]),
            ),
          ),
          if (ref.watch(shareMyCardProvider) case final share?) ...[
            const SizedBox(width: Gs.s2),
            round('shareBtn', context.t('shareMyCard'), 'shareOut', () => share(context, ref)),
          ],
          const SizedBox(width: Gs.s2),
          round('helpBtn', context.t('howRankingWorks'), '', () => showRankingHelp(context, ref), child: Text('?', style: TextStyle(color: k.textSecondary, fontSize: 16, fontWeight: FontWeight.w800))),
        ]),
        Container(height: 1, margin: const EdgeInsets.symmetric(vertical: Gs.s3), color: k.border),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Flexible(child: Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(hasLao(context.t('homeRating')) ? context.t('homeRating') : context.t('homeRating').toUpperCase(), style: GsText.cardTitle.copyWith(color: k.textMuted, fontSize: 14, letterSpacing: hasLao(context.t('homeRating')) ? 0 : 2), maxLines: 1, overflow: TextOverflow.ellipsis))),
          const Spacer(),
          if (p != null && p.comp > 0 && p.comp < rankMinMatches)
            Padding(padding: const EdgeInsets.only(right: Gs.s2, bottom: 8), child: Tooltip(message: context.t('provisionalHint'), child: Text(context.t('provisionalN', {'n': p.comp, 'min': rankMinMatches}), key: const ValueKey('heroProv'), style: TextStyle(color: k.cRemind, fontSize: 11, fontWeight: FontWeight.w700)))),
          Text(p != null && p.comp > 0 ? '${jsRound(p.rating).toInt()}' : '–', key: const ValueKey('heroRating'), style: TextStyle(color: accent, fontSize: 44, fontWeight: FontWeight.w800, height: 1.05)),
        ]),
        const SizedBox(height: Gs.s3),
        ScopeChips(scope: scope, onChanged: (s) => setStatsScope(ref, s), pills: true),
        const SizedBox(height: Gs.s3),
        Row(children: [
          chip('medal', pct(sf.wins, sf.decided), context.t('winRate')),
          chip('shuttle', '${sf.played}', context.t('gamesWord')),
          chip('chart', streak(), context.t('streak')),
          Tooltip(
            message: context.t('seeMyProgress'),
            child: GsPressable(
              key: const ValueKey('progressBtn'),
              onTap: () => showProgressSheet(context, ref, me),
              child: Container(width: 40, height: 40, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: k.primary), child: const GsIcon('chart', size: 22, color: Colors.white)),
            ),
          ),
        ]),
        const SizedBox(height: Gs.s3),
        Container(
          key: ValueKey('insight-${ins.key}'),
          padding: const EdgeInsets.all(Gs.s3),
          decoration: BoxDecoration(color: k.bg, borderRadius: BorderRadius.circular(Gs.rMd)),
          child: Row(children: [
            Container(width: 30, height: 30, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: k.primary), child: GsIcon(ins.key == 'insLineTough' ? 'chart' : ins.key == 'insLineStart' ? 'shuttle' : 'ranking', size: 18, color: Colors.white)),
            const SizedBox(width: Gs.s3),
            Expanded(child: Text(line, style: GsText.body.copyWith(color: k.text))),
          ]),
        ),
        if (tr != null && tr.vals.length > 2)
          GsPressable(
            key: const ValueKey('heroTrend'),
            onTap: () => showProgressSheet(context, ref, me),
            child: Padding(
              padding: const EdgeInsets.only(top: Gs.s3),
              child: Column(children: [
                SparkChart(tr.vals, height: 64),
                const SizedBox(height: Gs.s1),
                Row(children: [
                  Expanded(child: Align(alignment: Alignment.centerLeft, child: FittedBox(fit: BoxFit.scaleDown, child: Text.rich(TextSpan(text: '${context.t('startWord')} ', children: [TextSpan(text: '${tr.start}', style: TextStyle(color: k.text, fontWeight: FontWeight.w700))]), style: GsText.body.copyWith(color: k.textMuted))))),
                  Expanded(child: Align(alignment: Alignment.center, child: FittedBox(fit: BoxFit.scaleDown, child: Text.rich(TextSpan(text: '${context.t('homeBest')} ', children: [TextSpan(text: '${tr.peak}', style: TextStyle(color: k.text, fontWeight: FontWeight.w700))]), style: GsText.body.copyWith(color: k.textMuted))))),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text.rich(TextSpan(text: '${context.t('nowWord')} ', children: [
                          TextSpan(text: '${tr.end}', style: TextStyle(color: k.text, fontWeight: FontWeight.w700)),
                          if (tr.delta != 0) TextSpan(text: ' ${tr.delta > 0 ? '▲ +' : '▼ '}${tr.delta}', style: TextStyle(color: tr.delta > 0 ? k.stSettled : k.red, fontWeight: FontWeight.w700)),
                        ]), style: GsText.body.copyWith(color: k.textMuted)),
                      ),
                    ),
                  ),
                ]),
              ]),
            ),
          ),
        if (last.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Gs.s3),
            child: Row(key: const ValueKey('formStrip'), children: [
              for (final x in last)
                Container(
                  margin: const EdgeInsets.only(right: Gs.s2),
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(Gs.rSm), color: x.won ? k.stSettled : k.red),
                  child: Text(x.won ? context.t('winShort') : context.t('lossShort'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14, height: 1)),
                ),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: GsPressable(
                    key: const ValueKey('allMyMatches'),
                    onTap: () {
                      ref.read(maStateProvider.notifier).set(const MaState());
                      context.go('/matches-all');
                    },
                    child: Padding(padding: const EdgeInsets.all(Gs.s2), child: Text('${context.t('allMyMatches')} ›', maxLines: 1, overflow: TextOverflow.ellipsis, style: GsText.bodyMedium.copyWith(color: accent, fontWeight: FontWeight.w700, fontSize: 16))),
                  ),
                ),
              ),
            ]),
          ),
      ]),
    );
  }
}

// ======================================================================================= Rivals tab

class RivalsTab extends ConsumerWidget {
  const RivalsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final e = ref.watch(statsEngineProvider);
    final me = ref.watch(currentUidProvider) ?? '';
    final who = ref.watch(h2hUserProvider) ?? me;
    final period = ref.watch(maPeriodProvider);
    final open = ref.watch(h2hOpenProvider);
    final nameOf = ref.watch(userNameProvider);
    final seen = <String>{me, who};
    for (final m in e.matches) {
      seen.addAll(m.teamA);
      seen.addAll(m.teamB);
    }
    final uids = stableSorted<String>(seen, (a, b) => a == me ? -1 : b == me ? 1 : localeCompare(nameOf(a), nameOf(b)));
    final a = h2hAggregate(e, who, period);
    final head = RhCard(
      key: const ValueKey('h2hHead'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GsSelect<String>(
          fieldKey: const ValueKey('h2hUser'),
          value: who,
          leading: RhAvatar(who, size: 28),
          items: [for (final u in uids) (u, '${nameOf(u)}${u == me ? ' (${context.t('you')})' : ''}')],
          onChanged: (v) => ref.read(h2hUserProvider.notifier).set(v),
        ),
        const SizedBox(height: Gs.s3),
        SegChips<String>(
          tabs: true,
          value: period,
          options: [('month', context.t('thisMonth')), ('30d', context.t('maP30Short')), ('1y', context.t('period_1y')), ('all', context.t('allWord'))],
          onChanged: (p) => ref.read(maPeriodProvider.notifier).set(p),
        ),
      ]),
    );
    if (a.n == 0) return Column(children: [head, EmptyBox(context.t('h2hNoGames'))]);
    Widget card(String id, String titleKey, List<H2hRow> rows, String kind, String emptyKey) {
      final isOpen = open.contains(id), more = rows.length > h2hTop;
      return RhCard(
        key: ValueKey('h2hCard-$id'),
        padding: const EdgeInsets.fromLTRB(Gs.s4, Gs.s4, Gs.s4, Gs.s2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.only(bottom: Gs.s2),
            child: Row(children: [
              Expanded(child: Text(context.t(titleKey), style: TextStyle(color: k.text, fontSize: 18, fontWeight: FontWeight.w700))),
              if (more)
                GsPressable(
                  key: ValueKey('h2hMore-$id'),
                  onTap: () => ref.read(h2hOpenProvider.notifier).set(isOpen ? ({...open}..remove(id)) : {...open, id}),
                  child: Padding(padding: const EdgeInsets.all(Gs.s2), child: Text(isOpen ? context.t('seeLess') : context.t('seeAllN', {'n': rows.length}), style: GsText.btnSm.copyWith(color: k.accentText(Theme.of(context).brightness)))),
                ),
            ]),
          ),
          if (rows.isEmpty) Padding(padding: const EdgeInsets.only(bottom: Gs.s3), child: Text(context.t(emptyKey), style: GsText.body.copyWith(color: k.textMuted, fontSize: 16))),
          for (final e in (isOpen ? rows : rows.take(h2hTop)).indexed) _H2hRowTile(g: e.$2, kind: kind, who: who, first: e.$1 == 0),
        ]),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      head,
      card('partners', 'h2hBestPartners', a.partners, 'partner', 'h2hEmptyPartners'),
      card('toughest', 'h2hToughest', a.toughest, 'pair', 'h2hEmptyToughest'),
      card('easiest', 'h2hEasiest', a.easiest, 'pair', 'h2hEmptyEasiest'),
      if (a.singles.isNotEmpty) card('singles', 'h2hSingles', a.singles, 'single', 'h2hNone'),
    ]);
  }
}

class _H2hRowTile extends ConsumerWidget {
  const _H2hRowTile({required this.g, required this.kind, required this.who, this.first = false});
  final H2hRow g;
  final String kind;
  final String who;
  final bool first;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final nameOf = ref.watch(userNameProvider);
    final us = kind == 'pair' ? g.k.split('+') : [g.k];
    final rate = jsRound(g.w / g.n * 100).toInt();
    final recColor = g.w > g.l ? k.okText(Theme.of(context).brightness) : g.w < g.l ? k.dangerText(Theme.of(context).brightness) : k.text;
    return GsPressable(
      key: ValueKey('h2hRow-${g.k}'),
      onTap: () {
        final go = h2hGoParams(kind, g.k);
        ref.read(maStateProvider.notifier).set(MaState(user: who == ref.read(currentUidProvider) ? null : who, partner: go.partner, oppPair: go.oppPair, opp: go.opp, type: go.type));
        context.go('/matches-all');
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 66),
        padding: const EdgeInsets.symmetric(vertical: Gs.s2),
        decoration: BoxDecoration(border: first ? null : Border(top: BorderSide(color: k.border, width: Gs.bw))),
        child: Row(children: [
          RhAvatarStack(us, size: kind == 'pair' ? 26 : 30),
          const SizedBox(width: Gs.s3),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(us.map(nameOf).join(' + '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: k.text, fontSize: 16, fontWeight: FontWeight.w700)),
              Text('${g.n == 1 ? context.t('oneGame') : '${g.n} ${context.t('gamesWord')}'} · ${context.t('h2hPtDiff')} ${g.pts >= 0 ? '+' : '−'}${g.pts.abs()}', style: GsText.body.copyWith(color: k.textMuted)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${g.w}–${g.l}', style: TextStyle(color: recColor, fontSize: 18, fontWeight: FontWeight.w800)),
            Text('$rate%', style: GsText.body.copyWith(color: k.textMuted)),
          ]),
        ]),
      ),
    );
  }
}
