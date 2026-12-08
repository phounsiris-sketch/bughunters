// Dashboard: leaders (podiums), activity, spending (web page-dashboard, js dashboard.js) plus the "you still have a
// payment" box that Home also uses. Health cards of the web dashboard belong to P6.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

import '../_contracts.dart';
import '../logic/dash_logic.dart';
import '../logic/format.dart';
import '../logic/session_logic.dart';
import '../state/bill_providers.dart';
import '../widgets/common.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key, this.initialTab});
  final String? initialTab;
  @override
  ConsumerState<DashboardScreen> createState() => _State();
}

class _State extends ConsumerState<DashboardScreen> {
  late String tab = const ['leaders', 'activity', 'spending'].contains(widget.initialTab) ? widget.initialTab! : 'leaders';
  DashPeriod period = DashPeriod.monthly;
  String activityUser = '';

  @override
  Widget build(BuildContext context) {
    final gid = ref.watch(currentGroupIdProvider);
    final sessions = ref.watch(sessionsProvider);
    final polls = ref.watch(pollsProvider);
    return Scaffold(
      body: gid == null
          ? StateMessage(icon: 'users', text: billText('fl_bill_noGroup'))
          : asyncBody<List<SessionDoc>>(sessions, (ss) => asyncBody<List<PollDoc>>(polls, (ps) => _body(context, ss, ps), onRetry: () => ref.invalidate(groupPollsProvider(gid))), onRetry: () => ref.invalidate(groupSessionsProvider(gid))),
    );
  }

  Widget _body(BuildContext context, List<SessionDoc> allSessions, List<PollDoc> allPolls) {
    final k = AppTokens.of(context);
    final money = ref.watch(groupMoneyProvider);
    final now = DateTime.now();
    final sessions = [for (final s in allSessions) if (inPeriod(sessionDate(s), period, now)) s];
    final polls = [for (final p in allPolls) if (p.status != 'cancelled' && inPeriod(pollDate(p), period, now)) p];
    final me = ref.watch(currentUidProvider);
    final pay = myPaymentSummary(allSessions, me, roundTo: money.roundTo);

    return ListView(padding: const EdgeInsets.fromLTRB(Gs.s4, Gs.s3, Gs.s4, 96), children: [
      BillCrumb([(t('navHome'), () => context.go(Routes.homePath()))], t('navDashboard')),
      if (pay.oweTotal > 0 || pay.owedTotal > 0) PayBox(summary: pay, symbol: money.symbol),
      Padding(
        padding: const EdgeInsets.only(bottom: Gs.s3),
        child: GsSegmented<String>(
          tabs: true,
          options: {'leaders': t('leaderboard'), 'activity': t('activity'), 'spending': t('spending')},
          value: tab,
          onChanged: (v) => setState(() {
            tab = v;
            activityUser = '';
          }),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: Gs.s3),
        child: Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: Gs.s2, children: [
          for (final p in DashPeriod.values)
            KeyedSubtree(
              key: ValueKey('period_${p.name}'),
              child: _PeriodChip(
                switch (p) { DashPeriod.monthly => t('monthly'), DashPeriod.quarterly => t('quarterly'), DashPeriod.yearly => t('yearly'), DashPeriod.all => t('allTime') },
                selected: period == p,
                onTap: () => setState(() => period = p),
              ),
            ),
        ]),
      ),
      if (tab == 'leaders') ..._leaders(k, sessions, polls, allPolls, money)
      else if (tab == 'spending') ..._spending(k, sessions, allSessions, money, me, now)
      else ..._activity(k, sessions, polls, money, now),
    ]);
  }

  // ------------------------------------------------------------------ leaders
  List<Widget> _leaders(AppTokens k, List<SessionDoc> sessions, List<PollDoc> polls, List<PollDoc> allPolls, GroupMoney money) {
    final l = computeLeaders(sessions, polls, allPolls, roundTo: money.roundTo);
    Widget sub(String u) => Row(mainAxisSize: MainAxisSize.min, children: [
          GsIcon('vote', size: 14, color: k.textMuted),
          Text(' ${(l.answered[u] ?? 0).toInt()}  ', style: TextStyle(fontSize: Gs.tSm, color: k.textMuted)),
          GsIcon('shuttle', size: 14, color: k.textMuted),
          Text(' ${(l.played[u] ?? 0).toInt()}  ', style: TextStyle(fontSize: Gs.tSm, color: k.textMuted)),
          GsIcon('dinner', size: 14, color: k.textMuted),
          Text(' ${(l.dined[u] ?? 0).toInt()}', style: TextStyle(fontSize: Gs.tSm, color: k.textMuted)),
        ]);
    return [
      LeaderCard(
        keyName: 'lbMostActive',
        title: t('lbMostActive'),
        icon: 'chart',
        rows: rankRows(l.active, tieBreak: (a, b) => signOf((l.played[b] ?? 0) - (l.played[a] ?? 0)) != 0 ? signOf((l.played[b] ?? 0) - (l.played[a] ?? 0)) : signOf((l.dined[b] ?? 0) - (l.dined[a] ?? 0))),
        fmt: (v) => '${v.toInt()} ${t('activitiesWord')}',
        sub: sub,
        onOpen: _openUser,
      ),
      LeaderCard(keyName: 'lbPlayedMost', title: t('lbPlayedMost'), icon: 'court', rows: rankRows(l.played), fmt: (v) => '${v.toInt()} ${t('sessionsWord').toLowerCase()}', onOpen: _openUser),
      LeaderCard(keyName: 'lbPaidMost', title: t('lbPaidMost'), icon: 'card', rows: rankRows(l.paid), fmt: (v) => fmtShort(v, money.symbol), onOpen: _openUser),
      Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          trailing: Transform.rotate(angle: 1.5708, child: GsIcon('chevron', size: 16, color: k.textMuted)),
          title: Text(t('lbMore'), style: TextStyle(color: k.textSecondary)),
          children: [
            LeaderCard(keyName: 'lbNoShow', title: t('lbNoShow'), icon: 'noshow', rows: rankRows(l.noShow), fmt: (v) => '${v.toInt()}×', warn: true, onOpen: _openUser),
            LeaderCard(keyName: 'lbNoVote', title: t('lbNoVote'), icon: 'question', rows: rankRows(l.noVote), fmt: (v) => '${v.toInt()}×', warn: true, onOpen: _openUser),
          ],
        ),
      ),
      Text(t('lbHint'), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)),
    ];
  }

  void _openUser(String uid) => setState(() {
        tab = 'activity';
        activityUser = uid;
      });

  // ------------------------------------------------------------------ spending
  List<Widget> _spending(AppTokens k, List<SessionDoc> sessions, List<SessionDoc> all, GroupMoney money, String? me, DateTime now) {
    final calculated = [for (final s in sessions) if (s.calculated) s];
    final allCalc = [for (final s in all) if (s.calculated) s];
    final sum = sumSessions(calculated, me, roundTo: money.roundTo);
    final sym = money.symbol;
    final ps = playerSpend(calculated, roundTo: money.roundTo);
    final cats = [('court', t('courtCost'), k.vizCourt), ('shuttle', t('shuttleCost'), k.vizShuttle), ('other', t('otherCosts'), k.vizOther), ('dinner', t('dinnerCost'), k.vizDinner)];
    return [
      BillCard(
        title: periodLabel(period, now),
        child: Column(children: [
          Text(fmtShort(sum.grand, sym), key: const ValueKey('spendTotal'), style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: k.accentText(Theme.of(context).brightness))),
          Text('${sum.sessions} ${t('sessionsWord')} • ${t('yourShare')} ${fmtShort(sum.mine, sym)}', style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)),
          const SizedBox(height: 10),
          for (final c in cats)
            Container(
              padding: const EdgeInsets.symmetric(vertical: Gs.s2),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: k.border, width: Gs.bw))),
              child: Row(children: [IconPlate(billIcon(c.$1 == 'other' ? 'other' : c.$1), size: 30, color: c.$3), const SizedBox(width: Gs.s3), Expanded(child: Text(c.$2, style: TextStyle(color: k.text))), Text(fmtShort(sum.of(c.$1), sym), style: TextStyle(fontWeight: FontWeight.w700, color: k.accentText(Theme.of(context).brightness)))]),
            ),
        ]),
      ),
      if (ps.uids.isNotEmpty)
        LeaderCard(keyName: 'topSpenders', title: t('topSpenders'), icon: 'trophy', rows: rankRows({for (final u in ps.uids.take(3)) u: ps.data[u]!.total}), fmt: (v) => fmtShort(v, sym), onOpen: _openUser),
      _MonthChart(columns: periodColumns(allCalc, period, now, me, roundTo: money.roundTo), byYear: period == DashPeriod.all, year: now.year, symbol: sym, cats: cats),
      if (calculated.isEmpty)
        StateMessage(icon: 'chart', text: t('noData'))
      else
        BillCard(
          title: t('perPerson'),
          icon: 'chart',
          child: Column(children: [
            Wrap(spacing: 12, children: [for (final c in cats) Row(mainAxisSize: MainAxisSize.min, children: [LegendDot(c.$3), const SizedBox(width: 4), Text('${c.$2} ${fmtShort(sum.of(c.$1), sym)}', style: TextStyle(fontSize: Gs.tXs, color: k.textSecondary))])]),
            const SizedBox(height: 8),
            for (final u in ps.uids) _PersonSpendRow(uid: u, share: ps.data[u]!, max: ps.data[ps.uids.first]!.total, cats: cats, symbol: sym),
          ]),
        ),
    ];
  }

  // ------------------------------------------------------------------ activity
  List<Widget> _activity(AppTokens k, List<SessionDoc> sessions, List<PollDoc> polls, GroupMoney money, DateTime now) {
    final roster = ref.watch(rosterProvider);
    final users = ref.watch(usersByIdProvider);
    final filter = DropdownButtonFormField<String>(
      key: ValueKey('activityUser_$activityUser'),
      isExpanded: true,
      initialValue: activityUser,
      decoration: const InputDecoration(isDense: true),
      items: [DropdownMenuItem(value: '', child: Text(t('allPlayers'))), for (final u in roster) DropdownMenuItem(value: u.id, child: Text(plainUserName(u)))],
      onChanged: (v) => setState(() => activityUser = v ?? ''),
    );
    if (activityUser.isNotEmpty) return [filter, const SizedBox(height: 12), _PlayerActivityView(uid: activityUser, sessions: sessions, polls: polls, period: period, now: now, symbol: money.symbol, roundTo: money.roundTo)];
    final r = computeActivity(sessions, polls, [for (final u in roster) u.id]);
    Widget total(String ic, int n, String label) => Expanded(child: BillCard(margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 0), child: Column(children: [GsIcon(ic, size: 22, color: k.accent), const SizedBox(height: 4), Text('$n', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: k.text)), Text(label, style: TextStyle(fontSize: Gs.tSm, color: k.textMuted))])));
    Widget bar(String label, int n, int tot, Color c) => Row(children: [
          SizedBox(width: 90, child: Text(label, style: TextStyle(fontSize: Gs.tXs, color: k.textSecondary))),
          Expanded(child: BillBar(tot == 0 ? 0 : n / tot, height: 6, color: c)),
          SizedBox(width: 44, child: Text('$n/$tot', textAlign: TextAlign.right, style: TextStyle(fontSize: Gs.tXs, color: k.textMuted))),
        ]);
    return [
      filter,
      const SizedBox(height: 12),
      Row(children: [total('vote', r.polls, t('pollsWord')), total('court', r.sessions, t('sessionsWord')), total('dinner', r.dinners, t('dinnersWord'))]),
      const SizedBox(height: 12),
      if (r.rows.isEmpty)
        StateMessage(icon: 'users', text: t('noData'))
      else
        BillCard(
          title: '${t('activity')} — ${periodLabel(period, now)}',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < r.rows.length; i++)
              GsPressable(
                key: ValueKey('act_${r.rows[i].uid}'),
                scale: 1,
                onTap: () => setState(() => activityUser = r.rows[i].uid),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(children: [
                    Row(children: [
                      SizedBox(width: 22, child: Text('${i + 1}', style: TextStyle(color: k.textMuted))),
                      BillAvatar(r.rows[i].uid, size: 30),
                      const SizedBox(width: 8),
                      Expanded(child: Text(plainUserName(users[r.rows[i].uid]), style: TextStyle(color: k.text))),
                      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text(r.rows[i].showUpPct == null ? '—' : '${r.rows[i].showUpPct}%', style: TextStyle(fontWeight: FontWeight.w800, color: _rateColor(k, r.rows[i].showUpPct))),
                        Text(t('showUp'), style: TextStyle(fontSize: 10, color: k.textMuted)),
                      ]),
                    ]),
                    bar(t('votedJoin'), r.rows[i].voted, r.polls, k.stUpcoming),
                    bar(t('playedWord'), r.rows[i].played, r.sessions, k.stSettled),
                    Align(alignment: Alignment.centerLeft, child: Text('${t('dinnersWord')} ${r.rows[i].dined}/${r.dinners} · ${t('pollsCreated')} ${r.rows[i].created}', style: TextStyle(fontSize: Gs.tXs, color: k.textMuted))),
                  ]),
                ),
              ),
            Text('${t('showUpHint')} • ${t('tapForDetails')}', style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)),
          ]),
        ),
    ];
  }

  Color _rateColor(AppTokens k, int? r) => r == null ? k.textMuted : (r >= 80 ? k.stSettled : (r >= 50 ? k.stCosts : k.stUnpaid));
}

/// css `.period-btn`: pill, 13/500, padding 10 14, active = solid primary
class _PeriodChip extends StatelessWidget {
  const _PeriodChip(this.label, {required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return GsPressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: Gs.dur,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: selected ? k.primary : Colors.transparent, borderRadius: BorderRadius.circular(Gs.rPill), border: Border.all(color: selected ? k.primary : k.controlBorder, width: Gs.bw)),
        child: Text(label, style: GsText.chip.copyWith(color: selected ? Colors.white : k.textSecondary, fontWeight: selected ? FontWeight.w600 : FontWeight.w500)),
      ),
    );
  }
}

/// The "you still have a payment" box (js payBoxHtml). Home may use it too.
class PayBox extends StatelessWidget {
  const PayBox({super.key, required this.summary, required this.symbol});
  final PaymentSummary summary;
  final String symbol;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final owe = summary.oweSorted, owed = summary.owedSorted;
    if (owe.isEmpty && owed.isEmpty) return const SizedBox.shrink();
    final isOwe = owe.isNotEmpty;
    final list = isOwe ? owe : owed;
    final count = list.fold<int>(0, (a, g) => a + g.items.length);
    return Consumer(builder: (context, ref, _) {
      final users = ref.watch(usersByIdProvider);
      final names = list.take(2).map((g) => plainUserName(users[g.uid])).join(', ') + (list.length > 2 ? ' +${list.length - 2}' : '');
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GsPressable(
          key: const ValueKey('payBox'),
          onTap: () => context.push('/payments'),
          child: Container(
            padding: const EdgeInsets.all(Gs.s4),
            decoration: BoxDecoration(gradient: k.payBannerBg, borderRadius: BorderRadius.circular(Gs.rLg), border: Border.all(color: isOwe ? k.orange : k.border, width: Gs.bw)),
            child: Row(children: [
              GsBadge(count: count, child: GsIcon(isOwe ? 'wallet' : 'users', size: 28, color: isOwe ? k.orange : k.accent)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(isOwe ? t('payNoteOwe', {'n': count}) : t('payNoteWaiting'), style: TextStyle(fontSize: Gs.tXs, color: k.textSecondary)),
                  Text(fmtShort(isOwe ? summary.oweTotal : summary.owedTotal, symbol), style: TextStyle(fontSize: Gs.tLg, fontWeight: FontWeight.w800, color: k.text)),
                  Text(
                    isOwe ? '${t('payNoteTo', {'names': names})}${owed.isNotEmpty ? ' · ${t('payNoteAlso', {'amount': fmtShort(summary.owedTotal, symbol)})}' : ''}' : t('payNoteFrom', {'names': names}),
                    style: TextStyle(fontSize: Gs.tXs, color: k.textSecondary),
                  ),
                ]),
              ),
              Text('${t(isOwe ? 'payNoteCta' : 'payNoteCtaOwed')} ›', style: TextStyle(color: k.accent, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      );
    });
  }
}

/// A leaderboard card: podium for the top 3 (2nd, 1st, 3rd), the rest listed below (js _topCard).
/// A `warn` card is a plain list (nobody wants a podium for no-shows).
class LeaderCard extends ConsumerWidget {
  const LeaderCard({super.key, required this.keyName, required this.title, required this.icon, required this.rows, required this.fmt, required this.onOpen, this.warn = false, this.sub});
  final String keyName;
  final String title;
  final Object icon;
  final List<RankRow> rows;
  final String Function(double) fmt;
  final void Function(String uid) onOpen;
  final bool warn;
  final Widget Function(String uid)? sub;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final users = ref.watch(usersByIdProvider);
    if (rows.isEmpty) {
      return BillCard(key: ValueKey(keyName), title: title, icon: icon, child: Text(warn ? t('lbNobody') : t('noData'), style: TextStyle(color: k.textMuted)));
    }
    final start = warn ? 0 : 3;
    final rest = rows.skip(start).take(10).toList();
    Widget pod(int pos) {
      if (pos >= rows.length) return const Expanded(child: SizedBox());
      final r = rows[pos];
      final c = [k.podGold, k.podSilver, k.podBronze][(r.rank > 3 ? 3 : r.rank) - 1];
      final bg = [k.podGoldBg, k.podSilverBg, k.podBronzeBg][(r.rank > 3 ? 3 : r.rank) - 1];
      return Expanded(
        child: GsPressable(
          key: ValueKey('pod_${keyName}_${r.uid}'),
          onTap: () => onOpen(r.uid),
          child: Column(children: [
            Stack(clipBehavior: Clip.none, children: [
              Container(padding: const EdgeInsets.all(2), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c, width: 2)), child: BillAvatar(r.uid, size: pos == 0 ? 64 : 52)),
              Positioned(right: -6, bottom: -4, child: GsIcon('medal', size: 26, color: c)),
            ]),
            const SizedBox(height: 6),
            Text(plainUserName(users[r.uid]), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w600, color: k.text, fontSize: Gs.tSm)),
            Text(fmt(r.value), style: TextStyle(fontSize: Gs.tXs, color: k.accent, fontWeight: FontWeight.w700)),
            if (sub != null) sub!(r.uid),
            const SizedBox(height: 4),
            Container(width: double.infinity, height: pos == 0 ? 34 : 24, decoration: BoxDecoration(color: bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(8))), alignment: Alignment.center, child: Text('${r.rank}', style: TextStyle(fontWeight: FontWeight.w800, color: c))),
          ]),
        ),
      );
    }

    return BillCard(
      key: ValueKey(keyName),
      title: title,
      icon: icon,
      child: Column(children: [
        if (!warn) Row(crossAxisAlignment: CrossAxisAlignment.end, children: [pod(1), pod(0), pod(2)]),
        for (final r in rest)
          GsPressable(
            key: ValueKey('row_${keyName}_${r.uid}'),
            scale: 1,
            onTap: () => onOpen(r.uid),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                SizedBox(width: 24, child: Text('${r.rank}', style: TextStyle(color: k.textMuted))),
                BillAvatar(r.uid, size: 30),
                const SizedBox(width: 8),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(plainUserName(users[r.uid]), style: TextStyle(color: k.text)), if (sub != null) sub!(r.uid)])),
                Text(fmt(r.value), style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        if (rows.length > start + 10) Align(alignment: Alignment.centerRight, child: Text('+${rows.length - start - 10}', style: TextStyle(color: k.textMuted))),
      ]),
    );
  }
}

/// Spending per month (or per year): stacked columns, tap one for its detail (js vbar)
class _MonthChart extends StatefulWidget {
  const _MonthChart({required this.columns, required this.byYear, required this.year, required this.symbol, required this.cats});
  final List<VbarCol> columns;
  final bool byYear;
  final int year;
  final String symbol;
  final List<(String, String, Color)> cats;
  @override
  State<_MonthChart> createState() => _MonthChartState();
}

class _MonthChartState extends State<_MonthChart> {
  int? sel;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final cols = widget.columns;
    final sym = widget.symbol;
    final title = widget.byYear ? t('byYear') : '${t('byMonth')} ${widget.year}';
    if (cols.isEmpty) return BillCard(title: title, child: Text(t('noData'), style: TextStyle(color: k.textMuted)));
    final max = cols.fold<double>(0, (a, c) => c.sum.grand > a ? c.sum.grand : a);
    final c = sel != null && sel! < cols.length ? cols[sel!] : null;
    return BillCard(
      key: const ValueKey('monthChart'),
      title: title,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 12, children: [for (final x in widget.cats) Row(mainAxisSize: MainAxisSize.min, children: [LegendDot(x.$3), const SizedBox(width: 4), Text(x.$2, style: TextStyle(fontSize: Gs.tXs, color: k.textSecondary))])]),
        const SizedBox(height: 8),
        SizedBox(
          height: 150,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            reverse: true,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < cols.length; i++)
                GsPressable(
                  key: ValueKey('vbar_$i'),
                  scale: 1,
                  onTap: () => setState(() => sel = i),
                  child: Container(
                    width: 48,
                    decoration: BoxDecoration(color: sel == i ? k.chipBg : null, borderRadius: BorderRadius.circular(6)),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Text(cols[i].sum.grand > 0 ? fmtShort(cols[i].sum.grand, '').trim() : '', style: TextStyle(fontSize: 9, color: k.textMuted), maxLines: 1),
                      SizedBox(
                        height: 100,
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: SizedBox(
                            width: 24,
                            height: cols[i].sum.grand > 0 && max > 0 ? (cols[i].sum.grand / max * 100).clamp(3, 100).toDouble() : 0,
                            child: Column(children: [
                              for (final x in widget.cats.reversed)
                                if (cols[i].sum.of(x.$1) > 0) Expanded(flex: (cols[i].sum.of(x.$1) / cols[i].sum.grand * 1000).round().clamp(1, 1000), child: Container(color: x.$3)),
                            ]),
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(cols[i].label, style: TextStyle(fontSize: Gs.tXs, color: k.textSecondary)),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
        if (c != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(key: const ValueKey('vbarDetail'), crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${c.full} · ${fmtShort(c.sum.grand, sym)}', style: const TextStyle(fontWeight: FontWeight.w700)),
              Wrap(spacing: 12, children: [for (final x in widget.cats) if (c.sum.of(x.$1) > 0) Text('${x.$2} ${fmtShort(c.sum.of(x.$1), sym)}', style: TextStyle(fontSize: Gs.tXs, color: x.$3))]),
              Text('${c.sum.sessions} ${t('sessionsWord')} • ${t('yourShare')} ${fmtShort(c.sum.mine, sym)}', style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)),
            ]),
          ),
      ]),
    );
  }
}

class _PersonSpendRow extends ConsumerWidget {
  const _PersonSpendRow({required this.uid, required this.share, required this.max, required this.cats, required this.symbol});
  final String uid;
  final LedgerShare share;
  final double max;
  final List<(String, String, Color)> cats;
  final String symbol;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final users = ref.watch(usersByIdProvider);
    double v(String key) => switch (key) { 'court' => share.court, 'shuttle' => share.shuttle, 'other' => share.other, _ => share.dinner };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [BillAvatar(uid, size: 28), const SizedBox(width: 8), Expanded(child: Text(plainUserName(users[uid]))), Text(fmtLak(share.total, symbol), style: const TextStyle(fontWeight: FontWeight.w700))]),
        const SizedBox(height: 4),
        FractionallySizedBox(
          widthFactor: max == 0 ? 0 : (share.total / max).clamp(.04, 1).toDouble(),
          child: ClipRRect(borderRadius: BorderRadius.circular(4), child: SizedBox(height: 8, child: Row(children: [for (final c in cats) if (v(c.$1) > 0) Expanded(flex: v(c.$1).round().clamp(1, 1 << 30), child: Container(color: c.$3))]))),
        ),
        const SizedBox(height: 2),
        Wrap(spacing: 10, children: [for (final c in cats) if (v(c.$1) > 0) Text(fmtShort(v(c.$1), symbol), style: TextStyle(fontSize: 10, color: c.$3))]),
      ]),
    );
  }
}

/// One player's activity: played, poll answers, spending and their sessions (js _renderPlayerActivity)
class _PlayerActivityView extends ConsumerWidget {
  const _PlayerActivityView({required this.uid, required this.sessions, required this.polls, required this.period, required this.now, required this.symbol, required this.roundTo});
  final String uid;
  final List<SessionDoc> sessions;
  final List<PollDoc> polls;
  final DashPeriod period;
  final DateTime now;
  final String symbol;
  final int roundTo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final users = ref.watch(usersByIdProvider);
    final me = ref.watch(currentUidProvider);
    final a = computePlayerActivity(uid, sessions, polls, roundTo: roundTo);
    final pct = sessions.isEmpty ? 0.0 : a.mine.length / sessions.length;
    Widget tile(String ic, String label, String value, {Widget? extra}) => Expanded(
          child: Container(
            margin: const EdgeInsets.all(3),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: k.border, width: Gs.bw)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Row(children: [GsIcon(ic, size: 16, color: k.accent), const SizedBox(width: 6), Expanded(child: Text(label, style: TextStyle(fontSize: Gs.tXs, color: k.textSecondary)))]), Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)), ?extra]),
          ),
        );
    final totalPolls = a.joined + a.skipped + a.noAnswer;
    final cats = [('court', t('courtCost')), ('shuttle', t('shuttleCost')), ('other', t('otherCosts')), ('dinner', t('dinnerCost'))];
    final mine = [...a.mine]..sort(byLatestSessions);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      BillCard(
        child: Row(children: [
          BillAvatar(uid, size: 56),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${plainUserName(users[uid])}${uid == me ? ' (${t('you')})' : ''}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)), Text(periodLabel(period, now), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted))])),
          GsButton(kind: GsButtonKind.secondary, size: GsButtonSize.small, expand: false, label: t('viewProfile'), onPressed: () => context.push(Routes.userPath(uid))),
        ]),
      ),
      Row(children: [
        tile('calendar', t('statPlayed'), '${a.mine.length}/${sessions.length}', extra: Padding(padding: const EdgeInsets.only(top: 4), child: BillBar(pct, height: 6))),
        tile('dinner', t('dinnersJoined'), '${a.dinners}', extra: Text(fmtLak(a.byType['dinner'], symbol), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted))),
      ]),
      Row(children: [
        tile('wallet', t('statShare'), fmtShort(a.spent, symbol), extra: Text(fmtLak(a.spent, symbol), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted))),
        tile('check', t('statPaidOut'), fmtShort(a.paidOut, symbol), extra: Text(t('forTheGroup'), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted))),
      ]),
      BillCard(
        title: '${t('pollAnswers')} ($totalPolls)',
        icon: 'vote',
        child: totalPolls == 0
            ? Text(t('noData'), style: TextStyle(color: k.textMuted))
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(Gs.rPill),
                  child: SizedBox(height: 10, child: Row(children: [if (a.joined > 0) Expanded(flex: a.joined, child: Container(color: k.stSettled)), if (a.skipped > 0) Expanded(flex: a.skipped, child: Container(color: k.stUnpaid)), if (a.noAnswer > 0) Expanded(flex: a.noAnswer, child: Container(color: k.chipBg))])),
                ),
                const SizedBox(height: 6),
                Wrap(spacing: 12, children: [Text('${t('answerJoin')} ${a.joined}'), Text('${t('answerSkip')} ${a.skipped}'), Text('${t('noAnswer')} ${a.noAnswer}')]),
              ]),
      ),
      BillCard(
        title: t('spendingByType'),
        icon: 'wallet',
        child: Column(children: [
          for (final c in cats)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                Row(children: [Expanded(child: Text(c.$2)), Text(fmtLak(a.byType[c.$1], symbol), style: const TextStyle(fontWeight: FontWeight.w700))]),
                Padding(padding: const EdgeInsets.only(top: 4), child: BillBar(a.spent == 0 ? 0 : a.byType[c.$1]! / a.spent, height: 6)),
              ]),
            ),
          const Divider(),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(t('total')), Text(fmtLak(a.spent, symbol), style: TextStyle(fontWeight: FontWeight.w800, color: k.accent))]),
        ]),
      ),
      BillCard(
        title: '${t('sessionsWord')} (${mine.length})',
        icon: 'calendar',
        child: mine.isEmpty
            ? Text(t('noData'), style: TextStyle(color: k.textMuted))
            : Column(children: [
                for (final s in mine)
                  GsPressable(
                    scale: 1,
                    onTap: () => context.push(Routes.sessionPath(s.id)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: _sessionRow(k, s),
                    ),
                  ),
              ]),
      ),
    ]);
  }

  Widget _sessionRow(AppTokens k, SessionDoc s) {
    final share = s.calculated ? (computeLedger(s.raw, roundTo: roundTo).shares[uid]?.total ?? 0) : null;
    final owing = openTransfersOf(s, roundTo: roundTo).where((tr) => tr.from == uid).length;
    final st = sessionStatus(s, todayIso(), roundTo: roundTo);
    final colors = statusColors(k, owing > 0 ? 'unpaid' : st.key.name);
    return Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(fmtDate(s.date), style: const TextStyle(fontWeight: FontWeight.w600)), Text(s.courtName, style: TextStyle(fontSize: Gs.tXs, color: k.textMuted))])),
      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(share == null ? '—' : fmtLak(share, symbol), style: const TextStyle(fontWeight: FontWeight.w700)), StatusPill(owing > 0 ? t('unpaid') : st.label, colors.bg, textColor: colors.fg)]),
    ]);
  }
}
