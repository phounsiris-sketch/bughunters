import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../_contracts.dart';
import '../logic/matches_all.dart';
import '../logic/stats_core.dart';
import '../state/providers.dart';
import '../widgets/rh_widgets.dart';

/// js matches-all.js: all games of a player grouped by day, then session, then game, with the rating change.
/// Filters: player, period, result, type, partner, opponent (or both opponents). Days load 20 at a time.
class MatchesAllScreen extends ConsumerWidget {
  const MatchesAllScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final e = ref.watch(statsEngineProvider);
    final me = ref.watch(currentUidProvider) ?? '';
    final st = ref.watch(maStateProvider);
    final period = ref.watch(maPeriodProvider);
    final nameOf = ref.watch(userNameProvider);
    final sessions = ref.watch(currentSessionsProvider);
    final uid = st.user ?? me;
    final all = maGames(e, uid);
    final who = <String>{me, uid};
    for (final m in e.matches) {
      who.addAll(m.teamA);
      who.addAll(m.teamB);
    }
    final uids = stableSorted<String>(who, (a, b) => a == me ? -1 : b == me ? 1 : localeCompare(nameOf(a), nameOf(b)));
    void set(MaState s) => ref.read(maStateProvider.notifier).set(s);
    List<(String, String)> people(bool them, String first) {
      final seen = <String>{};
      final out = <String>[];
      for (final g in all) {
        for (final u in them ? g.them : g.mine) {
          if (u != uid && seen.add(u)) out.add(u);
        }
      }
      return [('', first), ...stableSorted<String>(out, (a, b) => localeCompare(nameOf(a), nameOf(b))).map((u) => (u, nameOf(u)))];
    }

    final oppOpts = people(true, context.t('maOppAll'));
    if (st.oppPair.isNotEmpty) oppOpts.insert(1, ('pair:${st.oppPair}', st.oppPair.split('+').map(nameOf).join(' + ')));
    Widget select(String label, String value, List<(String, String)> opts, ValueChanged<String> on, {String? caption}) => Expanded(
          child: GsSelect<String>(
            fieldKey: ValueKey('ma-$label'),
            label: caption ?? label,
            value: opts.any((o) => o.$1 == value) ? value : opts.first.$1,
            items: opts,
            onChanged: (v) => on(v ?? ''),
          ),
        );
    final header = RhCard(
      key: const ValueKey('maFilters'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GsSelect<String>(
          fieldKey: const ValueKey('ma-user'),
          value: uid,
          leading: RhAvatar(uid, size: 28),
          items: [for (final u in uids) (u, '${nameOf(u)}${u == me ? ' (${context.t('you')})' : ''}')],
          onChanged: (v) => set(MaState(user: v == me ? null : v)),
        ),
        const SizedBox(height: Gs.s3),
        SegChips<String>(
          tabs: true,
          value: period,
          options: [('month', context.t('thisMonth')), ('30d', context.t('maP30Short')), ('1y', context.t('period_1y')), ('all', context.t('allWord'))],
          onChanged: (p) {
            ref.read(maPeriodProvider.notifier).set(p);
            set(st.copy(days: MaState.maDaysPage, open: const {}));
          },
        ),
        const SizedBox(height: Gs.s3),
        SegChips<String>(
          value: st.result,
          options: [('all', context.t('allWord')), ('won', context.t('wonWord')), ('lost', context.t('lostWord'))],
          onChanged: (v) => set(st.copy(result: v, days: MaState.maDaysPage, open: const {})),
        ),
        const SizedBox(height: Gs.s3),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          select('type', st.type, [('all', context.t('maTypeAll')), ('doubles', context.t('maTypeDoubles')), ('singles', context.t('gameType_singles')), ('tournament', context.t('tourBadge'))], (v) => set(st.copy(type: v, days: MaState.maDaysPage, open: const {})), caption: context.t('maTypeCap')),
          const SizedBox(width: Gs.s2),
          select('partner', st.partner, people(false, context.t('maPartnerAll')), (v) => set(st.copy(partner: v, days: MaState.maDaysPage, open: const {})), caption: context.t('maPartner')),
          const SizedBox(width: Gs.s2),
          select('opp', st.oppPair.isNotEmpty ? 'pair:${st.oppPair}' : st.opp, oppOpts, (v) {
            final isPair = v.startsWith('pair:');
            set(st.copy(opp: isPair ? '' : v, oppPair: isPair ? v.substring(5) : '', days: MaState.maDaysPage, open: const {}));
          }, caption: context.t('maOpp')),
        ]),
      ]),
    );
    Widget crumb = Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 0, 14),
      child: Row(children: [
        GsPressable(key: const ValueKey('maCrumbBack'), onTap: () => context.go('/stats'), child: Text(context.t('navRankings'), style: GsText.bodyMedium.copyWith(color: k.accentText(Theme.of(context).brightness), fontSize: 16))),
        const SizedBox(width: Gs.s3),
        GsIcon('chevron', size: 14, color: k.textMuted),
        const SizedBox(width: Gs.s3),
        Expanded(child: Text(context.t('maCrumb'), maxLines: 1, overflow: TextOverflow.ellipsis, style: GsText.bodyMedium.copyWith(color: k.text, fontSize: 16))),
      ]),
    );
    Widget page(List<Widget> rest) => ListView(padding: const EdgeInsets.fromLTRB(Gs.s4, 0, Gs.s4, Gs.s5), children: [crumb, header, ...rest]);
    if (all.isEmpty) return page([EmptyBox(context.t('noMatchesYet'))]);
    final list = maFilter(all, MaFilter(from: maPeriodFrom(period, e.today), result: st.result, type: st.type, partner: st.partner, opp: st.opp, oppPair: st.oppPair));
    if (list.isEmpty) {
      return page([
        EmptyBox(context.t('maNoMatch'), action: GsButton(key: const ValueKey('maClear'), expand: false, kind: GsButtonKind.secondary, label: context.t('maClear'), onPressed: () {
          ref.read(maPeriodProvider.notifier).set('all');
          set(const MaState());
        })),
      ]);
    }
    final sm = maSummary(list);
    final days = maGroup(list, sessions);
    final shown = days.take(st.days).toList();
    Widget sumCell(String v, String lab, {Color? c, bool first = false}) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: Gs.s3),
            decoration: BoxDecoration(border: first ? null : Border(left: BorderSide(color: k.border, width: Gs.bw))),
            child: Column(children: [Text(v, style: TextStyle(color: c ?? k.text, fontSize: 22, fontWeight: FontWeight.w800)), Text(lab, style: GsText.body.copyWith(color: k.textMuted, fontSize: 15))]),
          ),
        );
    final dark = Theme.of(context).brightness;
    return page([
      Container(
        key: const ValueKey('maSummary'),
        margin: const EdgeInsets.only(bottom: Gs.s4),
        decoration: BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(Gs.rLg), border: Border.all(color: k.border, width: Gs.bw), boxShadow: k.cardShadow),
        clipBehavior: Clip.antiAlias,
        child: Row(children: [
          sumCell('${sm.n}', sm.n == 1 ? context.t('maGameOne') : context.t('gamesWord'), first: true),
          sumCell(fmtWL(sm.w, sm.l), '${context.t('winShort')}–${context.t('lossShort')}'),
          sumCell(sm.pct, context.t('winRate')),
          sumCell(maDelta(sm.delta.toDouble()), context.t('ratingWord'), c: sm.delta > 0 ? k.okText(dark) : sm.delta < 0 ? k.dangerText(dark) : k.text),
        ]),
      ),
      for (var i = 0; i < shown.length; i++) _DayTile(day: shown[i], uid: uid, open: st.open[shown[i].date] ?? i == 0, onToggle: (o) => set(st.copy(open: {...st.open, shown[i].date: o}))),
      if (days.length > shown.length)
        GsButton(
          key: const ValueKey('maMore'),
          kind: GsButtonKind.secondary,
          onPressed: () => set(st.copy(days: st.days + MaState.maDaysPage)),
          label: context.t('maShowOlder', {'n': days.length - shown.length}),
        ),
    ]);
  }
}

/// js _maDeltaHtml: +12 / −8 / 0
String maDelta(double d) {
  final r = jsRound(d).toInt();
  return r > 0 ? '+$r' : r < 0 ? '−${r.abs()}' : '0';
}

class _DayTile extends ConsumerWidget {
  const _DayTile({required this.day, required this.uid, required this.open, required this.onToggle});
  final MaDay day;
  final String uid;
  final bool open;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final b = Theme.of(context).brightness;
    final lang = context.lang;
    final d = DateTime.tryParse('${day.date}T00:00:00');
    final label = d == null ? day.date : '${weekdayShortOf(d.weekday % 7, lang: lang)} ${d.day} ${monthShortOf(d.month - 1, lang: lang)}';
    final n = day.games.length;
    final dl = maDelta(day.delta);
    final sub = '${n == 1 ? context.t('oneGame') : '$n ${context.t('gamesWord')}'} · ${fmtWL(day.w, day.l)} · ';
    return Padding(
      padding: const EdgeInsets.only(bottom: Gs.s4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GsPressable(
          key: ValueKey('maDay-${day.date}'),
          onTap: () => onToggle(!open),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Gs.s2, Gs.s2, Gs.s2, Gs.s3),
            child: Row(children: [
              AnimatedRotation(turns: open ? 0 : -.25, duration: Gs.dur, child: Transform.rotate(angle: 1.5708, child: GsIcon('chevron', size: 14, color: k.textMuted))),
              const SizedBox(width: Gs.s3),
              Expanded(child: Text(label, style: TextStyle(color: k.text, fontSize: 18, fontWeight: FontWeight.w700))),
              Text.rich(TextSpan(text: sub, children: [TextSpan(text: dl, style: TextStyle(color: day.delta > 0 ? k.okText(b) : day.delta < 0 ? k.dangerText(b) : k.textMuted))]), style: GsText.body.copyWith(color: k.textMuted, fontSize: 15)),
            ]),
          ),
        ),
        if (open)
          Container(
            decoration: BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(Gs.rMenu), border: Border.all(color: k.border, width: Gs.bw)),
            clipBehavior: Clip.antiAlias,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final so in day.sessions)
                _Block(
                  title: Row(children: [
                    GsIcon.auto('pin', size: 14),
                    const SizedBox(width: Gs.s2),
                    Flexible(child: Text('${so.s.courtName}${maTimeRange(so.s.time, so.s.duration).isNotEmpty ? ' · ${maTimeRange(so.s.time, so.s.duration)}' : ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: GsText.bodyMedium.copyWith(color: k.text, fontWeight: FontWeight.w700, fontSize: 16))),
                    if (so.tour) Padding(padding: const EdgeInsets.only(left: 6), child: Pill(context.t('tourBadge'), color: k.cRemind)),
                  ]),
                  b: so,
                  uid: uid,
                  sid: so.sid,
                ),
              if (day.other != null) _Block(title: Text(context.t('maOther'), style: GsText.bodyMedium.copyWith(color: k.text, fontWeight: FontWeight.w700, fontSize: 16)), b: day.other!, uid: uid, sid: null),
            ]),
          ),
      ]),
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.title, required this.b, required this.uid, required this.sid});
  final Widget title;
  final MaBucket b;
  final String uid;
  final String? sid;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(Gs.s3, Gs.s3, Gs.s3, Gs.s2), child: Row(children: [Expanded(child: title), Text(fmtWL(b.w, b.l), style: TextStyle(color: k.text, fontSize: 16, fontWeight: FontWeight.w800))])),
      for (final g in b.games) GameTile(g: g, uid: uid, sid: sid),
    ]);
  }
}

/// One game: a green or red bar, my side and theirs, the points of each set (js _maGameHtml)
class GameTile extends ConsumerStatefulWidget {
  const GameTile({super.key, required this.g, required this.uid, required this.sid});
  final MaGame g;
  final String uid;

  /// The session to open on tap; null = a game with no session shows a small detail instead
  final String? sid;
  @override
  ConsumerState<GameTile> createState() => _GameTileState();
}

class _GameTileState extends ConsumerState<GameTile> {
  bool _det = false;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final g = widget.g;
    final nameOf = ref.watch(userNameProvider);
    final partner = g.mine.where((u) => u != widget.uid).toList();
    final mine = [widget.uid, ...partner];
    final them = (List<String>.of(g.them)..sort((a, b) => localeCompare(nameOf(a), nameOf(b))));
    final sets = maSets(g);
    final col = g.won ? k.stSettled : k.red;
    final bright = Theme.of(context).brightness;
    Widget team(List<String> us, bool me) => Row(children: [
          RhAvatarStack(us, size: 26),
          const SizedBox(width: Gs.s3),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                for (var i = 0; i < us.length; i++) ...[
                  if (i > 0) TextSpan(text: ' + ', style: TextStyle(fontWeight: FontWeight.w500, color: k.textMuted)),
                  TextSpan(text: nameOf(us[i]), style: TextStyle(fontWeight: me && i == 0 ? FontWeight.w700 : FontWeight.w500)),
                ],
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: me ? k.text : k.textMuted, fontSize: 16),
            ),
          ),
        ]);
    // css .ma-pt: the side that won the set is a green chip, the other plain muted
    Widget pt(int? v, int? o) {
      final win = (v ?? 0) > (o ?? 0);
      return Container(
        constraints: const BoxConstraints(minWidth: 40),
        height: 30,
        margin: const EdgeInsets.only(left: Gs.s1),
        padding: const EdgeInsets.symmetric(horizontal: Gs.s2),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: win ? k.stSettled.withValues(alpha: 0.2) : Colors.transparent, borderRadius: BorderRadius.circular(Gs.rSm)),
        child: Text('${v ?? 0}', style: TextStyle(color: win ? k.okText(bright) : k.textMuted, fontWeight: win ? FontWeight.w800 : FontWeight.w600, fontSize: win ? 20 : 17)),
      );
    }

    final score = sets.isEmpty
        ? const SizedBox.shrink()
        : Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [for (final s in sets) pt(s.me, s.them)]),
            const SizedBox(height: 2),
            Row(mainAxisSize: MainAxisSize.min, children: [for (final s in sets) pt(s.them, s.me)]),
          ]);
    final tile = GsPressable(
      key: ValueKey('game-${g.m.id}'),
      onTap: () {
        if (widget.sid != null) {
          context.go(Routes.sessionPath(widget.sid!, tab: 'games'));
        } else {
          setState(() => _det = !_det);
        }
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 80),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: k.border, width: Gs.bw), left: BorderSide(color: col, width: 4))),
        padding: const EdgeInsets.fromLTRB(Gs.s3, Gs.s2, Gs.s2, Gs.s2),
        child: Row(children: [Expanded(child: Column(children: [team(mine, true), const SizedBox(height: 6), team(them, false)])), score]),
      ),
    );
    final setsText = sets.map((s) => '${s.me}–${s.them}').join(', ');
    return Column(children: [
        tile,
        if (_det && widget.sid == null)
          Container(
            key: ValueKey('detail-${g.m.id}'),
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Flexible(child: Text('${g.won ? context.t('wonWord') : context.t('lostWord')}${setsText.isNotEmpty ? ' · $setsText' : ''}', style: GsText.sheetBody.copyWith(color: k.textSecondary))),
              const SizedBox(width: 8),
              if (g.d != null) Text('${context.t('ratingWord')} ${maDelta(g.d!)}', style: TextStyle(color: g.d! > 0 ? k.stSettled : g.d! < 0 ? k.red : k.text, fontWeight: FontWeight.w700, fontSize: 13)),
            ]),
          ),
    ]);
  }
}
