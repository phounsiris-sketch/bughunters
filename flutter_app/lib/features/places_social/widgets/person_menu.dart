import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../_contracts.dart';
import '../providers.dart';
import '../logic/buddy_logic.dart';

/// Blocked by me or blocking me (js isBlockedPair)
bool isBlockedPair(UserDoc? me, String uid, UserDoc? other) {
  if (me == null) return false;
  return me.blocked.contains(uid) || (other?.blocked.contains(me.id) ?? false);
}

/// js "…" menu on a profile: block / unblock, report. Exposed for P1's user page: `showPersonMenu(context, ref, uid)`.
Future<void> showPersonMenu(BuildContext context, WidgetRef ref, String uid) {
  return showSheet<void>(context, (c) => _PersonMenu(uid: uid));
}

class _PersonMenu extends ConsumerWidget {
  const _PersonMenu({required this.uid});
  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(myUserDocProvider);
    final u = ref.watch(usersByIdProvider)[uid];
    final blocked = me?.blocked.contains(uid) ?? false;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(u?.name ?? '', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          icon: const Icon(Icons.block),
          label: Text(t(blocked ? 'unblock' : 'block')),
          onPressed: () async {
            if (me == null) return;
            if (!blocked && !await askYes(context, t('blockConfirm', {'name': u?.name ?? ''}), danger: true, yes: t('blocked'))) return;
            if (!context.mounted) return;
            final list = [...me.blocked];
            blocked ? list.remove(uid) : list.add(uid);
            final repos = ref.read(reposProvider);
            final ok = await runWrite(context, () => repos.users.patch(me.id, {'blocked': list}), ok: '${t(blocked ? 'unblocked' : 'blocked')} ✔');
            if (ok && context.mounted) Navigator.pop(context);
          },
        ),
        Text(t('blockHint'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 10),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppTokens.of(context).red),
          icon: const Icon(Icons.flag_outlined),
          label: Text(t('report')),
          onPressed: () async {
            Navigator.pop(context);
            await showReportSheet(context, uid, publicZone: true);
          },
        ),
      ]),
    );
  }
}

/// js showReportModal. [publicZone] true = goes to the app owner; false (a group member, inside the group) = group admins.
Future<void> showReportSheet(BuildContext context, String uid, {bool publicZone = false}) =>
    showSheet<void>(context, (c) => _ReportSheet(uid: uid, publicZone: publicZone));

class _ReportSheet extends ConsumerStatefulWidget {
  const _ReportSheet({required this.uid, required this.publicZone});
  final String uid;
  final bool publicZone;
  @override
  ConsumerState<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends ConsumerState<_ReportSheet> {
  String reason = 'rude';
  final details = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final u = ref.watch(usersByIdProvider)[widget.uid];
    final gid = ref.watch(currentGroupIdProvider);
    // a person of my group (a real member) reported outside the public zone = a group report
    final inGroup = !widget.publicZone && gid != null && u != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t('reportName', {'name': u?.name ?? ''}), style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: reason,
          decoration: InputDecoration(labelText: '${t('reason')} *'),
          items: [for (final r in reportReasons) DropdownMenuItem(value: r, child: Text(t('reason_$r')))],
          onChanged: (v) => setState(() => reason = v ?? 'rude'),
        ),
        TextField(controller: details, maxLength: 300, minLines: 3, maxLines: 4, decoration: InputDecoration(labelText: t('details'))),
        Text(t(inGroup ? 'reportToAdmins' : 'reportToOwner'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () async {
            final me = ref.read(currentUidProvider) ?? '';
            final repos = ref.read(reposProvider);
            final data = newReportData(from: me, about: widget.uid, reason: reason, details: details.text, inGroup: inGroup, groupId: gid, nowMs: nowMs());
            final ok = await runWrite(context, () => repos.reports.create(data), ok: '${t('reportSent')} ✔');
            if (ok && context.mounted) Navigator.pop(context);
          },
          child: Text(t('report')),
        ),
      ]),
    );
  }
}
