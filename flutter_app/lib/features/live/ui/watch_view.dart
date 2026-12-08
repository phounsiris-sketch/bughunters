import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../engine/live_engine.dart';
import '../logic/live_game.dart';
import '../logic/live_rules.dart';
import 'count_view.dart';
import 'live_chrome.dart';
import 'live_support.dart';

/// Read-only board of another phone (an iPad on a stand, a friend's phone), with a "Live / Delayed" badge,
/// the serve shuttle, a Mirror button (local flip) and "Take over scoring" for people who may.
class WatchView extends StatelessWidget {
  const WatchView({super.key, required this.engine, required this.onExit, required this.onTakeOver, this.online = true});
  final LiveEngine engine;
  final VoidCallback onExit;
  final VoidCallback onTakeOver;
  final bool online;

  /// The board as a [LiveGame] so the same half widget draws it
  static LiveGame gameOf(Map<String, dynamic> w) => LiveGame(
        sid: '${w['sid']}',
        type: '${w['type'] ?? 'md'}',
        a: List<String>.from(w['a'] as List? ?? const []),
        b: List<String>.from(w['b'] as List? ?? const []),
        sa: w['sa'] as int? ?? 0,
        sb: w['sb'] as int? ?? 0,
        serve: w['serve'] == 'B' ? 'B' : 'A',
        over: w['over'] as String?,
        bo: w['bo'] as int? ?? 1,
        sw: Map<String, int>.from(w['sw'] as Map? ?? const {'A': 0, 'B': 0}),
        gl: [for (final g in (w['gl'] as List? ?? const [])) GameScore.fromJson(g)],
        saved: ((w['saved'] as num?) ?? 0).toInt(),
        test: w['test'] == true,
      );

  @override
  Widget build(BuildContext context) {
    final w = engine.watch;
    if (w == null) return const SizedBox.shrink();
    final g = gameOf(w);
    final colors = colorsOfBoard(w);
    final badge = engine.syncBadge(online: online);
    final gp = lsGamePoint(g.sa, g.sb, engine.cap);
    final decides = gp != null && g.bo > 1 && lsMatchDecided(g, gp);
    final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;
    final halves = [for (final s in engine.sideOrder) Expanded(child: TeamHalf(engine: engine, side: s, colors: colors, interactive: false, game: g))];
    final n = g.bo > 1 ? g.swA + g.swB + 1 : g.saved + 1;
    final top = MediaQuery.paddingOf(context).top;
    final mirrored = engine.swapped != (w['swap'] == true);
    final pillText = engine.watchWaiting ? t('lsWaitNext') : '${t('lsWatching')}${g.test ? ' · ${t('lsTestBadge')}' : ''} · ${t('lsGameN', {'n': n})}${g.bo > 1 ? ' · ${boLabel(g.bo)}' : ''}';
    return LayoutBuilder(builder: (context, bc) {
      final mid = bc.maxHeight / 2;
      return Stack(children: [
        Positioned.fill(child: landscape ? Row(children: halves) : Column(children: halves)),
        if (badge.level != SyncLevel.none) Positioned(top: 8 + top, left: 0, right: 0, child: Center(child: SyncPill(badge))),
        Positioned(left: 12, top: 12 + top, child: LsExitButton(key: const ValueKey('watchExit'), onPressed: onExit)),
        if (engine.canTakeWatched)
          Positioned(
            right: 12,
            top: 12 + top,
            child: LsExitButton(key: const ValueKey('takeOverBtn'), icon: 'scoreboard', label: t(engine.lostSid == g.sid ? 'lsTkBack' : 'lsTkBtn'), onPressed: onTakeOver),
          ),
        LsMidRow(children: [
          LsPill(pillText, textKey: const ValueKey('watchPill')),
          LsMidButton(key: const ValueKey('mirrorBtn'), tooltip: t('lsMirror'), size: 56, ring: true, on: mirrored, onPressed: () => engine.swapSides(), child: const LsSwapIcon()),
        ]),
        if (gp != null && g.over == null)
          Positioned(
            left: 0,
            right: 0,
            top: lsWide(context) ? null : mid + 36,
            bottom: lsWide(context) ? 76 : null,
            child: IgnorePointer(child: Center(child: LsGamePoint('${decides ? lt('fl_matchPoint') : t('lsGamePoint')} · ${t('lsTeam')} $gp'))),
          ),
      ]);
    });
  }
}
