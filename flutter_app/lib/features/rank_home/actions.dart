import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import 'logic/poll_util.dart';
import 'state/providers.dart';
import 'widgets/rh_widgets.dart';

/// js homeAddScore: add a score to my most recent running session. Returns false when there is none.
bool homeAddScore(BuildContext context, WidgetRef ref) {
  final today = todayLocalIso(ref.read(nowFnProvider)());
  SessionDoc? best;
  for (final s in ref.read(currentSessionsProvider)) {
    if (s.status == 'cancelled' || s.date.compareTo(today) > 0) continue;
    if (best == null || s.date.compareTo(best.date) > 0) best = s;
  }
  if (best == null) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t('homeNoSession'))));
    return false;
  }
  context.go(Routes.sessionPath(best.id, tab: 'games'));
  return true;
}

/// js showLiveScore(): open the live score of the running session of today, or the newest one.
/// TEMP until P3: the setup screen decides the session; with none known the id is "new".
void openLiveScore(BuildContext context, WidgetRef ref, [String? sid]) {
  var id = sid;
  if (id == null) {
    final now = ref.read(nowFnProvider)();
    final today = todayIsoBkk(now);
    final list = ref.read(currentSessionsProvider).where((s) => s.status != 'cancelled' && s.date == today).toList();
    id = list.isEmpty ? 'new' : list.first.id;
  }
  context.push(Routes.livePath(id));
}

/// js showCreateSheet: what do you want to start?
Future<void> showCreateSheet(BuildContext context, WidgetRef ref) {
  return showRhSheet<void>(
    context,
    title: context.t('homeCreate'),
    full: false,
    builder: (ctx) {
      final k = AppTokens.of(ctx);
      Widget big(IconData ic, String label, String sub, Color c, VoidCallback go) => Expanded(
            child: Material(
              color: k.card,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  Navigator.of(ctx).pop();
                  go();
                },
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: k.border)),
                  child: Column(children: [
                    CircleAvatar(backgroundColor: c.withValues(alpha: 0.18), child: Icon(ic, color: c)),
                    const SizedBox(height: 8),
                    Text(label, style: TextStyle(color: k.text, fontWeight: FontWeight.w700)),
                    Text(sub, textAlign: TextAlign.center, style: TextStyle(color: k.textMuted, fontSize: 12)),
                  ]),
                ),
              ),
            ),
          );
      Widget row(IconData ic, String label, Color c, VoidCallback go) => Expanded(
            child: Material(
              color: k.card,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  Navigator.of(ctx).pop();
                  go();
                },
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: k.border)),
                  child: Row(children: [Icon(ic, color: c), const SizedBox(width: 8), Expanded(child: Text(label, style: TextStyle(color: k.text, fontWeight: FontWeight.w600)))]),
                ),
              ),
            ),
          );
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            big(rhIcon('vote'), ctx.t('homeVote'), ctx.t('csVoteSub'), k.blue, () => context.push('/poll-create')),
            const SizedBox(width: 10),
            big(rhIcon('court'), ctx.t('homeShortPlay'), ctx.t('csGameSub'), k.primary, () => context.push('/session-create')),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            row(Icons.add, ctx.t('homeAddScore'), k.orange, () => homeAddScore(context, ref)),
            const SizedBox(width: 10),
            row(rhIcon('scoreboard'), ctx.t('lsTitle'), k.accent, () => openLiveScore(context, ref)),
          ]),
        ]),
      );
    },
  );
}
