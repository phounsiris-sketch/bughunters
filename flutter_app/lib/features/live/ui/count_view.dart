import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../engine/live_engine.dart';
import '../logic/live_game.dart';
import '../logic/live_rules.dart';
import 'live_chrome.dart';
import 'live_support.dart';

/// The counting screen (web _lsCountHtml): two team halves, left zone = minus, right zone = plus. Taps register on
/// finger down (spamming + and - counts every tap). Landscape puts the halves side by side.
/// Look: css `.ls-*` (full-bleed split, giant white digits, dark pill controls on the seam).
class CountView extends StatelessWidget {
  const CountView({
    super.key,
    required this.engine,
    required this.colors,
    required this.onExit,
    required this.onFullscreen,
    this.online = true,
  });
  final LiveEngine engine;
  final TeamColors colors;
  final VoidCallback onExit;
  final VoidCallback onFullscreen;
  final bool online;

  @override
  Widget build(BuildContext context) {
    final g = engine.game!;
    final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;
    final order = engine.sideOrder;
    final halves = [for (final s in order) Expanded(child: TeamHalf(engine: engine, side: s, colors: colors))];
    final badge = engine.syncBadge(online: online);
    final top = MediaQuery.paddingOf(context).top;
    return LayoutBuilder(builder: (context, bc) {
      final mid = bc.maxHeight / 2;
      return Stack(children: [
        Positioned.fill(child: landscape ? Row(children: halves) : Column(children: halves)),
        if (badge.level != SyncLevel.none) Positioned(top: 8 + top, left: 0, right: 0, child: Center(child: SyncPill(badge))),
        if (!lsPhone(context)) Positioned(left: 12, top: 12 + top, child: _ExitButton(onPressed: onExit)),
        if (g.test) Positioned(top: 14 + top, left: 0, right: 0, child: Center(child: _TestBadge())),
        _MidBar(engine: engine),
        if (engine.mode != LiveMode.menu && g.over == null) ..._banners(context, mid),
        if (engine.mode == LiveMode.menu) ..._menu(context, mid),
        if (g.over != null) _OverPanel(engine: engine),
      ]);
    });
  }

  List<Widget> _banners(BuildContext context, double mid) {
    final g = engine.game!;
    final out = <Widget>[];
    if (engine.endsPrompt) {
      out.add(lsWide(context)
          ? Positioned(left: 0, right: 0, bottom: 134, child: Center(child: _EndsPrompt(engine: engine)))
          : Positioned(left: 0, right: 0, top: mid - 82 - 52, child: Center(child: _EndsPrompt(engine: engine))));
    }
    final gp = lsGamePoint(g.sa, g.sb, engine.cap);
    if (gp != null) {
      final decides = g.bo > 1 && lsMatchDecided(g, gp);
      final label = LsGamePoint('${decides ? lt('fl_matchPoint') : t('lsGamePoint')} · ${t('lsTeam')} $gp', textKey: const ValueKey('gamePoint'));
      out.add(Positioned(
        left: 0,
        right: 0,
        top: lsWide(context) ? null : mid + 36,
        bottom: lsWide(context) ? 76 : null,
        child: IgnorePointer(child: Center(child: label)),
      ));
    }
    return out;
  }

  /// css `.ls-menu`: dark panel, 3 columns of tiles (Players first and full width), round close button under it
  List<Widget> _menu(BuildContext context, double mid) {
    final g = engine.game!;
    final tk = AppTokens.of(context);
    final wide = lsWide(context);
    Widget tile(String icon, String label, VoidCallback f, {Key? key, bool first = false}) => GsPressable(
          onTap: f,
          child: Container(
            key: key,
            constraints: BoxConstraints(minHeight: first ? 72 : 96),
            decoration: BoxDecoration(color: first ? tk.primary : kLsMenuTile, borderRadius: BorderRadius.circular(18)),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: first
                ? Row(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
                    GsIcon(icon, size: 32, color: Colors.white),
                    const SizedBox(width: 8),
                    Text(label, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
                  ])
                : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    GsIcon(icon, size: 32, color: Colors.white),
                    const SizedBox(height: 8),
                    Text(label, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
                  ]),
          ),
        );
    final others = <Widget>[
      tile('back', t('lsExit'), () {
        engine.menu(false);
        onExit();
      }),
      tile('trash', t('lsReset'), () async {
        if (await askYes(context, t('lsResetConfirm'), danger: true)) engine.reset();
      }),
      tile('settings', t('lsSettings'), engine.openSettings),
      tile('scoreboard', t('lsFullscreen'), () {
        engine.menu(false);
        onFullscreen();
      }),
    ];
    final cols = wide ? 4 : 3;
    final rows = <Widget>[];
    for (var i = 0; i < others.length; i += cols) {
      final chunk = others.sublist(i, (i + cols).clamp(0, others.length));
      rows.add(Padding(
        padding: EdgeInsets.only(top: rows.isEmpty && g.over != null ? 0 : 12),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var c = 0; c < cols; c++) ...[if (c > 0) const SizedBox(width: 12), Expanded(child: c < chunk.length ? chunk[c] : const SizedBox.shrink())],
          ]),
        ),
      ));
    }
    final panelW = wide ? 640.0 : null;
    return [
      Positioned.fill(child: GestureDetector(onTap: () => engine.menu(false), child: const ColoredBox(color: Color(0x66000000)))),
      Positioned(
        left: wide ? null : 12,
        right: wide ? null : 12,
        top: mid,
        child: wide
            ? Center(child: _menuPanel(g, tile, rows, panelW))
            : FractionalTranslation(translation: const Offset(0, -0.62), child: _menuPanel(g, tile, rows, panelW)),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: mid + 74,
        child: Center(
          child: GsPressable(
            onTap: () => engine.menu(false),
            child: Container(
              width: 64,
              height: 64,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: kLsMenuBg, shape: BoxShape.circle),
              child: const GsIcon('close', size: 26, color: Colors.white),
            ),
          ),
        ),
      ),
    ];
  }

  Widget _menuPanel(LiveGame g, Widget Function(String, String, VoidCallback, {Key? key, bool first}) tile, List<Widget> rows, double? w) {
    return Container(
      width: w,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: kLsMenuBg, borderRadius: BorderRadius.circular(24)),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (g.over == null) tile('users', t('lsPlayers'), () => engine.openPlayers(), key: const ValueKey('menuPlayers'), first: true),
        ...rows,
      ]),
    );
  }
}

/// css `.ls-sync`: small dark capsule with a green dot when live
class SyncPill extends StatelessWidget {
  const SyncPill(this.badge, {super.key});
  final SyncBadge badge;

  @override
  Widget build(BuildContext context) {
    final bg = switch (badge.level) { SyncLevel.warn => kLsGpText, SyncLevel.ok => kLsSyncBg, _ => const Color(0xFFB91C1C) };
    return Container(
      key: const ValueKey('syncPill'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (badge.level == SyncLevel.ok) Container(width: 7, height: 7, margin: const EdgeInsets.only(right: 6), decoration: const BoxDecoration(color: Color(0xFF34D399), shape: BoxShape.circle)),
        Text(t(badge.textKey, badge.args), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: .3)),
      ]),
    );
  }
}

/// css `.ls-exit`
class LsExitButton extends StatelessWidget {
  const LsExitButton({super.key, required this.onPressed, this.label, this.icon = 'back'});
  final VoidCallback onPressed;
  final String? label;
  final String icon;
  @override
  Widget build(BuildContext context) => GsPressable(
        onTap: onPressed,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.only(left: 10, right: 14),
          decoration: BoxDecoration(color: kLsDarkSoft, borderRadius: BorderRadius.circular(22)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            GsIcon(icon, size: 18, color: Colors.white),
            const SizedBox(width: 4),
            Text(label ?? t('lsExit'), style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
          ]),
        ),
      );
}

class _ExitButton extends StatelessWidget {
  const _ExitButton({required this.onPressed});
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => LsExitButton(key: const ValueKey('exitBtn'), onPressed: onPressed);
}

/// css `.ls-test`
class _TestBadge extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: kLsGold, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const GsIcon('warning', size: 14, color: Colors.white),
          const SizedBox(width: 6),
          Text(t('lsTestBadge'), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      );
}

/// One team's half. The score is big; names sit above it; games-won flip card when the match has several games.
class TeamHalf extends StatelessWidget {
  const TeamHalf({super.key, required this.engine, required this.side, required this.colors, this.interactive = true, this.game, this.board});
  final LiveEngine engine;
  final String side;
  final TeamColors colors;
  final bool interactive;

  /// For the watching screen: the board instead of the engine's game
  final LiveGame? game;
  final Map<String, dynamic>? board;

  /// css `filter: saturate(.5) brightness(.7)` of the losing half
  static const ColorFilter _loser = ColorFilter.matrix(<double>[
    0.2824, 0.2503, 0.0252, 0, 0, //
    0.0746, 0.4581, 0.0252, 0, 0, //
    0.0746, 0.2503, 0.2330, 0, 0, //
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final g = game ?? engine.game!;
    final a = side == 'A';
    final from = a ? colors.aFrom : colors.bFrom, to = a ? colors.aTo : colors.bTo;
    final score = a ? g.sa : g.sb;
    final ids = engine.byName(a ? g.a : g.b);
    final end = lsEnd(g);
    final won = g.over == side;
    final cls = end == null ? '' : (end == 'draw' ? 'draw' : (won ? 'win' : 'lose'));
    final shown = lsShown(g);
    final serving = g.serve == side && g.over == null;
    final canEditPlayers = interactive && g.over == null && engine.mode == LiveMode.count;
    final size = MediaQuery.sizeOf(context);
    final wide = lsWide(context);
    final phone = lsPhone(context);
    final slotH = wide ? lsClamp(size.height * .216, 81, 180) : lsClamp(size.height * .135, 50, 135);
    final shuttle = wide ? lsClamp(size.height * .198, 72, 171) : lsClamp(size.height * .126, 47, 126);
    final scoreSize = lsScoreSize(context);
    final top = MediaQuery.paddingOf(context).top;
    final firstHalf = engine.sideOrder.first == side;
    // glow behind the winner's names: the crown / trophy of css `.ls-crown`
    final crown = end != null && (end == 'draw' || won);
    final half = Container(
      key: ValueKey('half$side'),
      decoration: BoxDecoration(
        // css linear-gradient(160deg, from, to)
        gradient: LinearGradient(begin: const Alignment(-0.47, -1.18), end: const Alignment(0.47, 1.18), colors: [from, to]),
      ),
      child: Stack(children: [
        if (interactive)
          Positioned.fill(
            child: Row(children: [
              Expanded(child: _Zone(key: ValueKey('minus$side'), minus: true, wide: wide, onDown: () => _tap(-1))),
              Expanded(child: _Zone(key: ValueKey('plus$side'), minus: false, wide: wide, onDown: () => _tap(1))),
            ]),
          ),
        if (crown)
          Positioned.fill(
            child: IgnorePointer(
              child: Center(
                child: Opacity(
                  opacity: .55,
                  child: GsIcon(end == 'match' ? 'trophy' : 'medal', size: lsClamp(size.height * (end == 'match' ? .42 : .34), 0, size.width * .8), color: const Color(0xFFFACC15)),
                ),
              ),
            ),
          ),
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !canEditPlayers,
            child: Padding(
              padding: EdgeInsets.fromLTRB(wide ? 24 : 16, (firstHalf ? top : 0) + 12, wide ? 24 : 16, wide ? 76 : 28),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                // counting: css `.ls-head` (small serve shuttle beside the team name); watching: the big `.ls-serve-slot`
                if (interactive)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: SizedBox(
                      height: 30,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        if (serving) GsIcon('shuttle', size: 26, color: Colors.white),
                        if (!phone) ...[
                          if (serving) const SizedBox(width: 8),
                          Text('${t('lsTeam')} $side'.toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 22, letterSpacing: 2)),
                        ],
                      ]),
                    ),
                  )
                else ...[
                  SizedBox(height: slotH, child: Center(child: serving ? GsIcon('shuttle', size: shuttle, color: Colors.white) : null)),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('${t('lsTeam')} $side'.toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 22, letterSpacing: 2)),
                  ),
                ],
                for (var i = 0; i < ids.length; i++) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 6), child: _chip(context, ids[i], canEditPlayers)),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '$score',
                        key: ValueKey('score$side'),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: scoreSize,
                          fontWeight: FontWeight.w700,
                          height: 1.0,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          shadows: [Shadow(color: Color(crown ? 0x8C000000 : 0x2E000000), blurRadius: crown ? 10 : 12, offset: const Offset(0, 2))],
                        ),
                      ),
                    ),
                  ),
                ),
                if (g.bo > 1) _FlipBoard(side: side, a: shown.A, b: shown.B, gl: shown.gl),
              ]),
            ),
          ),
        ),
      ]),
    );
    return cls == 'lose' ? ColorFiltered(colorFilter: _loser, child: half) : half;
  }

  /// css `.ls-chip`: glass capsule, avatar 26, name 13/600, pen when the player can be changed
  Widget _chip(BuildContext context, String u, bool pick) {
    final name = engine.nameOf(u);
    final child = Container(
      constraints: const BoxConstraints(minHeight: 34),
      padding: const EdgeInsets.fromLTRB(3, 3, 12, 3),
      decoration: BoxDecoration(color: const Color(0x38FFFFFF), borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        LiveAvatar(name, uid: u, size: 26),
        const SizedBox(width: 6),
        Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600))),
        if (pick) const Padding(padding: EdgeInsets.only(left: 8), child: Opacity(opacity: .8, child: GsIcon('pen', size: 12, color: Colors.white))),
      ]),
    );
    if (!pick) return child;
    return Semantics(
      button: true,
      label: t('lsChgAria', {'name': name}),
      child: GestureDetector(key: ValueKey('chip$u'), behavior: HitTestBehavior.opaque, onTap: () => engine.openPlayers(u), child: child),
    );
  }

  void _tap(int delta) {
    if (engine.tap(side, delta)) {
      engine.game?.over != null ? HapticFeedback.heavyImpact() : HapticFeedback.lightImpact();
    }
  }
}

/// css `.ls-zone`: half of the half; the minus side is a little darker, the round button sits below the centre line
class _Zone extends StatelessWidget {
  const _Zone({super.key, required this.minus, required this.wide, required this.onDown});
  final bool minus;
  final bool wide;
  final VoidCallback onDown;
  @override
  Widget build(BuildContext context) {
    final d = minus ? (wide ? 52.0 : 38.0) : (wide ? 72.0 : 50.0);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => onDown(),
      child: Container(
        color: minus ? const Color(0x29000000) : null,
        alignment: minus ? Alignment.centerLeft : Alignment.centerRight,
        padding: EdgeInsets.fromLTRB(16, wide ? 0 : 70, 16, 0),
        child: Container(
          width: d,
          height: d,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: minus ? const Color(0x38FFFFFF) : const Color(0xEBFFFFFF)),
          child: GsIcon(minus ? 'minus' : 'plus', size: minus ? 18 : 24, color: minus ? Colors.white : const Color(0xFF444444)),
        ),
      ),
    );
  }
}

/// Games won (big) and the points of each finished game under it ("G1 21", winner in bold)
class _FlipBoard extends StatelessWidget {
  const _FlipBoard({required this.side, required this.a, required this.b, required this.gl});
  final String side;
  final int a;
  final int b;
  final List<GameScore> gl;
  @override
  Widget build(BuildContext context) {
    final mine = side == 'A' ? a : b, other = side == 'A' ? b : a;
    return IgnorePointer(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          key: ValueKey('won$side'),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(10), border: mine > other ? Border.all(color: Colors.white) : null),
          child: Text('$mine', style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900)),
        ),
        SizedBox(
          height: 22,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < gl.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text('${t('lsGameShort', {'n': i + 1})} ${side == 'A' ? gl[i].a : gl[i].b}',
                    style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: (side == 'A' ? gl[i].a > gl[i].b : gl[i].b > gl[i].a) ? FontWeight.w900 : FontWeight.w400)),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// Undo, "Game N to 21 (bo)", Swap sides, Menu: on the seam between the halves (css `.ls-mid`)
class _MidBar extends StatelessWidget {
  const _MidBar({required this.engine});
  final LiveEngine engine;
  @override
  Widget build(BuildContext context) {
    final g = engine.game!;
    final multi = g.bo > 1;
    final n = multi ? g.swA + g.swB + 1 : g.saved + 1;
    final label = StringBuffer(t('lsGameN', {'n': n}));
    if (!lsPhone(context)) {
      label.write(' · ${t('lsTo', {'n': lsStartPoints})}');
      if (multi) label.write(' · ${boLabel(g.bo)} (${g.swA}–${g.swB})');
    }
    return LsMidRow(children: [
      LsMidButton(key: const ValueKey('undoBtn'), tooltip: t('lsUndo'), onPressed: engine.undo, child: const GsIcon('history', size: 22)),
      LsPill(label.toString(), textKey: const ValueKey('pill')),
      LsMidButton(key: const ValueKey('swapBtn'), tooltip: t('lsSwap'), size: 56, ring: true, on: engine.swapped, onPressed: () => engine.swapSides(), child: const LsSwapIcon()),
      LsMidButton(key: const ValueKey('menuBtn'), tooltip: t('lsMenu'), onPressed: () => engine.menu(true), child: const GsIcon('settings', size: 22)),
    ]);
  }
}

String boLabel(int n) => n == 1 ? t('lsSingleGame') : (n == 2 ? t('lsTwoGames') : t('lsBestOf', {'n': n}));

/// "Change ends?" with a Swap button (badminton: after each game and at 11 in the decider). css `.ls-ends`
class _EndsPrompt extends StatelessWidget {
  const _EndsPrompt({required this.engine});
  final LiveEngine engine;
  @override
  Widget build(BuildContext context) => Container(
        key: const ValueKey('endsPrompt'),
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.all(Radius.circular(999)), boxShadow: [BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 6))]),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(t('lsChangeEnds'), style: const TextStyle(color: Color(0xFF0F1B2D), fontSize: 14, fontWeight: FontWeight.w700)),
          const SizedBox(width: 8),
          GsPressable(
            onTap: () => engine.swapSides(),
            child: Container(
              constraints: const BoxConstraints(minHeight: 40),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(color: kLsSwapOn, borderRadius: BorderRadius.circular(999)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const LsSwapIcon(size: 16),
                const SizedBox(width: 6),
                Text(t('lsSwapDo'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
          const SizedBox(width: 8),
          GsPressable(
            onTap: engine.endsDismiss,
            child: const SizedBox(width: 40, height: 40, child: Center(child: GsIcon('close', size: 14, color: Color(0xFF0F1B2D)))),
          ),
        ]),
      );
}

/// Game over: result, and what next (save and continue, new pair, finish). A decided best-of match shows one summary to check first.
class _OverPanel extends StatefulWidget {
  const _OverPanel({required this.engine});
  final LiveEngine engine;
  @override
  State<_OverPanel> createState() => _OverPanelState();
}

class _OverPanelState extends State<_OverPanel> {
  bool _busy = false;

  Future<void> _save(Object next) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.engine.saveGame(next);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.engine;
    final g = e.game!;
    final w = g.over!;
    final after = lsSeriesAfter(g, w);
    final decided = lsMatchDecided(g, w);
    final multi = g.bo > 1;
    final draw = decided && after.A == after.B;
    final title = draw
        ? t('lsMatchDraw', {'a': after.A, 'b': after.B})
        : decided
            ? t('lsMatchWins', {'team': '${t('lsTeam')} $w', 'a': after.A, 'b': after.B})
            : t('lsWins', {'team': '${t('lsTeam')} $w'});
    final tk = AppTokens.of(context);
    final canNewPair = !g.test && g.tour == null && (g.bo == 1 || decided);
    final all = [...g.gl, GameScore(g.sa, g.sb)];
    final buttons = <Widget>[
      if (g.test) ...[
        GsButton(key: const ValueKey('testAgain'), label: t(decided ? 'lsRematch' : 'lsTestAgain'), icon: 'scoreboard', onPressed: e.testAgain),
        GsButton(label: t('lsExit'), kind: GsButtonKind.secondary, onPressed: () => e.exit()),
      ] else ...[
        GsButton(key: const ValueKey('saveNext'), label: t(decided ? 'lsRematch' : 'lsSaveNext'), icon: 'check', onPressed: _busy ? null : () => _save(true)),
        if (canNewPair) GsButton(key: const ValueKey('saveNewPair'), label: t('lsNewPair'), icon: 'users', kind: GsButtonKind.secondary, onPressed: _busy ? null : () => _save('pair')),
        GsButton(key: const ValueKey('saveFinish'), label: t('lsSaveFinish'), kind: GsButtonKind.secondary, onPressed: _busy ? null : () => _save(false)),
      ],
      // css .link-btn
      GsPressable(
        onTap: e.undo,
        child: Container(
          key: const ValueKey('overUndo'),
          height: 28,
          alignment: Alignment.center,
          child: Text(t('lsUndo'), style: TextStyle(color: tk.primary, fontSize: 16)),
        ),
      ),
    ];
    final wide = lsWide(context);
    final panel = Container(
      key: const ValueKey('overPanel'),
      width: wide ? lsClamp(MediaQuery.sizeOf(context).width * .9, 0, 460) : null,
      margin: EdgeInsets.symmetric(horizontal: wide ? 0 : 14, vertical: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: tk.card, borderRadius: BorderRadius.circular(Gs.rModal)),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (decided && multi) Padding(padding: const EdgeInsets.only(bottom: 10), child: _cap(tk, t('lsConfirmMatch'))),
        _title(tk, draw, title, size: decided && multi ? 30 : 28),
        const SizedBox(height: 18),
        if (decided && multi) ...[
          _row(tk, '', '${t('lsTeam')} A', '${t('lsTeam')} B', head: true),
          for (var i = 0; i < all.length; i++) _row(tk, t('lsGameN', {'n': i + 1}), '${all[i].a}', '${all[i].b}', wa: all[i].a > all[i].b, wb: all[i].b > all[i].a),
          _row(tk, t('lsMatchScoreShort'), '${after.A}', '${after.B}', wa: after.A > after.B, wb: after.B > after.A, total: true),
        ] else ...[
          _cap(tk, t('lsGameResult', {'n': multi ? g.swA + g.swB + 1 : g.saved + 1})),
          const SizedBox(height: 4),
          Text('${g.sa} – ${g.sb}', textAlign: TextAlign.center, style: TextStyle(color: tk.accent, fontSize: 44, fontWeight: FontWeight.w800)),
          if (multi) Padding(padding: const EdgeInsets.only(top: 10), child: Text('${t('lsMatchScore', {'a': after.A, 'b': after.B})} · ${boLabel(g.bo)}', textAlign: TextAlign.center, style: TextStyle(color: tk.text.withValues(alpha: .85), fontSize: 14, fontWeight: FontWeight.w600))),
          if (!g.test)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (final u in e.byName(w == 'A' ? g.a : g.b)) Padding(padding: const EdgeInsets.only(bottom: 6), child: LivePerson(u, e.nameOf(u), size: 30, color: tk.text)),
              ]),
            ),
        ],
        if (g.test) Padding(padding: const EdgeInsets.only(top: 10), child: Text(t('lsTestBadge'), textAlign: TextAlign.center, style: TextStyle(color: tk.textMuted, fontSize: 12))),
        for (var i = 0; i < buttons.length; i++) Padding(padding: EdgeInsets.only(top: i == buttons.length - 1 ? 22 : 10), child: buttons[i]),
      ]),
    );
    return Stack(children: [
      Positioned.fill(child: Container(color: const Color(0x99000000))),
      Center(child: SingleChildScrollView(child: panel)),
    ]);
  }

  /// css `.ls-over-cap`: 13/600, 70% opacity
  Widget _cap(AppTokens tk, String text) => Text(text, textAlign: TextAlign.center, style: TextStyle(color: tk.text.withValues(alpha: .7), fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: .4));

  /// css `.ls-over-title`: gold medal tile + title 18/700
  Widget _title(AppTokens tk, bool draw, String title, {double size = 28}) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFCD34D), kLsGold]),
            boxShadow: const [BoxShadow(color: Color(0xFFB45309), offset: Offset(0, 3))],
          ),
          child: GsIcon(draw ? 'medal' : 'medal', size: size, color: Colors.white),
        ),
        const SizedBox(width: 14),
        Flexible(child: Text(title, style: TextStyle(color: tk.text, fontSize: 18, fontWeight: FontWeight.w700))),
      ]);

  Widget _row(AppTokens tk, String label, String a, String b, {bool head = false, bool wa = false, bool wb = false, bool total = false}) {
    TextStyle st(bool w) => TextStyle(color: w ? tk.accent : tk.text, fontWeight: head || w || total ? FontWeight.w800 : FontWeight.w500, fontSize: total ? 18 : 15);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(flex: 2, child: Text(label, style: TextStyle(color: tk.textMuted, fontSize: 13))),
        Expanded(child: Text(a, textAlign: TextAlign.center, style: st(wa))),
        Expanded(child: Text(b, textAlign: TextAlign.center, style: st(wb))),
      ]),
    );
  }
}
