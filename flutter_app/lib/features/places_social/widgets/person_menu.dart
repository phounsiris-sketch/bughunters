import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import 'ps_ui.dart';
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
    final tk = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.only(bottom: Gs.s3), child: Text(u?.name ?? '', textAlign: TextAlign.center, style: GsText.sheetTitle.copyWith(color: tk.text))),
        GsButton(
          label: t(blocked ? 'unblock' : 'block'),
          icon: 'noshow',
          kind: GsButtonKind.secondary,
          onPressed: () async {
            if (me == null) return;
            if (!blocked && !await askSheet(context, t('blockConfirm', {'name': u?.name ?? ''}), danger: true, yes: t('blocked'))) return;
            if (!context.mounted) return;
            final list = [...me.blocked];
            blocked ? list.remove(uid) : list.add(uid);
            final repos = ref.read(reposProvider);
            final ok = await runWrite(context, () => repos.users.patch(me.id, {'blocked': list}), ok: '${t(blocked ? 'unblocked' : 'blocked')} ✔');
            if (ok && context.mounted) Navigator.pop(context);
          },
        ),
        Padding(padding: const EdgeInsets.fromLTRB(0, 6, 0, Gs.s3), child: Text(t('blockHint'), textAlign: TextAlign.center, style: GsText.small.copyWith(color: tk.textMuted))),
        GsButton(
          label: t('report'),
          icon: 'warning',
          kind: GsButtonKind.danger,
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
    final tk = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.only(bottom: Gs.s3), child: Text(t('reportName', {'name': u?.name ?? ''}), textAlign: TextAlign.center, style: GsText.sheetTitle.copyWith(color: tk.text))),
        PsSelect<String>(label: '${t('reason')} *', value: reason, items: {for (final r in reportReasons) r: t('reason_$r')}, onChanged: (v) => setState(() => reason = v)),
        GsInput(controller: details, label: t('details'), maxLines: 4, inputFormatters: [LengthLimitingTextInputFormatter(300)]),
        PsHint(t(inGroup ? 'reportToAdmins' : 'reportToOwner'), top: 0),
        const SizedBox(height: Gs.s3),
        GsButton(
          label: t('report'),
          kind: GsButtonKind.danger,
          onPressed: () async {
            final me = ref.read(currentUidProvider) ?? '';
            final repos = ref.read(reposProvider);
            final data = newReportData(from: me, about: widget.uid, reason: reason, details: details.text, inGroup: inGroup, groupId: gid, nowMs: nowMs());
            final ok = await runWrite(context, () => repos.reports.create(data), ok: '${t('reportSent')} ✔');
            if (ok && context.mounted) Navigator.pop(context);
          },
        ),
      ]),
    );
  }
}
