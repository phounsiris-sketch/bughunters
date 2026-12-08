import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../engine/live_engine.dart';
import '../logic/live_rules.dart';
import 'add_player_sheet.dart';
import 'count_view.dart' show boLabel;
import 'live_support.dart';

/// The setup screen: game type + format, current session, the two team boxes with slots and the swap button, the pool of session
/// players, the rules and Start. The live Players editor is THIS screen on a draft ([LiveEngine.draft]): same boxes, same pool,
/// same swap, same Suggest button (owner rule: no new sheets for player changes).
class SetupView extends StatelessWidget {
  const SetupView({super.key, required this.engine, required this.colors, required this.onBack, required this.onChangeSession});
  final LiveEngine engine;
  final TeamColors colors;
  final VoidCallback onBack;
  final VoidCallback onChangeSession;

  bool get editor => engine.mode == LiveMode.players;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final g = engine.game!;
    final s = engine.inputs.session(g.sid);
    final line = engine.line;
    final canStart = editor ? engine.draftReady : g.isReady;
    final hint = editor
        ? (t('lsPeHint'), true)
        : g.np
            ? (t('lsNewPairTitle'), true)
            : g.saved > 0
                ? (t('lsSamePlayers'), false)
                : null;
    return Scaffold(
      backgroundColor: tk.bg,
      appBar: AppBar(
        backgroundColor: tk.surface,
        foregroundColor: tk.text,
        leading: IconButton(key: const ValueKey('setupBack'), icon: const Icon(Icons.arrow_back), tooltip: t('back'), onPressed: onBack),
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(editor ? t('lsPlayers') : t('lsTitle'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          Text(
            editor ? t('lsPeScore', {'a': g.sa, 'b': g.sb}) : (g.test ? t('lsTestBadge') : '${s?.date ?? ''} · ${s?.courtName ?? ''}'),
            style: TextStyle(fontSize: 12, color: tk.textMuted),
          ),
        ]),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
        if (!editor) _Opts(engine: engine),
        if (!editor && !g.test)
          Card(
            color: tk.card,
            child: ListTile(
              key: const ValueKey('currentSession'),
              onTap: onChangeSession,
              title: Text(s?.courtName.isNotEmpty == true ? s!.courtName : '–', style: TextStyle(color: tk.text, fontWeight: FontWeight.w700)),
              subtitle: Text('${t('lsCurrentGame')} · ${s?.date ?? ''}', style: TextStyle(color: tk.textMuted)),
              trailing: Text(t('lsChange'), style: TextStyle(color: tk.accent, fontWeight: FontWeight.w700)),
            ),
          ),
        if (hint != null)
          Card(
            color: tk.card,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(children: [
                Icon(Icons.group, size: 16, color: tk.accent),
                const SizedBox(width: 8),
                Expanded(child: Text(hint.$1, style: TextStyle(color: tk.text, fontWeight: FontWeight.w700))),
                if (hint.$2 && !g.test) TextButton(key: const ValueKey('suggest'), onPressed: engine.suggestNow, child: Text(t('lsSuggestBtn'))),
              ]),
            ),
          ),
        TeamBoxes(engine: engine, colors: colors, a: line.a, b: line.b),
        const SizedBox(height: 12),
        PoolCard(engine: engine),
        if (!editor) _Rules(cap: engine.cap),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton.icon(
            key: ValueKey(editor ? 'playersDone' : 'startBtn'),
            onPressed: canStart ? (editor ? engine.playersDone : engine.startMatch) : null,
            icon: Icon(editor ? Icons.check : Icons.scoreboard_outlined),
            label: Text(editor ? t('done') : t('lsStart')),
          ),
        ),
      ),
    );
  }
}

/// Game type and format on one row
class _Opts extends StatelessWidget {
  const _Opts({required this.engine});
  final LiveEngine engine;
  @override
  Widget build(BuildContext context) {
    final g = engine.game!;
    Widget seg<T>(List<(T, String, String)> items, T cur, void Function(T) on, String name) => SegmentedButton<T>(
          showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
          segments: [for (final i in items) ButtonSegment(value: i.$1, label: Text(i.$2), tooltip: i.$3)],
          selected: {cur},
          onSelectionChanged: (v) => on(v.first),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        seg<String>([for (final x in ['md', 'wd', 'xd', 'singles']) (x, t('lsTypeShort_$x'), t('gameType_$x'))], g.type, (x) async {
          if (x == g.type) return;
          if (g.hasScore && !await askYes(context, t('lsLoseScoreConfirm'), danger: true)) return;
          engine.setType(x);
        }, 'type'),
        seg<int>([(1, t('lsTabSingle'), boLabel(1)), (2, t('lsTabRematch'), boLabel(2)), (3, t('lsTabBo3Short'), t('lsTabBo3'))], g.bo, engine.setBo, 'fmt'),
      ]),
    );
  }
}

/// The Team A / swap / Team B boxes (shared by setup and the live Players editor)
class TeamBoxes extends StatelessWidget {
  const TeamBoxes({super.key, required this.engine, required this.colors, required this.a, required this.b});
  final LiveEngine engine;
  final TeamColors colors;
  final List<String> a;
  final List<String> b;

  @override
  Widget build(BuildContext context) {
    final tgt = engine.targetSide, size = engine.size;
    Widget box(String side, List<String> ids, Color from, Color to) => Expanded(
          child: Container(
            key: ValueKey('teamBox$side'),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [from, to]),
              borderRadius: BorderRadius.circular(16),
              border: tgt == side ? Border.all(color: Colors.white, width: 2.5) : null,
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Flexible(child: Text('${t('lsTeam')} $side', overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
                const Spacer(),
                Text('${ids.length}/$size', style: const TextStyle(color: Colors.white70)),
              ]),
              const SizedBox(height: 6),
              for (final u in ids)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: GestureDetector(
                    key: ValueKey('rm$side$u'),
                    onTap: () => engine.removePlayer(side, u),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(4, 3, 8, 3),
                      decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(20)),
                      child: Row(children: [
                        LiveAvatar(engine.nameOf(u), uid: u),
                        const SizedBox(width: 6),
                        Expanded(child: Text(engine.nameOf(u), overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
                        const Icon(Icons.close, size: 12, color: Colors.white70),
                      ]),
                    ),
                  ),
                ),
              for (var i = ids.length; i < size; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: GestureDetector(
                    key: ValueKey('slot$side$i'),
                    onTap: () => engine.setTarget(side),
                    child: Semantics(
                      button: true,
                      label: '${t('lsTeam')} $side: ${t('lsSlotPick')}',
                      child: Container(
                        height: 34,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white54, width: tgt == side && i == ids.length ? 2 : 1)),
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.add, size: 16, color: Colors.white), const SizedBox(width: 4), Flexible(child: Text(t('lsSlotPick'), overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white)))]),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        );
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      box('A', a, colors.aFrom, colors.aTo),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 30),
        child: IconButton.filledTonal(key: const ValueKey('swapTeams'), tooltip: t('lsSwapTeams'), onPressed: engine.swapTeams, icon: const Icon(Icons.swap_horiz)),
      ),
      box('B', b, colors.bFrom, colors.bTo),
    ]);
  }
}

/// Session players not on court (tap = into the target team) and "+ Add player"
class PoolCard extends StatelessWidget {
  const PoolCard({super.key, required this.engine});
  final LiveEngine engine;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final g = engine.game!;
    final s = engine.inputs.session(g.sid);
    final line = engine.line, taken = [...line.a, ...line.b];
    final pool = engine.byName([for (final u in (g.test ? lsMockIds : (s?.players ?? const <String>[]))) if (!taken.contains(u)) u]);
    final canAdd = !g.test && s != null && engine.inputs.canAddPlayers(s.id);
    final tgt = engine.targetSide;
    return Card(
      color: tk.card,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.group, size: 14, color: tk.accent),
            const SizedBox(width: 6),
            Flexible(child: Text(t('lsPickPlayers'), overflow: TextOverflow.ellipsis, style: TextStyle(color: tk.text, fontWeight: FontWeight.w800))),
            if (tgt != null) Text('  → ${t('lsTeam')} $tgt', style: TextStyle(color: tk.textMuted)),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final u in pool)
              ActionChip(
                key: ValueKey('pool$u'),
                avatar: LiveAvatar(engine.nameOf(u), uid: u, size: 22),
                label: Text(engine.nameOf(u)),
                onPressed: () => engine.addPlayer(u),
              ),
            if (canAdd)
              ActionChip(key: const ValueKey('poolAdd'), avatar: const Icon(Icons.add, size: 18), label: Text(t('lsAddPlayerBtn')), onPressed: () => showAddPlayerSheet(context, engine)),
          ]),
          if (pool.isEmpty && !canAdd) Text(t('lsNoMore'), style: TextStyle(color: tk.textMuted)),
        ]),
      ),
    );
  }
}

class _Rules extends StatelessWidget {
  const _Rules({required this.cap});
  final int cap;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    Widget row(IconData i, String s) => Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Row(children: [Icon(i, size: 16, color: tk.accent), const SizedBox(width: 8), Expanded(child: Text(s, style: TextStyle(color: tk.textSecondary)))]));
    return Card(
      color: tk.card,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('lsRules'), style: TextStyle(color: tk.text, fontWeight: FontWeight.w800)),
          row(Icons.military_tech, t('lsRule1', {'n': lsStartPoints})),
          row(Icons.check, t('lsRule2')),
          row(Icons.workspace_premium, t('lsRule3', {'cap': cap})),
          row(Icons.sports_tennis, t('lsRule4')),
        ]),
      ),
    );
  }
}
