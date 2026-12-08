import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../data/account_service.dart';
import '../logic/trash_logic.dart';
import '../logic/user_stats.dart';
import '../../../core/ui/ui.dart';
import '../widgets/account_widgets.dart';

final _trashProvider = StreamProvider.family<List<TrashDoc>, String>((ref, gid) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const <TrashDoc>[]);
  final repo = ref.watch(reposProvider).trash;
  // the rules show a member only what they deleted; the app owner sees everything of the group
  return ref.watch(isSuperAdminProvider) ? repo.watchGroup(gid) : repo.watchMineInGroup(gid, uid);
});

String _kindIcon(String kind) => switch (kind) {
      'session' => 'sessions',
      'poll' => 'polls',
      'court' => 'court',
      'shuttle' => 'shuttle',
      'player' => 'user',
      'qr' => 'qr',
      'backup' => 'history',
      'matches' => 'scoreboard',
      'hof' => 'trophy',
      _ => 'trash',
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
    return AccountPage(title: t('recentlyDeleted'), icon: 'trash', crumb: t('navSettings'), onCrumb: () => context.goNamed(Routes.settings), children: [
      GsCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(t(superAdmin ? 'trashHintSuper' : 'trashHint', {'n': trashDays}), style: GsText.small.copyWith(color: tk.textMuted))),
          if (async.hasError) Text(permError(async.error!))
          else if (async.isLoading) Center(child: Text(t('loading')))
          else if (items.isEmpty) GsEmpty(key: const ValueKey('trashEmpty'), title: t('trashEmpty'), icon: 'trash')
          else
            for (var i = 0; i < items.length; i++)
              GsListRow(
                key: ValueKey('trash_${items[i].id}'),
                plain: true,
                last: i == items.length - 1,
                icon: _kindIcon(items[i].kind),
                title: items[i].label.isEmpty ? items[i].docId : items[i].label,
                subtitle: '${t('trashKind_${items[i].kind}')} · ${t('deletedByWhen', {'name': users[items[i].deletedBy]?.name ?? items[i].deletedBy, 'when': timeAgo(items[i].deletedAtMs, now, t)})} · ${t('daysLeft', {'n': items[i].daysLeft(now)})}',
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  GsButton(
                    label: t('restore'),
                    kind: GsButtonKind.secondary,
                    size: GsButtonSize.small,
                    expand: false,
                    onPressed: () async {
                      try {
                        await ref.read(accountServiceProvider).restoreTrash(items[i]);
                        if (context.mounted) gsToast(context, '${t('restored', {'name': items[i].label})} ✔');
                      } catch (er) {
                        if (context.mounted) gsToast(context, permError(er));
                      }
                    },
                  ),
                  const SizedBox(width: Gs.s2),
                  GsPressable(
                    semanticLabel: t('deleteForever'),
                    onTap: () async {
                      if (!await askYes(context, t('deleteForeverConfirm'), danger: true, yes: t('delete'))) return;
                      try {
                        await ref.read(accountServiceProvider).deleteTrashForever(items[i].id);
                        if (context.mounted) gsToast(context, '${t('delete')} ✔');
                      } catch (er) {
                        if (context.mounted) gsToast(context, permError(er));
                      }
                    },
                    child: Container(
                      width: Gs.btnHSm,
                      height: Gs.btnHSm,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: tk.red, width: Gs.bw)),
                      child: GsIcon('trash', size: 18, color: tk.dangerText(Theme.of(context).brightness)),
                    ),
                  ),
                ]),
              ),
        ]),
      ),
    ]);
  }
}
