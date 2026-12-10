/// The tournament screen of one session: stepper Rotation / Pairs / Playoff / Winner (js tourRender, _tnSteps, _tnPanel).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';

import 'controller.dart';
import 'engine.dart';
import 'hof.dart';
import 'hof_service.dart';
import 'share_card.dart';
import 'sheets.dart';
import 'store.dart';
import 'tn_style.dart';
import 'widgets.dart';
import '_contracts.dart';

/// Builds the controller of a session from the core providers (store behind the env guard, Hall of Fame service)
TnController buildTnController(WidgetRef ref, String sid) {
  final gid = ref.read(currentGroupIdProvider) ?? '';
  final me = ref.read(currentUidProvider) ?? '';
  final store = ref.read(tournamentStoreProvider);
  SharedPreferences? prefs;
  try {
    prefs = ref.read(sharedPrefsProvider);
  } catch (_) {
    prefs = null;
  }
  return TnController(
    sid: sid,
    store: store,
    hof: HofService(store: store, gid: gid, me: me, local: prefs == null ? null : HofLocal(prefs)),
    live: ref.read(liveBridgeProvider),
  );
}

/// Same as [buildTnController] for a caller that holds the provider container (the live score walkover)
TnController buildTnControllerOf(ProviderContainer ref, String sid) {
  final gid = ref.read(currentGroupIdProvider) ?? '';
  final me = ref.read(currentUidProvider) ?? '';
  final store = ref.read(tournamentStoreProvider);
  SharedPreferences? prefs;
  try {
    prefs = ref.read(sharedPrefsProvider);
  } catch (_) {
    prefs = null;
  }
  return TnController(
    sid: sid,
    store: store,
    hof: HofService(store: store, gid: gid, me: me, local: prefs == null ? null : HofLocal(prefs)),
    live: ref.read(liveBridgeProvider),
  );
}

/// Feeds the providers' data into the controller (called from build, so no notification)
void syncTnController(WidgetRef ref, TnController c, String sid) {
  final gid = ref.watch(currentGroupIdProvider) ?? '';
  final s = ref.watch(sessionByIdProvider((gid: gid, id: sid)));
  final users = ref.watch(usersByIdProvider);
  final me = ref.watch(currentUidProvider);
  final canEdit = ref.watch(canProvider('editSession')) || ref.watch(canProvider('editBill'));
  c.setUsers(users, notify: false);
  c.groupName = ref.watch(currentGroupProvider)?.name ?? '';
  final matches = ref.watch(groupMatchesProvider(gid)).value ?? const <MatchDoc>[];
  c.realMatches = [
    for (final m in matches)
      <String, dynamic>{...m.raw, 'id': m.id, 'startAt': flexMillis(m.raw['startAt']), 'endAt': flexMillis(m.raw['endAt'])}
  ];
  final stored = ref.watch(hallOfFameProvider(gid)).value ?? const <HofDoc>[];
  c.hof.stored = [for (final h in stored) <String, dynamic>{...h.toMap(), 'sid': h.id}];
  if (s != null) {
    c.onSession({...s.toMap(), 'id': s.id}, canRun: canEdit || s.createdBy == me, notify: false);
  }
}

class TournamentScreen extends ConsumerStatefulWidget {
  const TournamentScreen({super.key, required this.sessionId, this.act});
  final String sessionId;

  /// From the session card: `start` asks the "start tournament?" question at once, `play` opens the score of the up-next game
  final String? act;

  @override
  ConsumerState<TournamentScreen> createState() => _TournamentScreenState();
}

class _TournamentScreenState extends ConsumerState<TournamentScreen> {
  late final TnController c = buildTnController(ref, widget.sessionId);
  final GlobalKey _curKey = GlobalKey();
  final GlobalKey _winKey = GlobalKey();
  final ScrollController _scroll = ScrollController();
  int _lastTick = 0;
  bool _acted = false;

  @override
  void initState() {
    super.initState();
    c.ask = (a) => showTnAsk(context, a);
    c.requestSub = (gi) => showTnSub(context, c, gi);
    c.requestFormat = (key) => showTnFormat(context, c, key);
    c.addListener(_maybeScroll);
  }

  @override
  void dispose() {
    c.removeListener(_maybeScroll);
    c.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _maybeScroll() {
    if (c.scrollTick == _lastTick) return;
    _lastTick = c.scrollTick;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _curKey.currentContext;
      if (ctx != null && ctx.mounted) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300), alignment: 0.3);
    });
  }

  void _runAct() {
    if (_acted || !c.loaded) return;
    _acted = true;
    if (widget.act == 'start' || widget.act == 'play' || widget.act == 'draw') {
      WidgetsBinding.instance.addPostFrameCallback((_) => _stage());
    }
  }

  Future<void> _stage() async {
    final r = await c.stageAct();
    if (r == 'winner') {
      final ctx = _winKey.currentContext;
      if (ctx != null && ctx.mounted) await Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300));
    }
  }

  @override
  Widget build(BuildContext context) {
    syncTnController(ref, c, widget.sessionId);
    c.reducedMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _runAct();
    final k = AppTokens.of(context);
    return Scaffold(
      backgroundColor: k.bg,
      body: Column(children: [
        ListenableBuilder(listenable: c, builder: (_, _) => _Top(c: c, onInfo: () => showTnInfo(context, c))),
        Expanded(child: ListenableBuilder(listenable: c, builder: (ctx, _) => _body(ctx, k))),
      ]),
    );
  }

  Widget _body(BuildContext context, AppTokens k) {
    if (!c.loaded) return Center(child: Text(flt('fl_tnNoSession'), style: TextStyle(color: k.textMuted)));
    final tt = c.T;
    final st = c.stage();
    final head = <Widget>[];
    if (st != null) head.add(_StageButton(st: st, onTap: _stage, showInfo: tt == null, onInfo: () => showTnInfo(context, c)));
    if (c.toast.isNotEmpty) head.add(_Toast(c: c));
    if (tt == null) {
      if (c.anim != null) {
        head.add(TnDrawCard(c: c));
      } else {
        head.add(TnSection(title: t('tourHowTitle'), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: tnGap([TnNote(t('tourHow1')), TnNote(t('tourHow2')), TnNote(t('tourHow3'))], 8))));
      }
      return _list(tnGap(head, 14));
    }
    final ph = tourPhase(tt), ng = tourNext(tt), played = tourAll(tt).where(tourDone).length;
    final now = c.viewNow, view = c.view;
    if (c.canRun && !tourComplete(tt) && c.anim == null) head.add(_CancelBtn(onTap: c.askClear));
    head.add(_Steps(c: c, now: now, view: view));
    final totals = tourTotals(tt);
    head.add(Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(ph == 3 ? t('tourLineDone', {'k': played}) : t('tourProgress', {'k': played + 1, 'm': totals.min == totals.max ? '${totals.max}' : '${totals.min}–${totals.max}'}), style: TextStyle(color: k.textMuted, fontSize: 13)),
      Text(t('tourPlayed', {'k': played}), style: TextStyle(color: k.textMuted, fontSize: 13)),
    ]));
    head.add(LinearProgressIndicator(
      value: ph == 3 ? 1 : (played / totals.max).clamp(0, 1).toDouble(),
      minHeight: 5,
      borderRadius: BorderRadius.circular(Gs.rPill),
      backgroundColor: k.border,
      color: k.primaryLight,
    ));
    if (ph != 3) head.add(_TimeLine(c: c));
    if (view != now) {
      head.add(TnBtn(t('tourBackToNow', {'step': t(const ['tourStepRotL', 'tourStepPairsL', 'tourStepPlayoffL', 'tourStepWinnerL'][now])}), small: false, minHeight: 40, onTap: () => c.setTab(now)));
    }
    if (c.anim != null) head.add(TnDrawCard(c: c));
    // the step's sections sit one under the other without a gap, as on the web
    final body = <Widget>[_HurtCard(c: c), ..._panel(context, tt, view, ng, ph)];
    if (c.canRun && view == 3 && c.anim == null) body.add(_Manage(c: c));
    return _list([...tnGap(head, 14), const SizedBox(height: 14), ...body]);
  }

  Widget _list(List<Widget> kids) => LayoutBuilder(builder: (ctx, box) {
        // css `.tn-wrap`: 560 wide, centred, 16 gutter
        final side = math.max(16.0, (box.maxWidth - 560) / 2);
        return ListView(controller: _scroll, padding: EdgeInsets.fromLTRB(side, 14, side, 40 + MediaQuery.paddingOf(ctx).bottom), children: kids);
      });

  Widget _game(J t0, J g, int idx, J? ng, {String? label}) {
    final cur = identical(g, ng);
    return KeyedSubtree(key: cur ? _curKey : null, child: TnGameCard(c: c, g: g, idx: idx, cur: cur, label: label));
  }

  List<Widget> _panel(BuildContext context, J tt, int view, J? ng, int ph) {
    final pairs = tourRotDone(tt) ? tourPairs(tt) : null;
    final out = <Widget>[];
    final games = tourGames(tt), po = (tt['po'] as List).cast<J>();
    final drawn = tt['drawn'] == true;
    final parts = tourTabParts(tt, view);
    for (final part in parts) {
      switch (part) {
        case 'rule':
          out.add(TnNote(_ruleTxt(tt), small: true));
        case 'hint':
          if (c.canRun && !drawn) out.add(TnSection(title: t('tourOutRotTitle'), child: TnNote(t('tourOutRotHint'))));
        case 'rot':
          out.add(TnSection(
            title: t('tourRotTitle', {'a': 1, 'b': games.length}),
            child: Column(children: tnGap([for (var i = 0; i < games.length; i++) _game(tt, games[i], i + 1, ng)], 8)),
          ));
        case 'fair':
          out.add(_FairBtn(onTap: () => showTnFair(context, c)));
        case 'stand':
          out.add(TnStandCard(c: c, ph: ph));
        case 'sum':
          if (c.anim == null) out.add(_Summary(c: c, onDraw: _stage));
        case 'pairs':
          if (pairs != null) out.add(TnPairCard(c: c, pairs: pairs));
        case 'drawsec':
          out.add(TnSection(title: t('tourPlayoffTitle'), child: TnNote(t('tourDrawHint', {'w': c.drawBtn}))));
        case 'bracket':
          out.add(TnBracket(c: c, ng: ng));
        case 'winner':
          out.add(KeyedSubtree(key: _winKey, child: TnPodium(c: c, onShare: () => showTournamentShare(context, ref, c))));
        case 'po':
          if (!drawn || pairs == null) break;
          final kind = tourKind(tt);
          final inner = <Widget>[];
          if (kind != 'rr') {
            inner.add(TnHow(t(tourFmt(tt) == 1 ? 'tourHow8' : (kind == 'final' ? 'tourHowFinal' : 'tourHow8b'))));
          } else {
            inner.add(TnHow(t('tourHowRR')));
            inner.add(TnPairTable(c: c, pairs: pairs));
          }
          for (var i = 0; i < po.length; i++) {
            inner.add(_game(tt, po[i], games.length + i + 1, ng, label: '${c.labText(po[i]['lab'])} · ${t('tourGame', {'k': games.length + i + 1})}'));
          }
          if (kind == 'bracket' && po.length == 2) inner.add(TnNote(t('tourAfterSemis'), small: true));
          out.add(TnSection(title: t('tourPlayoffGames', {'a': games.length + 1, 'b': tourTotals(tt).max}), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: tnGap(inner, 8))));
      }
    }
    return out;
  }

  String _ruleTxt(J tt) {
    final n = (tt['n'] as num).toInt();
    if (tourFmt(tt) == 1) return t(n == 8 ? 'tourRule8' : 'tourRule6');
    final e = tourEstimate(n), kind = e['kind'] as String;
    return t('tourRuleF2', {
      'n': n, 'g': e['mix'], 'k': e['k'], 'r': e['rest'],
      'po': t(kind == 'final' ? 'tourPoShort4' : (kind == 'rr' ? 'tourPoShort6' : 'tourPoShort8')),
      'games': e['minGames'] == e['maxGames'] ? '${e['maxGames']}' : '${e['minGames']}–${e['maxGames']}',
    });
  }
}

/// Which sections each step tab shows (js tourTabParts)
List<String> tourTabParts(J tt, int view) {
  final drawn = tt['drawn'] == true;
  if (view == 0) return ['rule', 'hint', 'rot', 'fair', 'stand'];
  if (view == 1) return [if (!drawn) 'sum', 'stand', 'pairs', if (!drawn) 'drawsec'];
  if (view == 2) return ['bracket', 'po'];
  return ['winner', 'bracket'];
}


/// css `.tn-top`: sticky bar on the page colour with a bottom rule: back, title + date line, info
class _Top extends StatelessWidget {
  const _Top({required this.c, required this.onInfo});
  final TnController c;
  final VoidCallback onInfo;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final court = '${c.session['courtName'] ?? ''}';
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(14, 10 + MediaQuery.paddingOf(context).top, 14, 10),
      decoration: BoxDecoration(color: k.bg, border: Border(bottom: BorderSide(color: k.border, width: Gs.bw))),
      child: Row(children: [
        TnSquareBtn(label: t('close'), onTap: () => Navigator.maybePop(context), child: GsIcon('back', size: 20, color: k.text)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(t('tourTitle'), style: TextStyle(color: k.text, fontSize: 17, fontWeight: FontWeight.w700)),
            Text('${tnFmtDate('${c.session['date'] ?? ''}')}${court.isNotEmpty ? ' · $court' : ''}', style: TextStyle(color: k.textMuted, fontSize: 12)),
          ]),
        ),
        TnSquareBtn(label: t('tourInfoBtn'), onTap: onInfo, child: GsIcon('info', size: 22, color: k.primaryLight)),
      ]),
    );
  }
}

/// The one big button of the stage (js tourStageBtn): gradient, dice or trophy tile before the label
class _StageButton extends StatelessWidget {
  const _StageButton({required this.st, required this.onTap, required this.showInfo, required this.onInfo});
  final TnStage st;
  final VoidCallback onTap;
  final bool showInfo;
  final VoidCallback onInfo;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final Widget? lead = st.act == 'winner'
        ? const TnTrophyTile()
        : (st.act == 'start' || st.act == 'draw' ? const TnDiceIcon() : null);
    final btn = TnBtn(st.label, primary: true, small: false, leading: lead, onTap: st.disabled ? null : onTap);
    if (!showInfo) return btn;
    return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(child: btn),
      const SizedBox(width: 8),
      GsPressable(
        onTap: onInfo,
        semanticLabel: t('tourInfoBtn'),
        child: Tooltip(
          message: t('tourInfoBtn'),
          child: Container(
            width: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: k.border, width: Gs.bw)),
            child: GsIcon('info', size: 22, color: k.primaryLight),
          ),
        ),
      ),
    ]));
  }
}

/// css `.tn-cancel`: dashed red outline, red circle with a cross
class _CancelBtn extends StatelessWidget {
  const _CancelBtn({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return GsPressable(
      onTap: onTap,
      semanticLabel: t('tourCancelBtn'),
      child: GsDashedBox(
        color: k.red,
        radius: Gs.rMd,
        width: 1.5,
        dash: 4,
        gap: 3,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          alignment: Alignment.center,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 16, height: 16, alignment: Alignment.center, decoration: BoxDecoration(color: k.red, shape: BoxShape.circle), child: const GsIcon('close', size: 10, color: Colors.white)),
            const SizedBox(width: 6),
            Flexible(child: Text(t('tourCancelBtn'), textAlign: TextAlign.center, style: TextStyle(color: k.red, fontSize: 13, fontWeight: FontWeight.w700))),
          ]),
        ),
      ),
    );
  }
}

/// css `.tn-toast`
class _Toast extends StatelessWidget {
  const _Toast({required this.c});
  final TnController c;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final txt = Theme.of(context).brightness == Brightness.dark ? k.accent : k.accentText(Brightness.light);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: k.accent.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(Gs.rMd)),
      child: Row(children: [
        Expanded(child: Text(c.toast, style: TextStyle(color: txt, fontSize: 13, fontWeight: FontWeight.w700))),
        if (c.canUndo && c.canRun) Padding(padding: const EdgeInsets.only(left: 8), child: TnBtn(t('undo'), minHeight: 32, onTap: c.undo)),
        GsPressable(onTap: c.dismissToast, semanticLabel: t('close'), child: Padding(padding: const EdgeInsets.only(left: 8), child: GsIcon('close', size: 16, color: txt))),
      ]),
    );
  }
}

/// css `.tn-steps` (v245): four circles joined by lines. Done = tick on primary, current = yellow ring (orange on light),
/// later = dashed and locked, the open tab = accent halo; the trophy badge sits on the last one.
class _Steps extends StatelessWidget {
  const _Steps({required this.c, required this.now, required this.view});
  final TnController c;
  final int now;
  final int view;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final cur = dark ? TnColors.stepNowDark : TnColors.stepNowLight;
    const labels = ['tourStepRotL', 'tourStepPairsL', 'tourStepPlayoffL', 'tourStepWinnerL'];
    return LayoutBuilder(builder: (context, box) {
      final tnc = MediaQuery.sizeOf(context).width <= 380 ? 34.0 : 38.0;
      final cell = (box.maxWidth - 12) / 4; // 6px padding each side
      return Container(
        padding: const EdgeInsets.fromLTRB(6, 16, 6, 10),
        decoration: BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(20), border: Border.all(color: k.border, width: 1.5), boxShadow: k.cardShadow),
        child: Stack(children: [
          // the line runs only between circles: edge of the previous one + 6 to the edge of this one - 6
          for (var i = 1; i < 4; i++)
            Positioned(
              top: tnc / 2 - 1.5,
              left: (i - 1) * cell + cell / 2 + tnc / 2 + 6,
              width: cell - tnc - 12,
              height: 3,
              child: DecoratedBox(decoration: BoxDecoration(color: i <= now ? k.primary : k.border, borderRadius: BorderRadius.circular(2))),
            ),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < 4; i++)
              Expanded(
                child: Semantics(
                  button: true,
                  enabled: i <= now,
                  selected: i == view,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: i > now ? null : () => c.setTab(i),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(2, 0, 2, 4),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        _Circle(n: i + 1, size: tnc, done: i < now, current: i == now, locked: i > now, open: i == view, ring: cur, badge: i == 3),
                        const SizedBox(height: 8),
                        Text(t(labels[i]), textAlign: TextAlign.center, style: TextStyle(fontSize: tnc < 38 ? 11 : 12, fontWeight: i == now ? FontWeight.w800 : FontWeight.w600, color: i > now ? k.textMuted : k.text)),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        ]),
      );
    });
  }
}

class _Circle extends StatelessWidget {
  const _Circle({required this.n, required this.size, required this.done, required this.current, required this.locked, required this.open, required this.ring, required this.badge});
  final int n;
  final double size;
  final bool done, current, locked, open, badge;
  final Color ring;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final Widget face;
    if (done) {
      face = Container(width: size, height: size, alignment: Alignment.center, decoration: BoxDecoration(color: k.primary, shape: BoxShape.circle, border: Border.all(color: k.primary, width: 2.5)), child: TnTick(size: size * 0.5));
    } else if (locked) {
      face = GsDashedBox(color: k.textMuted, circle: true, width: 2, dash: 4, gap: 3, fill: k.card, child: SizedBox(width: size, height: size, child: Center(child: Text('$n', style: _num(k.textMuted)))));
    } else {
      face = Container(width: size, height: size, alignment: Alignment.center, decoration: BoxDecoration(color: k.card, shape: BoxShape.circle, border: Border.all(color: ring, width: 3)), child: Text('$n', style: _num(ring)));
    }
    return SizedBox(
      width: size,
      height: size,
      child: Stack(clipBehavior: Clip.none, children: [
        DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: open ? [BoxShadow(color: k.accent.withValues(alpha: 0.35), spreadRadius: 3)] : null), child: face),
        if (badge)
          Positioned(
            top: -9,
            right: -11,
            child: Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: TnColors.badge, shape: BoxShape.circle, border: Border.all(color: k.card, width: 2)),
              child: const GsIcon('trophy', size: 12, color: Colors.white),
            ),
          ),
      ]),
    );
  }

  TextStyle _num(Color c) => TextStyle(color: c, fontSize: size < 38 ? 15 : 17, fontWeight: FontWeight.w800);
}

class _TimeLine extends StatelessWidget {
  const _TimeLine({required this.c});
  final TnController c;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final pm = tourPerMatch(c.sess, c.realMatches), left = tourTimeLeft(c.T!, pm.per);
    final end = tnNow().add(Duration(minutes: left.maxMin));
    final hh = '${end.hour.toString().padLeft(2, '0')}:${end.minute.toString().padLeft(2, '0')}';
    final lt = left.minMin == left.maxMin ? tourFmtDur(left.maxMin) : '${tourFmtDur(left.minMin)}–${tourFmtDur(left.maxMin)}';
    final st = TextStyle(color: k.textMuted, fontSize: 12, fontFeatures: const [FontFeature.tabularFigures()]);
    return Wrap(spacing: 12, runSpacing: 4, children: [
      Text(t(pm.auto ? 'tourPerAuto' : 'tourPerEst', {'m': pm.per}), style: st),
      Text(t('tourTimeLeft', {'left': lt, 'end': hh}), style: st),
    ]);
  }
}

class _HurtCard extends StatelessWidget {
  const _HurtCard({required this.c});
  final TnController c;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final t0 = c.T!, hs = ((t0['hurt'] as List?) ?? const []).cast<Map>();
    if (hs.isEmpty) return const SizedBox.shrink();
    final live = c.canRun && !tourComplete(t0);
    return TnSection(
      title: t('tourHurtTitle'),
      child: Column(children: tnGap([
        for (final x in hs)
          Row(children: [
            Expanded(
              child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                TnWho(c: c, uid: tourUid(t0, x['i'] as int)),
                hurtTag(c, x['i'] as int),
                if ('${x['note'] ?? ''}'.isNotEmpty) Text('${x['note']}', style: TextStyle(color: k.textMuted, fontSize: 12)),
              ]),
            ),
            if (live) TnBtn(t('tourOutBack'), onTap: () => c.askBackIn(x['i'] as int)),
          ]),
      ], 8)),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.c, required this.onDraw});
  final TnController c;
  final VoidCallback onDraw;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final t0 = c.T!, r = tourStats(t0).take(3).toList();
    final key = tourFmt(t0) == 1 ? ((t0['n'] as num) == 8 ? 'tourSumNext8' : 'tourSumNext6') : (tourKind(t0) == 'final' ? 'tourSumNext4' : (tourKind(t0) == 'rr' ? 'tourSumNext6' : 'tourSumNext8b'));
    return TnSection(
      title: t('tourSumTitle', {'g': tourGames(t0).length}),
      accent: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ...tnGap([
          for (final x in r)
            Row(children: [
              Expanded(child: TnWho(c: c, uid: tourUid(t0, x['id'] as int), bold: true)),
              Text('${x['w']}–${x['l']} · ${((x['pf'] as int) - (x['pa'] as int)) > 0 ? '+' : ''}${(x['pf'] as int) - (x['pa'] as int)}', style: TextStyle(color: k.textMuted, fontSize: 13, fontFeatures: const [FontFeature.tabularFigures()])),
            ]),
        ], 6),
        const SizedBox(height: 8),
        TnNote(t(key)),
        if (c.canRun) ...[
          const SizedBox(height: 10),
          TnBtn(c.drawBtn, primary: true, small: false, leading: const TnDiceIcon(), onTap: onDraw),
        ],
      ]),
    );
  }
}

/// css `.tn-mrow`: red outline row with a red circle and the reset text
class _Manage extends StatelessWidget {
  const _Manage({required this.c});
  final TnController c;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final b = Theme.of(context).brightness;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: TnSection(
        title: t('tourManage'),
        child: GsPressable(
          onTap: c.askClear,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: k.red, width: Gs.bw)),
            child: Row(children: [
              Container(width: 36, height: 36, alignment: Alignment.center, decoration: BoxDecoration(color: k.red.withValues(alpha: 0.16), shape: BoxShape.circle), child: GsIcon('trash', size: 20, color: k.dangerText(b))),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('tourReset'), style: TextStyle(color: k.dangerText(b), fontSize: 15, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(t('tourManageSub'), style: TextStyle(color: k.textMuted, fontSize: 12.5)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The shuffle while the draw runs: names change every 110 ms for about 1.5 s (js _tnDrawCard)
class TnDrawCard extends StatefulWidget {
  const TnDrawCard({super.key, required this.c});
  final TnController c;
  @override
  State<TnDrawCard> createState() => _TnDrawCardState();
}

class _TnDrawCardState extends State<TnDrawCard> {
  Timer? _timer;
  int _tick = 0;
  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 110), (_) => setState(() => _tick++));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c, k = AppTokens.of(context);
    final kind = c.anim ?? 'teams';
    final seed = seeded(_tick * 7919 + 13);
    final items = <Widget>[];
    if (kind == 'teams') {
      for (final u in tourShuffle(c.players, seed)) {
        items.add(_slot(k, TnWho(c: c, uid: u, size: 28)));
      }
    } else if (c.T != null) {
      final p = tourPairs(c.T!);
      final order = tourShuffle([for (var i = 0; i < p.length; i++) i], seed);
      for (var i = 0; i < order.length; i++) {
        items.add(_slot(k, Column(mainAxisSize: MainAxisSize.min, children: [
          Text(t('tourPairN', {'n': i + 1}), style: TextStyle(color: k.textMuted, fontSize: 11, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(c.pairPlain((p[order[i]]['m'] as List).cast<int>()), textAlign: TextAlign.center, style: TextStyle(color: k.text, fontSize: 13, fontWeight: FontWeight.w700)),
        ])));
      }
    }
    return TnSection(
      title: t(kind == 'teams' ? 'tourDrawingTeams' : (c.randSemi ? 'tourDrawingSemi' : 'tourDrawingPairs')),
      child: Wrap(spacing: 8, runSpacing: 8, children: items),
    );
  }

  /// css `.tn-slot`: 2px dashed primary-light, r14, centred
  Widget _slot(AppTokens k, Widget child) => ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 120, minHeight: 70),
        child: GsDashedBox(color: k.primaryLight, radius: Gs.rMenu, width: 2, dash: 5, gap: 3, child: Padding(padding: const EdgeInsets.all(10), child: Center(widthFactor: 1, child: child))),
      );
}

/// css `.tn-fair`: full-width row, 48 high, r14, info icon, label, chevron
class _FairBtn extends StatelessWidget {
  const _FairBtn({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return GsPressable(
      onTap: onTap,
      semanticLabel: t('tourFairBtn'),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(Gs.rMenu), border: Border.all(color: k.border, width: Gs.bw)),
        child: Row(children: [
          GsIcon('info', size: 24, color: k.primaryLight),
          const SizedBox(width: 10),
          Expanded(child: Text(t('tourFairBtn'), style: TextStyle(color: k.text, fontSize: 14, fontWeight: FontWeight.w600))),
          GsIcon('chevron', size: 20, color: k.textMuted),
        ]),
      ),
    );
  }
}
