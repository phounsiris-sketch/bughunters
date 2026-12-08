import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../engine/live_engine.dart';
import '../logic/live_rules.dart';
import 'add_player_sheet.dart';
import 'count_view.dart' show boLabel;
import 'live_chrome.dart';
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
    final sub = editor ? t('lsPeScore', {'a': g.sa, 'b': g.sb}) : (g.test ? t('lsTestBadge') : '${s?.date ?? ''} · ${s?.courtName ?? ''}');
    return Scaffold(
      backgroundColor: tk.bg,
      body: Column(children: [
        // css `.ls-bar`: brand gradient, back chevron, title + subline
        GsHeader(
          title: editor ? t('lsPlayers') : t('lsTitle'),
          subtitle: sub,
          leading: GsPressable(
            key: const ValueKey('setupBack'),
            onTap: onBack,
            semanticLabel: t('back'),
            child: const SizedBox(width: 32, height: 40, child: Center(child: GsIcon('back', size: 24, color: Colors.white))),
          ),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 10, 16, 24), children: [
            if (!editor) ...[_Opts(engine: engine), const SizedBox(height: 10)],
            if (!editor && !g.test) ...[
              GsPressable(
                key: const ValueKey('currentSession'),
                onTap: onChangeSession,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(color: tk.card, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: tk.border)),
                  child: Row(children: [
                    // css `.ls-current.sm b`: max-width 45%
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: (MediaQuery.sizeOf(context).width - 32) * .45),
                      child: Text(s?.courtName.isNotEmpty == true ? s!.courtName : '–', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: tk.text, fontSize: 14, fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text('${t('lsCurrentGame')} · ${s?.date ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: tk.textMuted, fontSize: 12))),
                    const SizedBox(width: 8),
                    Text(t('lsChange'), style: TextStyle(color: tk.accentText(Theme.of(context).brightness), fontSize: 13, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (g.test && !editor) ...[
              Container(
                constraints: const BoxConstraints(minHeight: 44),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(color: tk.card, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: tk.border)),
                child: Row(children: [
                  Text(t('lsTry'), style: TextStyle(color: tk.text, fontSize: 14, fontWeight: FontWeight.w700)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(t('lsTestBadge'), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: tk.textMuted, fontSize: 12))),
                ]),
              ),
              const SizedBox(height: 10),
            ],
            if (hint != null) ...[
              // css `.ls-same.sm`
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: tk.primary.withValues(alpha: .14), borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: tk.primary)),
                child: Row(children: [
                  GsIcon('users', size: 16, color: tk.accent),
                  const SizedBox(width: 8),
                  Expanded(child: Text(hint.$1, style: TextStyle(color: tk.text, fontSize: 13, fontWeight: FontWeight.w700))),
                  if (hint.$2 && !g.test)
                    GsPressable(
                      key: const ValueKey('suggest'),
                      onTap: engine.suggestNow,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 32),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), border: Border.all(color: tk.primary)),
                        child: Text(t('lsSuggestBtn'), style: TextStyle(color: tk.text, fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 10),
            ],
            TeamBoxes(engine: engine, colors: colors, a: line.a, b: line.b),
            const SizedBox(height: 10),
            PoolCard(engine: engine),
            if (!editor) ...[const SizedBox(height: 10), _Rules(cap: engine.cap)],
          ]),
        ),
        // css `.ls-foot`
        Container(
          decoration: BoxDecoration(color: tk.surface, border: Border(top: BorderSide(color: tk.border))),
          padding: EdgeInsets.fromLTRB(16, 12, 16, 14 + MediaQuery.paddingOf(context).bottom),
          child: GsButton(
            key: ValueKey(editor ? 'playersDone' : 'startBtn'),
            label: editor ? t('done') : t('lsStart'),
            icon: editor ? 'check' : 'scoreboard',
            onPressed: canStart ? (editor ? engine.playersDone : engine.startMatch) : null,
          ),
        ),
      ]),
    );
  }
}

/// Game type and format on one row (css `.ls-opts`: 1.2fr / 1fr, `.seg.ls-seg-sm`)
class _Opts extends StatelessWidget {
  const _Opts({required this.engine});
  final LiveEngine engine;
  @override
  Widget build(BuildContext context) {
    final g = engine.game!;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        flex: 12,
        child: _SegSm<String>([for (final x in ['md', 'wd', 'xd', 'singles']) (x, t('lsTypeShort_$x'), t('gameType_$x'))], g.type, (x) async {
          if (x == g.type) return;
          if (g.hasScore && !await askYes(context, t('lsLoseScoreConfirm'), danger: true)) return;
          engine.setType(x);
        }),
      ),
      const SizedBox(width: 8),
      Expanded(flex: 10, child: _SegSm<int>([(1, t('lsTabSingle'), boLabel(1)), (2, t('lsTabRematch'), boLabel(2)), (3, t('lsTabBo3Short'), t('lsTabBo3'))], g.bo, engine.setBo)),
    ]);
  }
}

/// css `.seg.ls-seg-sm`: track (surface, 1px border, radius 12, padding 3, gap 2), buttons 36 high, 12/600, active = primary
class _SegSm<T> extends StatelessWidget {
  const _SegSm(this.items, this.cur, this.on);
  final List<(T, String, String)> items;
  final T cur;
  final void Function(T) on;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: tk.surface, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: tk.border)),
      child: Row(children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 2),
          Expanded(
            child: Tooltip(
              message: items[i].$3,
              child: GsPressable(
                onTap: () => on(items[i].$1),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 36),
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: items[i].$1 == cur ? tk.primary : null, borderRadius: BorderRadius.circular(Gs.rSeg)),
                  child: Text(items[i].$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: items[i].$1 == cur ? Colors.white : tk.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}

/// The Team A / swap / Team B boxes (shared by setup and the live Players editor). css `.ls-teams`
class TeamBoxes extends StatelessWidget {
  const TeamBoxes({super.key, required this.engine, required this.colors, required this.a, required this.b});
  final LiveEngine engine;
  final TeamColors colors;
  final List<String> a;
  final List<String> b;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final tgt = engine.targetSide, size = engine.size;
    Widget box(String side, List<String> ids, Color from, Color to) {
      final target = tgt == side;
      return Expanded(
        child: Container(
          key: ValueKey('teamBox$side'),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [from, to]),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: target ? Colors.white : Colors.transparent, width: 2),
            boxShadow: target ? [BoxShadow(color: tk.primary, spreadRadius: 2)] : null,
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                Expanded(child: Text('${t('lsTeam')} $side'.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1.5))),
                Text('${ids.length}/$size', style: const TextStyle(color: Colors.white, fontSize: 13)),
              ]),
            ),
            for (var i = 0; i < ids.length; i++)
              Padding(
                padding: EdgeInsets.only(bottom: i == ids.length - 1 && ids.length >= size ? 0 : 6),
                child: GestureDetector(
                  key: ValueKey('rm$side${ids[i]}'),
                  onTap: () => engine.removePlayer(side, ids[i]),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 38),
                    padding: const EdgeInsets.fromLTRB(3, 3, 12, 3),
                    decoration: BoxDecoration(color: const Color(0x38FFFFFF), borderRadius: BorderRadius.circular(999)),
                    child: Row(children: [
                      LiveAvatar(engine.nameOf(ids[i]), uid: ids[i]),
                      const SizedBox(width: 6),
                      Expanded(child: Text(engine.nameOf(ids[i]), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600))),
                      const Opacity(opacity: .8, child: GsIcon('close', size: 12, color: Colors.white)),
                    ]),
                  ),
                ),
              ),
            for (var i = ids.length; i < size; i++)
              Padding(
                padding: EdgeInsets.only(bottom: i == size - 1 ? 0 : 6),
                child: GestureDetector(
                  key: ValueKey('slot$side$i'),
                  onTap: () => engine.setTarget(side),
                  child: Semantics(
                    button: true,
                    label: '${t('lsTeam')} $side: ${t('lsSlotPick')}',
                    child: Builder(builder: (context) {
                      final on = target && i == ids.length;
                      final content = Container(
                        constraints: const BoxConstraints(minHeight: 38),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(color: on ? const Color(0x47FFFFFF) : null, borderRadius: BorderRadius.circular(999), border: on ? Border.all(color: Colors.white, width: 1.5) : null),
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          const GsIcon('plus', size: 16, color: Colors.white),
                          const SizedBox(width: 4),
                          Flexible(child: Text(t('lsSlotPick'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600))),
                        ]),
                      );
                      return on ? content : LsDashedBorder(color: const Color(0xB3FFFFFF), child: content);
                    }),
                  ),
                ),
              ),
          ]),
        ),
      );
    }

    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      box('A', a, colors.aFrom, colors.aTo),
      const SizedBox(width: 6),
      GsPressable(
        key: const ValueKey('swapTeams'),
        onTap: engine.swapTeams,
        semanticLabel: t('lsSwapTeams'),
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: tk.card, border: Border.all(color: tk.controlBorder)),
          child: LsSwapIcon(size: 20, color: tk.accent),
        ),
      ),
      const SizedBox(width: 6),
      box('B', b, colors.bFrom, colors.bTo),
    ]);
  }
}

/// Session players not on court (tap = into the target team) and "+ Add player". css `.ls-poolcard`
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
    return GsCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            LsPlate('users', color: tk.primary),
            const SizedBox(width: 10),
            Flexible(child: GsSectionTitle(t('lsPickPlayers'))),
            if (tgt != null) Padding(padding: const EdgeInsets.only(left: 8), child: Text('→ ${t('lsTeam')} $tgt', style: TextStyle(color: tk.textMuted, fontSize: 12, fontWeight: FontWeight.w600))),
          ]),
        ),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final u in pool)
            GsPressable(
              key: ValueKey('pool$u'),
              onTap: () => engine.addPlayer(u),
              child: Container(
                constraints: const BoxConstraints(minHeight: 40),
                padding: const EdgeInsets.fromLTRB(3, 3, 12, 3),
                decoration: BoxDecoration(color: tk.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: tk.border)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  LiveAvatar(engine.nameOf(u), uid: u, size: 26),
                  const SizedBox(width: 6),
                  Text(engine.nameOf(u), style: TextStyle(color: tk.text, fontSize: 14)),
                ]),
              ),
            ),
          if (canAdd)
            GsPressable(
              key: const ValueKey('poolAdd'),
              onTap: () => showAddPlayerSheet(context, engine),
              child: LsDashedBorder(
                color: tk.border,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 18, height: 18, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: tk.primary.withValues(alpha: .7)), child: const GsIcon('plus', size: 12, color: Colors.white)),
                    const SizedBox(width: 6),
                    Text(t('lsAddPlayerBtn'), style: TextStyle(color: tk.accent, fontSize: 13, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            ),
        ]),
        if (pool.isEmpty && !canAdd) Text(t('lsNoMore'), style: TextStyle(color: tk.textMuted, fontSize: 13)),
      ]),
    );
  }
}

class _Rules extends StatelessWidget {
  const _Rules({required this.cap});
  final int cap;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    Widget row(Widget lead, String s) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(children: [
            SizedBox(width: 28, child: Center(child: lead)),
            const SizedBox(width: 12),
            Expanded(child: Text(s, style: TextStyle(color: tk.text, fontSize: 14, fontWeight: FontWeight.w600))),
          ]),
        );
    return GsCard(
      margin: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [LsPlate('medal', color: kLsGold), const SizedBox(width: 10), GsSectionTitle(t('lsRules'))]),
        ),
        row(const LsPlate('medal', color: kLsGold), t('lsRule1', {'n': lsStartPoints})),
        row(LsPlate('check', color: tk.okText(Theme.of(context).brightness)), t('lsRule2')),
        row(const LsPlate('crown', color: kLsGold), t('lsRule3', {'cap': cap})),
        row(GsIcon('shuttle', size: 16, color: tk.accent), t('lsRule4')),
      ]),
    );
  }
}
