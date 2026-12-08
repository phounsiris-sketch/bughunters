/// The Hall of Fame tab of Stats (js hofHtml): champion teams, champion players and the list of tournaments, with share
/// and remove. Built from the saved records, this phone's copies and finished tournaments still in the sessions.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

import 'controller.dart';
import 'engine.dart';
import 'hof.dart';
import 'sheets.dart';
import 'tn_style.dart';
import 'hof_service.dart';
import 'share_card.dart';
import 'store.dart';
import 'widgets.dart';

/// Drop this into the Stats screen's Hall of fame tab (P5 hosts the tab, P4 owns what is inside).
class HallOfFameView extends ConsumerStatefulWidget {
  const HallOfFameView({super.key});
  @override
  ConsumerState<HallOfFameView> createState() => _HallOfFameViewState();
}

class _HallOfFameViewState extends ConsumerState<HallOfFameView> {
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final gid = ref.watch(currentGroupIdProvider) ?? '';
    final me = ref.watch(currentUidProvider) ?? '';
    final users = ref.watch(usersByIdProvider);
    final stored = ref.watch(hallOfFameProvider(gid));
    final sessions = ref.watch(groupSessionsProvider(gid)).value ?? const <SessionDoc>[];
    String nameOf(String u, [String fb = '']) {
      final d = users[u];
      if (d == null) return fb.isEmpty ? u : fb;
      return d.displayName.isNotEmpty ? d.displayName : (fb.isEmpty ? u : fb);
    }

    HofLocal? local;
    try {
      local = HofLocal(ref.watch(sharedPrefsProvider));
    } catch (_) {
      local = null;
    }
    final derived = <J>[
      for (final s in sessions)
        ?hofRecord({...s.toMap(), 'id': s.id}, gid, (u) => nameOf(u, u), me)
    ];
    final m = hofMerge(
      [for (final h in stored.value ?? const <HofDoc>[]) <String, dynamic>{...h.toMap(), 'sid': h.id}],
      local?.get(gid) ?? const [],
      derived,
    );
    final denied = stored.hasError;
    if (m.list.isEmpty) {
      // css `.hof-empty`: centred column, trophy tile, secondary text
      return TnScope(
        child: GsCard(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
          child: Column(children: [
            const TnTrophyTile(size: 48),
            const SizedBox(height: 10),
            Text(t('hofEmpty'), textAlign: TextAlign.center, style: TextStyle(color: k.textSecondary, fontSize: 16)),
          ]),
        ),
      );
    }
    final agg = hofAggregate(m.list);
    final isAdmin = ref.watch(currentMemberProvider)?.role.isAdmin ?? false;

    Widget teamWho(Map team, {double size = 26}) => Wrap(spacing: 10, children: [
          for (var i = 0; i < (team['uids'] as List).length; i++)
            Builder(builder: (_) {
              final u = (team['uids'] as List)[i] as String, fb = i < (team['names'] as List).length ? (team['names'] as List)[i] as String : '';
              final nm = nameOf(u, fb);
              return Row(mainAxisSize: MainAxisSize.min, children: [TnAvatar(uid: u, name: nm, url: users[u]?.avatarUrl, size: size), const SizedBox(width: 6), Flexible(child: Text(nm, style: TextStyle(color: k.text, fontSize: 14, fontWeight: FontWeight.w700)))]);
            }),
        ]);

    String teamText(Map team) => [for (var i = 0; i < (team['uids'] as List).length; i++) nameOf((team['uids'] as List)[i] as String, i < (team['names'] as List).length ? (team['names'] as List)[i] as String : '')].join(' + ');

    // css `.hof-num`: the big number, "titles" beside it, the small line under it
    Widget titles(J x, {String? last}) => Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
          Text.rich(TextSpan(children: [
            TextSpan(text: '${x['titles']}', style: TextStyle(color: k.text, fontSize: 16, fontWeight: FontWeight.w700)),
            TextSpan(text: ' ${t('hofTitles')}'),
            if ((x['runnerUps'] as int) > 0) TextSpan(text: ' · ${x['runnerUps']} ${t('hofRunnerUps')}'),
          ]), textAlign: TextAlign.right, style: TextStyle(color: k.textSecondary, fontSize: 12)),
          if (last != null) Text('${t('hofLastWin')} $last', style: TextStyle(color: k.textMuted, fontSize: 11)),
        ]);

    // css `.hof-row`: no. | who | numbers, r14; the leader gets the gold edge
    Widget hofRow(int i, Widget who, Widget nums) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: i == 0 ? TnColors.gold.withValues(alpha: 0.12) : null,
            borderRadius: BorderRadius.circular(Gs.rMenu),
            border: Border.all(color: i == 0 ? TnColors.gold : k.border, width: Gs.bw),
          ),
          child: Row(children: [
            SizedBox(width: 24, child: Text('${i + 1}', style: TextStyle(color: k.textMuted, fontSize: 14, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()]))),
            const SizedBox(width: 10),
            Expanded(child: Align(alignment: Alignment.centerLeft, child: who)),
            const SizedBox(width: 10),
            nums,
          ]),
        );

    Future<void> remove(String sid) async {
      final yes = await showTnAsk(context, TnAsk(title: t('hofRemoveTitle'), body: t('hofRemoveBody'), kind: 'danger', yes: t('delete'), no: t('cancel')));
      if (!yes) return;
      try {
        final store = ref.read(tournamentStoreProvider);
        await HofService(store: store, gid: gid, me: me, local: local).remove(sid);
        if (context.mounted) showGsToast(context, '${t('delete')} ✔');
      } catch (_) {
        if (context.mounted) showGsToast(context, t('tourSaveFail'));
      }
    }

    return TnScope(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TnSection(
          title: t('hofTeams'),
          margin: const EdgeInsets.only(bottom: Gs.s3),
          child: Column(children: tnGap([
            for (var i = 0; i < agg.teams.length; i++)
              hofRow(i, teamWho({'uids': agg.teams[i]['uids'], 'names': agg.teams[i]['names']}, size: 28), titles(agg.teams[i], last: '${agg.teams[i]['last']}')),
          ], 8)),
        ),
        TnSection(
          title: t('hofPlayers'),
          margin: const EdgeInsets.only(bottom: Gs.s3),
          child: Column(children: tnGap([
            for (var i = 0; i < agg.players.length; i++)
              hofRow(
                i,
                teamWho({'uids': [agg.players[i]['uid']], 'names': [agg.players[i]['name']]}, size: 28),
                titles(agg.players[i]),
              ),
          ], 8)),
        ),
        TnSection(
          title: t('hofList'),
          margin: const EdgeInsets.only(bottom: Gs.s3),
          child: Column(children: tnGap([
            for (final r in m.list)
              // css `.hof-t`
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(Gs.rMenu), border: Border.all(color: k.border, width: Gs.bw)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: tnGap([
                  Row(children: [
                    Text(r['date'] as String, style: TextStyle(color: k.text, fontSize: 14, fontWeight: FontWeight.w700)),
                    const SizedBox(width: 8),
                    Expanded(child: Text('${t('hofSizeN', {'n': r['n']})}${(r['finalScore'] as String).isNotEmpty ? ' · ${r['finalScore']}' : ''}', style: TextStyle(color: k.textSecondary, fontSize: 12))),
                    TnSquareBtn(
                      size: 36,
                      label: t('hofShare'),
                      child: GsIcon('shareOut', size: 18, color: k.text),
                      onTap: () => showRecordShare(context, ref, rec: r, users: users, groupName: ref.read(currentGroupProvider)?.name ?? '', nameOf: (u) => nameOf(u)),
                    ),
                    if (r['src'] == 'stored' && (isAdmin || r['createdBy'] == me)) ...[
                      const SizedBox(width: 6),
                      TnSquareBtn(size: 36, label: t('delete'), child: GsIcon('trash', size: 18, color: k.dangerText(Theme.of(context).brightness)), onTap: () => remove(r['sid'] as String)),
                    ],
                  ]),
                  Row(children: [const TnCrown(width: 24), const SizedBox(width: 8), Expanded(child: teamWho(r['champion'] as Map, size: 24))]),
                  if (r['runnerUp'] != null) _hofLine(k, t('tourPlace2'), teamText(r['runnerUp'] as Map)),
                  if (r['third'] != null) _hofLine(k, t('tourPlace3'), teamText(r['third'] as Map)),
                  if ((r['outs'] as List).isNotEmpty)
                    Text(
                      (r['outs'] as List).map((o) => '${teamText({'uids': o['uids'], 'names': const <String>[]})} · ${t('tourOutTag', {'why': t(hofOutWhyKey('${o['why']}'))})}').join(' · '),
                      style: TextStyle(color: k.red, fontSize: 12),
                    ),
                ], 6)),
              ),
          ], 8)),
        ),
        if (m.unsaved > 0 || denied) Center(child: Text(t('hofLocalNote'), textAlign: TextAlign.center, style: TextStyle(color: k.textMuted, fontSize: 12))),
      ]),
    );
  }

  /// css `.hof-t-s`: "2nd" in muted bold, then the pair
  Widget _hofLine(AppTokens k, String label, String text) => Text.rich(
        TextSpan(children: [TextSpan(text: '$label  ', style: TextStyle(color: k.textMuted, fontWeight: FontWeight.w800)), TextSpan(text: text)]),
        style: TextStyle(color: k.textSecondary, fontSize: 12),
      );
}
