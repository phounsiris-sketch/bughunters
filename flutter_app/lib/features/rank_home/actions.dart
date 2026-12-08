import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../core/ui/ui.dart';
import 'logic/poll_util.dart';
import 'state/providers.dart';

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

/// js showCreateSheet: what do you want to start? (css .modal-card: centred, radius 20, card fill, title 22/700, Cancel)
Future<void> showCreateSheet(BuildContext context, WidgetRef ref) {
  return showDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierColor: const Color(0x80000000),
    builder: (ctx) {
      final k = AppTokens.of(ctx);
      void run(VoidCallback go) {
        Navigator.of(ctx).pop();
        go();
      }

      Widget tile(Widget lead, String label, String? sub, VoidCallback go, {Key? key}) => GsPressable(
            key: key,
            onTap: () => run(go),
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: Gs.s3, vertical: sub == null ? Gs.s3 : Gs.s4),
              decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rMenu), border: Border.all(color: k.border, width: Gs.bw)),
              child: sub == null
                  ? Row(children: [lead, const SizedBox(width: Gs.s3), Expanded(child: Text(label, style: GsText.bodyMedium.copyWith(color: k.text, fontWeight: FontWeight.w600, fontSize: 14)))])
                  : Column(children: [lead, const SizedBox(height: Gs.s2), Text(label, style: GsText.bodyMedium.copyWith(color: k.text, fontWeight: FontWeight.w700, fontSize: 13)), const SizedBox(height: 2), Text(sub, textAlign: TextAlign.center, style: GsText.small.copyWith(color: k.textMuted))]),
            ),
          );
      Widget plate(String ic, Color c, double size) => Container(width: size, height: size, alignment: Alignment.center, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(size * .3)), child: GsIcon(ic, size: size * .5, color: Colors.white));
      return Dialog(
        backgroundColor: k.card,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Gs.rModal), side: BorderSide(color: k.border, width: Gs.bw)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.all(Gs.s5),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(padding: const EdgeInsets.only(bottom: Gs.s4), child: Text(ctx.t('homeCreate'), style: GsText.modalTitle.copyWith(color: k.text))),
              IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: tile(plate('vote', k.blue, 52), ctx.t('homeVote'), ctx.t('csVoteSub'), () => context.push('/poll-create'), key: const ValueKey('createVote'))),
                const SizedBox(width: Gs.s3),
                Expanded(child: tile(plate('shuttle', k.primary, 52), ctx.t('homeShortPlay'), ctx.t('csGameSub'), () => context.push('/session-create'), key: const ValueKey('createPlay'))),
              ])),
              const SizedBox(height: Gs.s3),
              Row(children: [
                Expanded(child: tile(plate('plus', k.primary, 36), ctx.t('homeAddScore'), null, () => homeAddScore(context, ref), key: const ValueKey('createScore'))),
                const SizedBox(width: Gs.s3),
                Expanded(child: tile(plate('scoreboard', k.orange, 36), ctx.t('lsTitle'), null, () => openLiveScore(context, ref), key: const ValueKey('createLive'))),
              ]),
              const SizedBox(height: Gs.s4),
              GsButton(kind: GsButtonKind.ghost, label: ctx.t('cancel'), onPressed: () => Navigator.of(ctx).pop()),
            ]),
          ),
        ),
      );
    },
  );
}
