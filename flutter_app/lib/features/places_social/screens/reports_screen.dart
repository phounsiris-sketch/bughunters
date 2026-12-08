import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../_contracts.dart';
import '../logic/dates.dart';

/// Reports inbox (js loadReportsPage): the group's admins read reports made in the group; the app owner also the public
/// ones. "Mark as handled" deletes the report. Never shows who is reported who reported them to the reported person.
final reportsProvider = FutureProvider.autoDispose<List<ReportDoc>>((ref) async {
  final gid = ref.watch(currentGroupIdProvider);
  final repos = ref.watch(reposProvider);
  final sup = ref.watch(isSuperAdminProvider);
  final out = <String, ReportDoc>{};
  if (gid != null) {
    for (final r in await repos.reports.getOfGroup(gid)) {
      out[r.id] = r;
    }
  }
  if (sup) {
    for (final r in await repos.reports.getPublic()) {
      out[r.id] = r;
    }
  }
  final l = out.values.toList()..sort((a, b) => (b.createdAtMs ?? 0).compareTo(a.createdAtMs ?? 0));
  return l;
});

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final member = ref.watch(currentMemberProvider);
    final admin = ref.watch(isSuperAdminProvider) || (member?.role.isAdmin ?? false);
    final users = ref.watch(usersByIdProvider);
    String nameOf(String uid) => users[uid]?.name ?? '?';
    return Scaffold(
      appBar: AppBar(title: Text(t('reportsTitle')), leading: BackButton(onPressed: () => context.canPop() ? context.pop() : context.go(Routes.homePath()))),
      body: !admin
          ? Padding(padding: const EdgeInsets.all(16), child: Text(t('adminsOnly')))
          : ref.watch(reportsProvider).when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text(errorText(e))),
                data: (list) => ListView(padding: const EdgeInsets.all(12), children: [
                  Text(t('reportsPageHint'), style: Theme.of(context).textTheme.bodySmall),
                  if (list.isEmpty) EmptyBox(t('reportsEmpty'), icon: Icons.check_circle_outline),
                  for (final r in list)
                    GsCard(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: PersonLine(r.about, size: 32, onTap: () => context.push(Routes.userPath(r.about)))),
                          if (r.createdAtMs != null) Text(fmtDate(DateTime.fromMillisecondsSinceEpoch(r.createdAtMs!).toIso8601String().substring(0, 10)), style: Theme.of(context).textTheme.bodySmall),
                        ]),
                        Text('${t('reason_${r.reason}')} · ${t(r.zone == 'public' ? 'reportZonePublic' : 'reportZoneGroup')}', style: Theme.of(context).textTheme.bodySmall),
                        if (r.details.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text('“${r.details}”')),
                        Text(t('reportedBy', {'name': nameOf(r.from)}), style: Theme.of(context).textTheme.bodySmall),
                        const SizedBox(height: 8),
                        Row(children: [
                          OutlinedButton(onPressed: () => context.push(Routes.userPath(r.about)), child: Text(t('viewProfile'))),
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            icon: const Icon(Icons.check, size: 16),
                            label: Text(t('markHandled')),
                            onPressed: () async {
                              if (!await askYes(context, t('markHandledQ'))) return;
                              if (!context.mounted) return;
                              final repos = ref.read(reposProvider);
                              final ok = await runWrite(context, () => repos.reports.remove(r.id), ok: '${t('markHandled')} ✔');
                              if (ok) ref.invalidate(reportsProvider);
                            },
                          ),
                        ]),
                      ]),
                    ),
                ]),
              ),
    );
  }
}
