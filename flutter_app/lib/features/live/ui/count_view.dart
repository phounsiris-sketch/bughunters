import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../engine/live_engine.dart';
import '../logic/live_game.dart';
import '../logic/live_rules.dart';
import 'live_support.dart';

/// The counting screen (web _lsCountHtml): two team halves, left zone = minus, right zone = plus. Taps register on
/// finger down (spamming + and - counts every tap). Landscape puts the halves side by side.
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
    return Stack(children: [
      Positioned.fill(child: landscape ? Row(children: halves) : Column(children: halves)),
      if (badge.level != SyncLevel.none) Positioned(top: 8, left: 0, right: 0, child: Center(child: SyncPill(badge))),
      Positioned(
        left: 8,
        top: MediaQuery.paddingOf(context).top + 4,
        child: _ExitButton(onPressed: onExit),
      ),
      if (g.test) Positioned(top: MediaQuery.paddingOf(context).top + 4, right: 8, child: _TestBadge()),
      _MidBar(engine: engine),
      if (engine.mode != LiveMode.menu && g.over == null) ..._banners(context),
      if (engine.mode == LiveMode.menu) ..._menu(context),
      if (g.over != null) _OverPanel(engine: engine),
    ]);
  }

  List<Widget> _banners(BuildContext context) {
    final g = engine.game!;
    final out = <Widget>[];
    if (engine.endsPrompt) {
      out.add(Positioned(left: 16, right: 16, bottom: 110, child: _EndsPrompt(engine: engine)));
    }
    final gp = lsGamePoint(g.sa, g.sb, engine.cap);
    if (gp != null) {
      final decides = g.bo > 1 && lsMatchDecided(g, gp);
      out.add(Positioned(
        left: 0,
        right: 0,
        bottom: 64,
        child: IgnorePointer(
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.65), borderRadius: BorderRadius.circular(20)),
              child: Text('${decides ? lt('fl_matchPoint') : t('lsGamePoint')} · ${t('lsTeam')} $gp',
                  key: const ValueKey('gamePoint'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: 1)),
            ),
          ),
        ),
      ));
    }
    return out;
  }

  List<Widget> _menu(BuildContext context) {
    final g = engine.game!;
    Widget item(IconData i, String label, VoidCallback f, {Key? key}) => InkWell(
          key: key,
          onTap: f,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(i, size: 32, color: Colors.white), const SizedBox(height: 6), Text(label, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white))]),
          ),
        );
    return [
      Positioned.fill(child: GestureDetector(onTap: () => engine.menu(false), child: Container(color: Colors.black54))),
      Positioned.fill(
        child: SafeArea(
          child: Center(
            child: Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: const Color(0xEE111827), borderRadius: BorderRadius.circular(20)),
              child: Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                if (g.over == null) item(Icons.group, t('lsPlayers'), () => engine.openPlayers(), key: const ValueKey('menuPlayers')),
                item(Icons.arrow_back, t('lsExit'), () {
                  engine.menu(false);
                  onExit();
                }),
                item(Icons.delete_outline, t('lsReset'), () async {
                  if (await askYes(context, t('lsResetConfirm'), danger: true)) engine.reset();
                }),
                item(Icons.tune, t('lsSettings'), engine.openSettings),
                item(Icons.fullscreen, t('lsFullscreen'), () {
                  engine.menu(false);
                  onFullscreen();
                }),
              ]),
            ),
          ),
        ),
      ),
      Positioned(top: MediaQuery.paddingOf(context).top + 4, right: 8, child: IconButton(color: Colors.white, icon: const Icon(Icons.close, size: 26), onPressed: () => engine.menu(false))),
    ];
  }
}

class SyncPill extends StatelessWidget {
  const SyncPill(this.badge, {super.key});
  final SyncBadge badge;

  @override
  Widget build(BuildContext context) {
    final c = switch (badge.level) { SyncLevel.ok => const Color(0xFF16A34A), SyncLevel.warn => const Color(0xFFD97706), _ => const Color(0xFFDC2626) };
    return Container(
      key: const ValueKey('syncPill'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(14)),
      child: Text(t(badge.textKey, badge.args), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}

class _ExitButton extends StatelessWidget {
  const _ExitButton({required this.onPressed});
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => TextButton.icon(
        key: const ValueKey('exitBtn'),
        onPressed: onPressed,
        style: TextButton.styleFrom(foregroundColor: Colors.white, backgroundColor: Colors.black38),
        icon: const Icon(Icons.arrow_back, size: 18),
        label: Text(t('lsExit')),
      );
}

class _TestBadge extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: const Color(0xFFD97706), borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.warning_amber, size: 14, color: Colors.white), const SizedBox(width: 4), Text(t('lsTestBadge'), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700))]),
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
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: cls == 'lose' ? 0.55 : 1,
      child: Container(
        key: ValueKey('half$side'),
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [from, to]),
          border: cls == 'win' ? Border.all(color: Colors.white, width: 4) : null,
        ),
        child: Stack(children: [
          if (interactive)
            Positioned.fill(
              child: Row(children: [
                Expanded(child: _Zone(key: ValueKey('minus$side'), icon: Icons.remove, onDown: () => _tap(-1))),
                Expanded(child: _Zone(key: ValueKey('plus$side'), icon: Icons.add, big: true, onDown: () => _tap(1))),
              ]),
            ),
          Positioned.fill(
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 44, 12, 56),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (end != null && (end == 'draw' || won)) Icon(end == 'match' ? Icons.emoji_events : Icons.military_tech, size: 52, color: Colors.white),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    if (serving) const Padding(padding: EdgeInsets.only(right: 6), child: Icon(Icons.sports_tennis, size: 22, color: Colors.white)),
                    Text('${t('lsTeam')} $side', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
                  ]),
                  const SizedBox(height: 4),
                  Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 4, children: [
                    for (final u in ids)
                      _chip(context, u, canEditPlayers),
                  ]),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: IgnorePointer(
                        child: Text('$score', key: ValueKey('score$side'), style: const TextStyle(color: Colors.white, fontSize: 150, fontWeight: FontWeight.w900, height: 1.0, fontFeatures: [FontFeature.tabularFigures()])),
                      ),
                    ),
                  ),
                  if (g.bo > 1) _FlipBoard(side: side, a: shown.A, b: shown.B, gl: shown.gl),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _chip(BuildContext context, String u, bool pick) {
    final name = engine.nameOf(u);
    final child = Container(
      padding: const EdgeInsets.fromLTRB(4, 3, 10, 3),
      decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        LiveAvatar(name, uid: u, size: 26),
        const SizedBox(width: 6),
        Flexible(child: Text(name, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
        if (pick) const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.edit, size: 12, color: Colors.white70)),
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

class _Zone extends StatelessWidget {
  const _Zone({super.key, required this.icon, required this.onDown, this.big = false});
  final IconData icon;
  final VoidCallback onDown;
  final bool big;
  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => onDown(),
        child: Align(
          alignment: big ? Alignment.centerRight : Alignment.centerLeft,
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Icon(icon, size: big ? 30 : 22, color: Colors.white54)),
        ),
      );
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

/// Undo, "Game N to 21 (bo)", Swap sides, Menu
class _MidBar extends StatelessWidget {
  const _MidBar({required this.engine});
  final LiveEngine engine;
  @override
  Widget build(BuildContext context) {
    final g = engine.game!;
    final multi = g.bo > 1;
    final n = multi ? g.swA + g.swB + 1 : g.saved + 1;
    final label = StringBuffer('${t('lsGameN', {'n': n})} · ${t('lsTo', {'n': lsStartPoints})}');
    if (multi) label.write(' · ${boLabel(g.bo)} (${g.swA}–${g.swB})');
    Widget btn(IconData i, String tip, VoidCallback f, {Key? key, bool on = false}) => Container(
          decoration: BoxDecoration(color: on ? Colors.white : Colors.black54, shape: BoxShape.circle),
          child: IconButton(key: key, tooltip: tip, color: on ? Colors.black : Colors.white, icon: Icon(i, size: 24), onPressed: f),
        );
    return Positioned(
      left: 8,
      right: 8,
      bottom: 8 + MediaQuery.paddingOf(context).bottom,
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        btn(Icons.history, t('lsUndo'), engine.undo, key: const ValueKey('undoBtn')),
        const SizedBox(width: 8),
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(22)),
            child: Text(label.toString(), key: const ValueKey('pill'), overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
          ),
        ),
        const SizedBox(width: 8),
        btn(Icons.swap_horiz, t('lsSwap'), () => engine.swapSides(), key: const ValueKey('swapBtn'), on: engine.swapped),
        const SizedBox(width: 8),
        btn(Icons.settings, t('lsMenu'), () => engine.menu(true), key: const ValueKey('menuBtn')),
      ]),
    );
  }
}

String boLabel(int n) => n == 1 ? t('lsSingleGame') : (n == 2 ? t('lsTwoGames') : t('lsBestOf', {'n': n}));

/// "Change ends?" with a Swap button (badminton: after each game and at 11 in the decider)
class _EndsPrompt extends StatelessWidget {
  const _EndsPrompt({required this.engine});
  final LiveEngine engine;
  @override
  Widget build(BuildContext context) => Container(
        key: const ValueKey('endsPrompt'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: const Color(0xEE111827), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Expanded(child: Text(t('lsChangeEnds'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
          FilledButton.icon(onPressed: () => engine.swapSides(), icon: const Icon(Icons.swap_horiz, size: 16), label: Text(t('lsSwapDo'))),
          IconButton(color: Colors.white70, icon: const Icon(Icons.close, size: 16), onPressed: engine.endsDismiss),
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
        FilledButton.icon(key: const ValueKey('testAgain'), onPressed: e.testAgain, icon: const Icon(Icons.scoreboard_outlined), label: Text(t(decided ? 'lsRematch' : 'lsTestAgain'))),
        OutlinedButton(onPressed: () => e.exit(), child: Text(t('lsExit'))),
      ] else ...[
        FilledButton.icon(key: const ValueKey('saveNext'), onPressed: _busy ? null : () => _save(true), icon: const Icon(Icons.check), label: Text(t(decided ? 'lsRematch' : 'lsSaveNext'))),
        if (canNewPair) OutlinedButton.icon(key: const ValueKey('saveNewPair'), onPressed: _busy ? null : () => _save('pair'), icon: const Icon(Icons.group), label: Text(t('lsNewPair'))),
        OutlinedButton(key: const ValueKey('saveFinish'), onPressed: _busy ? null : () => _save(false), child: Text(t('lsSaveFinish'))),
      ],
      TextButton(key: const ValueKey('overUndo'), onPressed: e.undo, child: Text(t('lsUndo'))),
    ];
    return Stack(children: [
      Positioned.fill(child: Container(color: Colors.black.withValues(alpha: 0.72))),
      Center(
        child: SingleChildScrollView(
          child: Container(
            key: const ValueKey('overPanel'),
            width: 340,
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: tk.card, borderRadius: BorderRadius.circular(20)),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (decided && multi) Text(t('lsConfirmMatch'), textAlign: TextAlign.center, style: TextStyle(color: tk.textMuted, fontSize: 12)),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(draw ? Icons.military_tech : Icons.emoji_events, color: tk.accent),
                const SizedBox(width: 8),
                Flexible(child: Text(title, textAlign: TextAlign.center, style: TextStyle(color: tk.text, fontSize: 18, fontWeight: FontWeight.w800))),
              ]),
              const SizedBox(height: 10),
              if (decided && multi) ...[
                _row(tk, '', '${t('lsTeam')} A', '${t('lsTeam')} B', head: true),
                for (var i = 0; i < all.length; i++) _row(tk, t('lsGameN', {'n': i + 1}), '${all[i].a}', '${all[i].b}', wa: all[i].a > all[i].b, wb: all[i].b > all[i].a),
                _row(tk, t('lsMatchScoreShort'), '${after.A}', '${after.B}', wa: after.A > after.B, wb: after.B > after.A, total: true),
              ] else ...[
                Text(t('lsGameResult', {'n': multi ? g.swA + g.swB + 1 : g.saved + 1}), textAlign: TextAlign.center, style: TextStyle(color: tk.textMuted)),
                Text('${g.sa} – ${g.sb}', textAlign: TextAlign.center, style: TextStyle(color: tk.text, fontSize: 40, fontWeight: FontWeight.w900)),
                if (multi) Text('${t('lsMatchScore', {'a': after.A, 'b': after.B})} · ${boLabel(g.bo)}', textAlign: TextAlign.center, style: TextStyle(color: tk.textMuted)),
                const SizedBox(height: 6),
                Wrap(alignment: WrapAlignment.center, spacing: 8, children: [for (final u in e.byName(w == 'A' ? g.a : g.b)) LivePerson(u, e.nameOf(u), size: 28, color: tk.text)]),
              ],
              if (g.test) Padding(padding: const EdgeInsets.only(top: 6), child: Text(t('lsTestBadge'), textAlign: TextAlign.center, style: TextStyle(color: tk.textMuted, fontSize: 12))),
              const SizedBox(height: 12),
              for (final b in buttons) Padding(padding: const EdgeInsets.only(bottom: 6), child: b),
            ]),
          ),
        ),
      ),
    ]);
  }

  Widget _row(AppTokens tk, String label, String a, String b, {bool head = false, bool wa = false, bool wb = false, bool total = false}) {
    TextStyle st(bool w) => TextStyle(color: tk.text, fontWeight: head || w || total ? FontWeight.w800 : FontWeight.w400, fontSize: total ? 18 : 15);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(flex: 2, child: Text(label, style: TextStyle(color: tk.textMuted))),
        Expanded(child: Text(a, textAlign: TextAlign.center, style: st(wa))),
        Expanded(child: Text(b, textAlign: TextAlign.center, style: st(wb))),
      ]),
    );
  }
}
