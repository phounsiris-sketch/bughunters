import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../core/ui/ui.dart';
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
      Widget big(String ic, String label, String sub, Color c, VoidCallback go) => Expanded(
            child: GsCard(
              margin: EdgeInsets.zero,
              onTap: () {
                Navigator.of(ctx).pop();
                go();
              },
              child: Column(children: [
                Container(width: 48, height: 48, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: c.withValues(alpha: 0.18)), child: GsIcon(ic, size: 26, color: c)),
                const SizedBox(height: Gs.s2),
                Text(label, style: GsText.bodyMedium.copyWith(color: k.text, fontWeight: FontWeight.w700)),
                Text(sub, textAlign: TextAlign.center, style: GsText.small.copyWith(color: k.textMuted)),
              ]),
            ),
          );
      Widget row(String ic, String label, Color c, VoidCallback go) => Expanded(
            child: GsCard(
              margin: EdgeInsets.zero,
              radius: Gs.rMenu,
              padding: const EdgeInsets.all(Gs.s3),
              onTap: () {
                Navigator.of(ctx).pop();
                go();
              },
              child: Row(children: [GsIcon(ic, size: 24, color: c), const SizedBox(width: Gs.s2), Expanded(child: Text(label, style: GsText.bodyMedium.copyWith(color: k.text, fontWeight: FontWeight.w600)))]),
            ),
          );
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            big('vote', ctx.t('homeVote'), ctx.t('csVoteSub'), k.blue, () => context.push('/poll-create')),
            const SizedBox(width: 10),
            big('shuttle', ctx.t('homeShortPlay'), ctx.t('csGameSub'), k.primary, () => context.push('/session-create')),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            row('plus', ctx.t('homeAddScore'), k.orange, () => homeAddScore(context, ref)),
            const SizedBox(width: 10),
            row('scoreboard', ctx.t('lsTitle'), k.accent, () => openLiveScore(context, ref)),
          ]),
        ]),
      );
    },
  );
}
