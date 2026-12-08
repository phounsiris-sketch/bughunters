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
          child: DropdownButtonFormField<String>(
            key: ValueKey('ma-$label'),
            initialValue: opts.any((o) => o.$1 == value) ? value : opts.first.$1,
            isExpanded: true,
            decoration: InputDecoration(labelText: caption ?? label, isDense: true),
            items: [for (final o in opts) DropdownMenuItem(value: o.$1, child: Text(o.$2, overflow: TextOverflow.ellipsis))],
            onChanged: (v) => on(v ?? ''),
          ),
        );
    final header = RhCard(
      key: const ValueKey('maFilters'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          RhAvatar(uid, size: 28),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonFormField<String>(
              key: const ValueKey('ma-user'),
              initialValue: uid,
              isExpanded: true,
              decoration: InputDecoration(labelText: context.t('maPlayer'), isDense: true),
              items: [for (final u in uids) DropdownMenuItem(value: u, child: Text('${nameOf(u)}${u == me ? ' (${context.t('you')})' : ''}', overflow: TextOverflow.ellipsis))],
              onChanged: (v) => set(MaState(user: v == me ? null : v)),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        SegChips<String>(
          value: period,
          options: [('month', context.t('thisMonth')), ('30d', context.t('maP30Short')), ('1y', context.t('period_1y')), ('all', context.t('allWord'))],
          onChanged: (p) {
            ref.read(maPeriodProvider.notifier).set(p);
            set(st.copy(days: MaState.maDaysPage, open: const {}));
          },
        ),
        const SizedBox(height: 8),
        SegChips<String>(
          value: st.result,
          options: [('all', context.t('allWord')), ('won', context.t('wonWord')), ('lost', context.t('lostWord'))],
          onChanged: (v) => set(st.copy(result: v, days: MaState.maDaysPage, open: const {})),
        ),
        const SizedBox(height: 10),
        Row(children: [
          select('type', st.type, [('all', context.t('maTypeAll')), ('doubles', context.t('maTypeDoubles')), ('singles', context.t('gameType_singles')), ('tournament', context.t('tourBadge'))], (v) => set(st.copy(type: v, days: MaState.maDaysPage, open: const {})), caption: context.t('maTypeCap')),
          const SizedBox(width: 8),
          select('partner', st.partner, people(false, context.t('maPartnerAll')), (v) => set(st.copy(partner: v, days: MaState.maDaysPage, open: const {})), caption: context.t('maPartner')),
          const SizedBox(width: 8),
          select('opp', st.oppPair.isNotEmpty ? 'pair:${st.oppPair}' : st.opp, oppOpts, (v) {
            final isPair = v.startsWith('pair:');
            set(st.copy(opp: isPair ? '' : v, oppPair: isPair ? v.substring(5) : '', days: MaState.maDaysPage, open: const {}));
          }, caption: context.t('maOpp')),
        ]),
      ]),
    );
    Widget page(List<Widget> rest) => ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [Text(context.t('maCrumb'), style: TextStyle(color: k.text, fontSize: 22, fontWeight: FontWeight.w800)), const SizedBox(height: 10), header, ...rest]);
    if (all.isEmpty) return page([EmptyBox(context.t('noMatchesYet'))]);
    final list = maFilter(all, MaFilter(from: maPeriodFrom(period, e.today), result: st.result, type: st.type, partner: st.partner, opp: st.opp, oppPair: st.oppPair));
    if (list.isEmpty) {
      return page([
        EmptyBox(context.t('maNoMatch'), action: OutlinedButton(key: const ValueKey('maClear'), onPressed: () {
          ref.read(maPeriodProvider.notifier).set('all');
          set(const MaState());
        }, child: Text(context.t('maClear')))),
      ]);
    }
    final sm = maSummary(list);
    final days = maGroup(list, sessions);
    final shown = days.take(st.days).toList();
    Widget sumCell(String v, String lab, {Color? c}) => Expanded(child: Column(children: [Text(v, style: TextStyle(color: c ?? k.text, fontSize: 18, fontWeight: FontWeight.w800)), Text(lab, style: TextStyle(color: k.textMuted, fontSize: 12))]));
    return page([
      RhCard(
        key: const ValueKey('maSummary'),
        child: Row(children: [
          sumCell('${sm.n}', sm.n == 1 ? context.t('maGameOne') : context.t('gamesWord')),
          sumCell(fmtWL(sm.w, sm.l), '${context.t('winShort')}–${context.t('lossShort')}'),
          sumCell(sm.pct, context.t('winRate')),
          sumCell(maDelta(sm.delta.toDouble()), context.t('ratingWord'), c: sm.delta > 0 ? k.stSettled : sm.delta < 0 ? k.red : k.text),
        ]),
      ),
      for (var i = 0; i < shown.length; i++) _DayTile(day: shown[i], uid: uid, open: st.open[shown[i].date] ?? i == 0, onToggle: (o) => set(st.copy(open: {...st.open, shown[i].date: o}))),
      if (days.length > shown.length)
        TextButton(
          key: const ValueKey('maMore'),
          onPressed: () => set(st.copy(days: st.days + MaState.maDaysPage)),
          child: Text(context.t('maShowOlder', {'n': days.length - shown.length})),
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
    final lang = context.lang;
    final d = DateTime.tryParse('${day.date}T00:00:00');
    final label = d == null ? day.date : '${weekdayShortOf(d.weekday % 7, lang: lang)} ${d.day} ${monthShortOf(d.month - 1, lang: lang)}';
    final n = day.games.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: k.border)),
        child: Material(
          color: k.card,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: PageStorageKey('maDay-${day.date}-$open'),
            initiallyExpanded: open,
            onExpansionChanged: onToggle,
            title: Text(label, style: TextStyle(color: k.text, fontWeight: FontWeight.w800)),
            subtitle: Text('${n == 1 ? context.t('oneGame') : '$n ${context.t('gamesWord')}'} · ${fmtWL(day.w, day.l)} · ${maDelta(day.delta)}', style: TextStyle(color: k.textMuted, fontSize: 12)),
            childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            children: [
              for (final so in day.sessions)
                _Block(
                  title: Row(children: [
                    GsIcon('court', size: 13, color: k.textMuted),
                    const SizedBox(width: 4),
                    Flexible(child: Text('${so.s.courtName}${maTimeRange(so.s.time, so.s.duration).isNotEmpty ? ' · ${maTimeRange(so.s.time, so.s.duration)}' : ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: k.textSecondary, fontWeight: FontWeight.w700, fontSize: 13))),
                    if (so.tour) Padding(padding: const EdgeInsets.only(left: 6), child: Pill(context.t('tourBadge'), color: k.cRemind)),
                  ]),
                  b: so,
                  uid: uid,
                  sid: so.sid,
                ),
              if (day.other != null) _Block(title: Text(context.t('maOther'), style: TextStyle(color: k.textSecondary, fontWeight: FontWeight.w700, fontSize: 13)), b: day.other!, uid: uid, sid: null),
            ],
          ),
        ),
        ),
      ),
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
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(children: [Expanded(child: title), Text(fmtWL(b.w, b.l), style: TextStyle(color: k.textMuted, fontWeight: FontWeight.w700))])),
        for (final g in b.games) GameTile(g: g, uid: uid, sid: sid),
      ]),
    );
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
    Widget team(List<String> us, bool me) => Row(children: [
          RhAvatarStack(us, size: 26),
          const SizedBox(width: 6),
          Expanded(child: Text(us.map(nameOf).join(' + '), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: me ? k.text : k.textSecondary, fontWeight: me ? FontWeight.w700 : FontWeight.w500, fontSize: 13))),
        ]);
    Widget pill(int? v, int? o) => Container(
          width: 30,
          height: 22,
          margin: const EdgeInsets.only(left: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: (v ?? 0) > (o ?? 0) ? k.stSettled.withValues(alpha: 0.2) : k.chipBg, borderRadius: BorderRadius.circular(6)),
          child: Text('${v ?? 0}', style: TextStyle(color: (v ?? 0) > (o ?? 0) ? k.stSettled : k.textMuted, fontWeight: FontWeight.w800, fontSize: 13)),
        );
    final score = sets.isEmpty
        ? const SizedBox.shrink()
        : Column(children: [
            Row(children: [for (final s in sets) pill(s.me, s.them)]),
            const SizedBox(height: 4),
            Row(children: [for (final s in sets) pill(s.them, s.me)]),
          ]);
    final tile = InkWell(
      key: ValueKey('game-${g.m.id}'),
      onTap: () {
        if (widget.sid != null) {
          context.go(Routes.sessionPath(widget.sid!, tab: 'games'));
        } else {
          setState(() => _det = !_det);
        }
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(10), border: Border(left: BorderSide(color: col, width: 4))),
        padding: const EdgeInsets.fromLTRB(10, 6, 8, 6),
        child: Row(children: [Expanded(child: Column(children: [team(mine, true), const SizedBox(height: 4), team(them, false)])), score]),
      ),
    );
    final setsText = sets.map((s) => '${s.me}–${s.them}').join(', ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(children: [
        tile,
        if (_det && widget.sid == null)
          Container(
            key: ValueKey('detail-${g.m.id}'),
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Flexible(child: Text('${g.won ? context.t('wonWord') : context.t('lostWord')}${setsText.isNotEmpty ? ' · $setsText' : ''}', style: TextStyle(color: k.textSecondary, fontSize: 13))),
              const SizedBox(width: 8),
              if (g.d != null) Text('${context.t('ratingWord')} ${maDelta(g.d!)}', style: TextStyle(color: g.d! > 0 ? k.stSettled : g.d! < 0 ? k.red : k.text, fontWeight: FontWeight.w700, fontSize: 13)),
            ]),
          ),
      ]),
    );
  }
}
