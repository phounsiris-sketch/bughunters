import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../_contracts.dart';
import '../logic/dates.dart';
import '../widgets/ps_ui.dart';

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
    final tk = AppTokens.of(context);
    return ListView(padding: const EdgeInsets.fromLTRB(Gs.s4, Gs.s3, Gs.s4, Gs.s5), children: [
      PsCrumbs([t('navSettings'), t('reportsTitle')], routes: [() => context.go(Routes.homePath())]),
      PsTitle(t('reportsTitle'), icon: 'warning'),
      if (!admin)
        Padding(padding: const EdgeInsets.all(Gs.s4), child: Text(t('adminsOnly'), style: GsText.body.copyWith(color: tk.textMuted)))
      else
        ...ref.watch(reportsProvider).when(
              loading: () => [const PsSpinner()],
              error: (e, _) => [EmptyBox(errorText(e), icon: 'warning')],
              data: (list) => [
                Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 12), child: Text(t('reportsPageHint'), style: GsText.small.copyWith(fontSize: 13, color: tk.textMuted))),
                if (list.isEmpty) EmptyBox(t('reportsEmpty'), icon: 'check'),
                for (final r in list)
                  GsCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: PersonLine(r.about, size: 32, onTap: () => context.push(Routes.userPath(r.about)))),
                        if (r.createdAtMs != null) Text(fmtDate(DateTime.fromMillisecondsSinceEpoch(r.createdAtMs!).toIso8601String().substring(0, 10)), style: GsText.small.copyWith(color: tk.textMuted)),
                      ]),
                      const SizedBox(height: 8),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        GsPill(t('reason_${r.reason}'), tone: GsPillTone.orange),
                        GsPill(t(r.zone == 'public' ? 'reportZonePublic' : 'reportZoneGroup'), tone: r.zone == 'public' ? GsPillTone.red : GsPillTone.blue),
                      ]),
                      if (r.details.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('“${r.details}”', style: GsText.body.copyWith(color: tk.text))),
                      Padding(padding: const EdgeInsets.only(top: 6), child: Text(t('reportedBy', {'name': nameOf(r.from)}), style: GsText.small.copyWith(color: tk.textMuted))),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(child: GsButton(size: GsButtonSize.small, label: t('viewProfile'), kind: GsButtonKind.secondary, onPressed: () => context.push(Routes.userPath(r.about)))),
                        const SizedBox(width: 8),
                        Expanded(
                          child: GsButton(
                            size: GsButtonSize.small,
                            label: t('markHandled'),
                            icon: 'check',
                            onPressed: () async {
                              if (!await askSheet(context, t('markHandledQ'))) return;
                              if (!context.mounted) return;
                              final repos = ref.read(reposProvider);
                              final ok = await runWrite(context, () => repos.reports.remove(r.id), ok: '${t('markHandled')} ✔');
                              if (ok) ref.invalidate(reportsProvider);
                            },
                          ),
                        ),
                      ]),
                    ]),
                  ),
              ],
            ),
    ]);
  }
}
