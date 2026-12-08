/// The Hall of Fame tab of Stats (js hofHtml): champion teams, champion players and the list of tournaments, with share
/// and remove. Built from the saved records, this phone's copies and finished tournaments still in the sessions.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import 'engine.dart';
import 'hof.dart';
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
      return TnSection(child: Column(children: [const Icon(Icons.emoji_events_outlined, size: 32), const SizedBox(height: 8), Text(t('hofEmpty'), textAlign: TextAlign.center)]));
    }
    final agg = hofAggregate(m.list);
    final isAdmin = ref.watch(currentMemberProvider)?.role.isAdmin ?? false;

    Widget teamWho(Map team, {double size = 26}) => Wrap(spacing: 10, children: [
          for (var i = 0; i < (team['uids'] as List).length; i++)
            Builder(builder: (_) {
              final u = (team['uids'] as List)[i] as String, fb = i < (team['names'] as List).length ? (team['names'] as List)[i] as String : '';
              final nm = nameOf(u, fb);
              return Row(mainAxisSize: MainAxisSize.min, children: [TnAvatar(uid: u, name: nm, url: users[u]?.avatarUrl, size: size), const SizedBox(width: 6), Text(nm, style: const TextStyle(fontWeight: FontWeight.w600))]);
            }),
        ]);

    String teamText(Map team) => [for (var i = 0; i < (team['uids'] as List).length; i++) nameOf((team['uids'] as List)[i] as String, i < (team['names'] as List).length ? (team['names'] as List)[i] as String : '')].join(' + ');

    Widget titles(J x) => Text.rich(TextSpan(children: [
          TextSpan(text: '${x['titles']}', style: const TextStyle(fontWeight: FontWeight.w900)),
          TextSpan(text: ' ${t('hofTitles')}'),
          if ((x['runnerUps'] as int) > 0) TextSpan(text: ' · ${x['runnerUps']} ${t('hofRunnerUps')}'),
        ]), style: TextStyle(color: k.textSecondary, fontSize: 13));

    Future<void> remove(String sid) async {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(t('hofRemoveTitle')),
          content: Text(t('hofRemoveBody')),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cancel'))), FilledButton(style: FilledButton.styleFrom(backgroundColor: k.red), onPressed: () => Navigator.pop(ctx, true), child: Text(t('delete')))],
        ),
      );
      if (yes != true) return;
      try {
        final store = FirestoreTournamentStore(ref.read(reposProvider));
        await HofService(store: store, gid: gid, me: me, local: local).remove(sid);
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${t('delete')} ✔')));
      } catch (_) {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('tourSaveFail'))));
      }
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TnSection(
        title: t('hofTeams'),
        child: Column(children: [
          for (var i = 0; i < agg.teams.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                SizedBox(width: 24, child: Text('${i + 1}', style: TextStyle(color: k.textMuted))),
                Expanded(child: teamWho(Map.of({'uids': agg.teams[i]['uids'], 'names': agg.teams[i]['names']}), size: 28)),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [titles(agg.teams[i]), Text('${t('hofLastWin')} ${agg.teams[i]['last']}', style: TextStyle(color: k.textMuted, fontSize: 11))]),
              ]),
            ),
        ]),
      ),
      TnSection(
        title: t('hofPlayers'),
        child: Column(children: [
          for (var i = 0; i < agg.players.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                SizedBox(width: 24, child: Text('${i + 1}', style: TextStyle(color: k.textMuted))),
                Expanded(child: Row(children: [TnAvatar(uid: agg.players[i]['uid'] as String, name: nameOf(agg.players[i]['uid'] as String, agg.players[i]['name'] as String), url: users[agg.players[i]['uid']]?.avatarUrl, size: 28), const SizedBox(width: 8), Flexible(child: Text(nameOf(agg.players[i]['uid'] as String, agg.players[i]['name'] as String), overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)))])),
                titles(agg.players[i]),
              ]),
            ),
        ]),
      ),
      TnSection(
        title: t('hofList'),
        child: Column(children: [
          for (final r in m.list)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: k.border)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text(r['date'] as String, style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(width: 8),
                  Expanded(child: Text('${t('hofSizeN', {'n': r['n']})}${(r['finalScore'] as String).isNotEmpty ? ' · ${r['finalScore']}' : ''}', style: TextStyle(color: k.textMuted, fontSize: 12))),
                  IconButton(
                    tooltip: t('hofShare'),
                    icon: const Icon(Icons.ios_share, size: 18),
                    onPressed: () => showRecordShare(context, ref, rec: r, users: users, groupName: ref.read(currentGroupProvider)?.name ?? '', nameOf: (u) => nameOf(u)),
                  ),
                  if (r['src'] == 'stored' && (isAdmin || r['createdBy'] == me)) IconButton(tooltip: t('delete'), icon: Icon(Icons.delete_outline, size: 18, color: k.red), onPressed: () => remove(r['sid'] as String)),
                ]),
                Row(children: [const Icon(Icons.emoji_events, size: 16, color: Color(0xFFF6C431)), const SizedBox(width: 6), Expanded(child: teamWho(r['champion'] as Map, size: 24))]),
                if (r['runnerUp'] != null) Padding(padding: const EdgeInsets.only(top: 3), child: Text('${t('tourPlace2')}  ${teamText(r['runnerUp'] as Map)}', style: TextStyle(color: k.textSecondary, fontSize: 13))),
                if (r['third'] != null) Padding(padding: const EdgeInsets.only(top: 3), child: Text('${t('tourPlace3')}  ${teamText(r['third'] as Map)}', style: TextStyle(color: k.textSecondary, fontSize: 13))),
                if ((r['outs'] as List).isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      (r['outs'] as List).map((o) => '${teamText({'uids': o['uids'], 'names': const <String>[]})} · ${t('tourOutTag', {'why': t(hofOutWhyKey('${o['why']}'))})}').join(' · '),
                      style: TextStyle(color: k.orange, fontSize: 12),
                    ),
                  ),
              ]),
            ),
        ]),
      ),
      if (m.unsaved > 0 || denied) TnNote(t('hofLocalNote')),
    ]);
  }
}
