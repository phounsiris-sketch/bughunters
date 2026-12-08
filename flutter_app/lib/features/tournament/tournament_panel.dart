/// The strip of a session's Games tab (and list card): state line, progress and the one button (js tourCardHtml).
/// Exposed for P2's session detail as `TournamentPanel(sessionId: id)`.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

import 'controller.dart';
import 'engine.dart';
import 'sheets.dart';
import 'tn_style.dart';
import 'tournament_screen.dart';
import 'widgets.dart';

class TournamentPanel extends ConsumerStatefulWidget {
  const TournamentPanel({super.key, required this.sessionId});
  final String sessionId;
  @override
  ConsumerState<TournamentPanel> createState() => _TournamentPanelState();
}

class _TournamentPanelState extends ConsumerState<TournamentPanel> {
  late final TnController c = buildTnController(ref, widget.sessionId);

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    syncTnController(ref, c, widget.sessionId);
    final k = AppTokens.of(context);
    final st = c.stage();
    if (!c.loaded || st == null) return const SizedBox.shrink();
    final tt = c.T;
    final played = tt == null ? 0 : tourAll(tt).where(tourDone).length;
    final pct = tt == null ? 0.0 : (tourComplete(tt) ? 1.0 : (played / tourTotals(tt).max).clamp(0, 1).toDouble());
    // the app records its own start asking on the screen: the strip only opens it
    String? act;
    if (st.act == 'start') act = 'start';
    if (st.act == 'draw') act = 'draw';
    if (st.act == 'play') act = 'play';
    // css `.tn-card`: a strip on the surface colour under the session card, rule above, 10 x 14 padding, 6 between the lines
    return TnScope(child: Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: k.surface, border: Border(top: BorderSide(color: k.border, width: Gs.bw))),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: tnGap([
        Row(children: [
          const TnTrophyTile(size: 28),
          const SizedBox(width: 12),
          Expanded(child: Text(c.line(), style: TextStyle(color: k.textSecondary, fontSize: 12, fontWeight: FontWeight.w700))),
        ]),
        if (tt != null) LinearProgressIndicator(value: pct, minHeight: 5, borderRadius: BorderRadius.circular(Gs.rPill), backgroundColor: k.border, color: k.primaryLight),
        IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: TnBtn(
              st.label,
              primary: true,
              small: false,
              leading: st.act == 'start' || st.act == 'draw' ? const TnDiceIcon() : null,
              onTap: st.disabled ? null : () => context.push(Routes.tournamentPath(widget.sessionId) + (act == null ? '' : '?act=$act')),
            ),
          ),
          if (tt == null) ...[
            const SizedBox(width: 8),
            GsPressable(
              onTap: () => showTnInfo(context, c),
              semanticLabel: t('tourInfoBtn'),
              child: Tooltip(
                message: t('tourInfoBtn'),
                child: Container(
                  width: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: k.border, width: Gs.bw)),
                  child: TnInfoIcon(size: 22, color: k.primaryLight),
                ),
              ),
            ),
          ],
        ])),
      ], 6)),
    ));
  }
}
