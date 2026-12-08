/// The strip of a session's Games tab (and list card): state line, progress and the one button (js tourCardHtml).
/// Exposed for P2's session detail as `TournamentPanel(sessionId: id)`.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import 'controller.dart';
import 'engine.dart';
import 'sheets.dart';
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
    return TnSection(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.emoji_events_outlined, size: 16, color: k.accent),
          const SizedBox(width: 6),
          Expanded(child: Text(c.line(), style: TextStyle(color: k.textSecondary, fontSize: 13, fontWeight: FontWeight.w600))),
        ]),
        if (tt != null) ...[
          const SizedBox(height: 6),
          ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: pct, minHeight: 5, backgroundColor: k.chipBg, color: k.accent)),
        ],
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: TnBtn(
              st.label,
              primary: true,
              small: false,
              icon: st.act == 'winner' ? Icons.emoji_events : (st.act == 'start' || st.act == 'draw' ? Icons.casino_outlined : null),
              onTap: st.disabled ? null : () => context.push(Routes.tournamentPath(widget.sessionId) + (act == null ? '' : '?act=$act')),
            ),
          ),
          if (tt == null) IconButton(tooltip: t('tourInfoBtn'), icon: const Icon(Icons.info_outline), onPressed: () => showTnInfo(context, c)),
        ]),
      ]),
    );
  }
}
