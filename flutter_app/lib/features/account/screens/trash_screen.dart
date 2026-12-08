import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../data/account_service.dart';
import '../logic/trash_logic.dart';
import '../logic/user_stats.dart';
import '../widgets/gs_widgets.dart';

final _trashProvider = StreamProvider.family<List<TrashDoc>, String>((ref, gid) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const <TrashDoc>[]);
  final repo = ref.watch(reposProvider).trash;
  // the rules show a member only what they deleted; the app owner sees everything of the group
  return ref.watch(isSuperAdminProvider) ? repo.watchGroup(gid) : repo.watchMineInGroup(gid, uid);
});

IconData _kindIcon(String kind) => switch (kind) {
      'session' => Icons.event_note_outlined,
      'poll' => Icons.how_to_vote_outlined,
      'court' => Icons.stadium_outlined,
      'shuttle' => Icons.sports_tennis,
      'player' => Icons.person_outline,
      'qr' => Icons.qr_code_2,
      'backup' => Icons.history,
      'matches' => Icons.scoreboard_outlined,
      'hof' => Icons.emoji_events_outlined,
      _ => Icons.delete_outline,
    };

/// Route `trash`: Recently deleted (30 days) with Restore and Delete forever (js loadTrash)
class TrashScreen extends ConsumerWidget {
  const TrashScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gid = ref.watch(currentGroupIdProvider);
    final tk = AppTokens.of(context);
    if (gid == null) return AccountPage(title: t('recentlyDeleted'), children: const []);
    final async = ref.watch(_trashProvider(gid));
    final users = ref.watch(usersByIdProvider);
    final now = DateTime.now();
    final items = sortTrash(async.value ?? const <TrashDoc>[]);
    final superAdmin = ref.watch(isSuperAdminProvider);
    return AccountPage(title: t('recentlyDeleted'), children: [
      GsCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t(superAdmin ? 'trashHintSuper' : 'trashHint', {'n': trashDays}), style: TextStyle(fontSize: 12, color: tk.textMuted)),
          const SizedBox(height: 10),
          if (async.hasError) Text(permError(async.error!))
          else if (async.isLoading) Center(child: Text(t('loading')))
          else if (items.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Center(child: Text(t('trashEmpty'), key: const ValueKey('trashEmpty'))))
          else
            for (final e in items)
              ListTile(
                key: ValueKey('trash_${e.id}'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(_kindIcon(e.kind), color: tk.accent),
                title: Text(e.label.isEmpty ? e.docId : e.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${t('trashKind_${e.kind}')} · ${t('deletedByWhen', {'name': users[e.deletedBy]?.name ?? e.deletedBy, 'when': timeAgo(e.deletedAtMs, now, t)})} · ${t('daysLeft', {'n': e.daysLeft(now)})}', style: const TextStyle(fontSize: 12)),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  TextButton(
                    onPressed: () async {
                      try {
                        await ref.read(accountServiceProvider).restoreTrash(e);
                        if (context.mounted) gsToast(context, '${t('restored', {'name': e.label})} ✔');
                      } catch (er) {
                        if (context.mounted) gsToast(context, permError(er));
                      }
                    },
                    child: Text(t('restore')),
                  ),
                  IconButton(
                    tooltip: t('deleteForever'),
                    icon: Icon(Icons.delete_outline, color: tk.red),
                    onPressed: () async {
                      if (!await askYes(context, t('deleteForeverConfirm'), danger: true, yes: t('delete'))) return;
                      try {
                        await ref.read(accountServiceProvider).deleteTrashForever(e.id);
                        if (context.mounted) gsToast(context, '${t('delete')} ✔');
                      } catch (er) {
                        if (context.mounted) gsToast(context, permError(er));
                      }
                    },
                  ),
                ]),
              ),
        ]),
      ),
    ]);
  }
}
