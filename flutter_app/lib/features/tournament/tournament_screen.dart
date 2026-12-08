/// The tournament screen of one session: stepper Rotation / Pairs / Playoff / Winner (js tourRender, _tnSteps, _tnPanel).
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';

import 'controller.dart';
import 'engine.dart';
import 'hof.dart';
import 'hof_service.dart';
import 'share_card.dart';
import 'sheets.dart';
import 'store.dart';
import 'widgets.dart';
import '_contracts.dart';

/// Builds the controller of a session from the core providers (store behind the env guard, Hall of Fame service)
TnController buildTnController(WidgetRef ref, String sid) {
  final repos = ref.read(reposProvider);
  final gid = ref.read(currentGroupIdProvider) ?? '';
  final me = ref.read(currentUidProvider) ?? '';
  final store = FirestoreTournamentStore(repos);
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
      appBar: AppBar(
        backgroundColor: k.surface,
        title: ListenableBuilder(
          listenable: c,
          builder: (_, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('tourTitle'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            Text('${c.session['date'] ?? ''}${(c.session['courtName'] ?? '').toString().isNotEmpty ? ' · ${c.session['courtName']}' : ''}', style: TextStyle(color: k.textMuted, fontSize: 12)),
          ]),
        ),
        actions: [IconButton(tooltip: t('tourInfoBtn'), icon: const Icon(Icons.info_outline), onPressed: () => showTnInfo(context, c))],
      ),
      body: ListenableBuilder(listenable: c, builder: (ctx, _) => _body(ctx, k)),
    );
  }

  Widget _body(BuildContext context, AppTokens k) {
    if (!c.loaded) return Center(child: Text(flt('fl_tnNoSession'), style: TextStyle(color: k.textMuted)));
    final tt = c.T;
    final st = c.stage();
    final kids = <Widget>[];
    if (st != null) kids.add(_StageButton(st: st, onTap: _stage, showInfo: tt == null, onInfo: () => showTnInfo(context, c)));
    if (c.toast.isNotEmpty) kids.add(_Toast(c: c));
    if (tt == null) {
      if (c.anim != null) {
        kids.add(TnDrawCard(c: c));
      } else {
        kids.add(TnSection(title: t('tourHowTitle'), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [TnNote(t('tourHow1')), TnNote(t('tourHow2')), TnNote(t('tourHow3'))])));
      }
      return _list(kids);
    }
    final ph = tourPhase(tt), ng = tourNext(tt), played = tourAll(tt).where(tourDone).length;
    final now = c.viewNow, view = c.view;
    if (c.canRun && !tourComplete(tt) && c.anim == null) {
      kids.add(Padding(padding: const EdgeInsets.only(bottom: 10), child: TnBtn(t('tourCancelBtn'), icon: Icons.close, danger: true, onTap: c.askClear)));
    }
    kids.add(_Steps(c: c, now: now, view: view));
    final totals = tourTotals(tt);
    kids.add(Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(ph == 3 ? t('tourLineDone', {'k': played}) : t('tourProgress', {'k': played + 1, 'm': totals.min == totals.max ? '${totals.max}' : '${totals.min}–${totals.max}'}), style: TextStyle(color: k.textSecondary, fontSize: 13)),
        Text(t('tourPlayed', {'k': played}), style: TextStyle(color: k.textMuted, fontSize: 13)),
      ]),
    ));
    kids.add(ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(value: ph == 3 ? 1 : (played / totals.max).clamp(0, 1).toDouble(), minHeight: 6, backgroundColor: k.chipBg, color: k.accent),
    ));
    if (ph != 3) kids.add(_TimeLine(c: c));
    kids.add(const SizedBox(height: 10));
    kids.add(_HurtCard(c: c));
    if (view != now) {
      kids.add(Padding(padding: const EdgeInsets.only(bottom: 10), child: TnBtn(t('tourBackToNow', {'step': t(const ['tourStepRotL', 'tourStepPairsL', 'tourStepPlayoffL', 'tourStepWinnerL'][now])}), onTap: () => c.setTab(now))));
    }
    if (c.anim != null) kids.add(TnDrawCard(c: c));
    kids.addAll(_panel(context, tt, view, ng, ph));
    if (c.canRun && view == 3 && c.anim == null) kids.add(_Manage(c: c));
    return _list(kids);
  }

  Widget _list(List<Widget> kids) => ListView(controller: _scroll, padding: const EdgeInsets.fromLTRB(14, 12, 14, 40), children: kids);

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
          out.add(TnNote(_ruleTxt(tt)));
        case 'hint':
          if (c.canRun && !drawn) out.add(TnSection(title: t('tourOutRotTitle'), child: TnNote(t('tourOutRotHint'))));
        case 'rot':
          out.add(TnSection(
            title: t('tourRotTitle', {'a': 1, 'b': games.length}),
            child: Column(children: [for (var i = 0; i < games.length; i++) _game(tt, games[i], i + 1, ng)]),
          ));
        case 'fair':
          out.add(Padding(padding: const EdgeInsets.only(bottom: 12), child: TnBtn(t('tourFairBtn'), icon: Icons.balance, onTap: () => showTnFair(context, c))));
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
            inner.add(TnNote(t(tourFmt(tt) == 1 ? 'tourHow8' : (kind == 'final' ? 'tourHowFinal' : 'tourHow8b'))));
          } else {
            inner.add(TnNote(t('tourHowRR')));
            inner.add(TnPairTable(c: c, pairs: pairs));
          }
          for (var i = 0; i < po.length; i++) {
            inner.add(_game(tt, po[i], games.length + i + 1, ng, label: '${c.labText(po[i]['lab'])} · ${t('tourGame', {'k': games.length + i + 1})}'));
          }
          if (kind == 'bracket' && po.length == 2) inner.add(TnNote(t('tourAfterSemis')));
          out.add(TnSection(title: t('tourPlayoffGames', {'a': games.length + 1, 'b': tourTotals(tt).max}), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: inner)));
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

class _StageButton extends StatelessWidget {
  const _StageButton({required this.st, required this.onTap, required this.showInfo, required this.onInfo});
  final TnStage st;
  final VoidCallback onTap;
  final bool showInfo;
  final VoidCallback onInfo;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Expanded(child: TnBtn(st.label, primary: true, small: false, icon: st.act == 'winner' ? Icons.emoji_events : (st.act == 'start' || st.act == 'draw' ? Icons.casino_outlined : null), onTap: st.disabled ? null : onTap)),
          if (showInfo) IconButton(tooltip: t('tourInfoBtn'), icon: const Icon(Icons.info_outline), onPressed: onInfo),
        ]),
      );
}

class _Toast extends StatelessWidget {
  const _Toast({required this.c});
  final TnController c;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: k.accent.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: k.accent.withValues(alpha: 0.4))),
      child: Row(children: [
        Expanded(child: Text(c.toast, style: TextStyle(color: k.text, fontSize: 13))),
        if (c.canUndo && c.canRun) TnBtn(t('undo'), onTap: c.undo),
        IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.close, size: 16), onPressed: c.dismissToast),
      ]),
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps({required this.c, required this.now, required this.view});
  final TnController c;
  final int now;
  final int view;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    const labels = ['tourStepRotL', 'tourStepPairsL', 'tourStepPlayoffL', 'tourStepWinnerL'];
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(Gs.rLg), border: Border.all(color: k.border)),
      child: Row(children: [
        for (var i = 0; i < 4; i++) ...[
          Expanded(
            child: Semantics(
              button: true,
              enabled: i <= now,
              selected: i == view,
              child: InkWell(
                borderRadius: BorderRadius.circular(Gs.rMd),
                onTap: i > now ? null : () => c.setTab(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < now ? k.stSettled : (i == now ? k.primary : k.chipBg),
                        border: i == view ? Border.all(color: k.accent, width: 3) : null,
                      ),
                      child: i < now ? const Icon(Icons.check, size: 18, color: Colors.white) : Text('${i + 1}', style: TextStyle(color: i == now ? Colors.white : k.textDim, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(height: 4),
                    Text(t(labels[i]), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, fontWeight: i == view ? FontWeight.w800 : FontWeight.w500, color: i > now ? k.textDim : k.text)),
                  ]),
                ),
              ),
            ),
          ),
          if (i < 3) Container(width: 14, height: 2, color: i < now ? k.stSettled : k.border),
        ],
      ]),
    );
  }
}

class _TimeLine extends StatelessWidget {
  const _TimeLine({required this.c});
  final TnController c;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final pm = tourPerMatch(c.sess, c.realMatches), left = tourTimeLeft(c.T!, pm.per);
    final end = DateTime.now().add(Duration(minutes: left.maxMin));
    final hh = '${end.hour.toString().padLeft(2, '0')}:${end.minute.toString().padLeft(2, '0')}';
    final lt = left.minMin == left.maxMin ? tourFmtDur(left.maxMin) : '${tourFmtDur(left.minMin)}–${tourFmtDur(left.maxMin)}';
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(spacing: 12, children: [
        Text(t(pm.auto ? 'tourPerAuto' : 'tourPerEst', {'m': pm.per}), style: TextStyle(color: k.textMuted, fontSize: 12)),
        Text(t('tourTimeLeft', {'left': lt, 'end': hh}), style: TextStyle(color: k.textMuted, fontSize: 12)),
      ]),
    );
  }
}

class _HurtCard extends StatelessWidget {
  const _HurtCard({required this.c});
  final TnController c;
  @override
  Widget build(BuildContext context) {
    final t0 = c.T!, hs = ((t0['hurt'] as List?) ?? const []).cast<Map>();
    if (hs.isEmpty) return const SizedBox.shrink();
    final live = c.canRun && !tourComplete(t0);
    return TnSection(
      title: t('tourHurtTitle'),
      child: Column(children: [
        for (final x in hs)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [TnWho(c: c, uid: tourUid(t0, x['i'] as int)), hurtTag(c, x['i'] as int), if ('${x['note'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 6), child: Text('${x['note']}'))])),
              if (live) TnBtn(t('tourOutBack'), onTap: () => c.askBackIn(x['i'] as int)),
            ]),
          ),
      ]),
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
        for (final x in r)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Expanded(child: TnWho(c: c, uid: tourUid(t0, x['id'] as int), bold: true)),
              Text('${x['w']}–${x['l']} · ${((x['pf'] as int) - (x['pa'] as int)) > 0 ? '+' : ''}${(x['pf'] as int) - (x['pa'] as int)}', style: TextStyle(color: k.textMuted)),
            ]),
          ),
        TnNote(t(key)),
        if (c.canRun) TnBtn(c.drawBtn, primary: true, small: false, icon: Icons.casino_outlined, onTap: onDraw),
      ]),
    );
  }
}

class _Manage extends StatelessWidget {
  const _Manage({required this.c});
  final TnController c;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return TnSection(
      title: t('tourManage'),
      child: InkWell(
        onTap: c.askClear,
        borderRadius: BorderRadius.circular(Gs.rMd),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            Icon(Icons.delete_outline, color: k.red),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t('tourReset'), style: TextStyle(color: k.red, fontWeight: FontWeight.w800)), Text(t('tourManageSub'), style: TextStyle(color: k.textMuted, fontSize: 12))])),
          ]),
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
        items.add(_slot(k, Row(mainAxisSize: MainAxisSize.min, children: [TnWho(c: c, uid: u, size: 28)])));
      }
    } else if (c.T != null) {
      final p = tourPairs(c.T!);
      final order = tourShuffle([for (var i = 0; i < p.length; i++) i], seed);
      for (var i = 0; i < order.length; i++) {
        items.add(_slot(k, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t('tourPairN', {'n': i + 1}), style: TextStyle(color: k.textMuted, fontSize: 11)), Text(c.pairPlain((p[order[i]]['m'] as List).cast<int>()))])));
      }
    }
    return TnSection(
      title: t(kind == 'teams' ? 'tourDrawingTeams' : (c.randSemi ? 'tourDrawingSemi' : 'tourDrawingPairs')),
      child: Wrap(spacing: 8, runSpacing: 8, children: items),
    );
  }

  Widget _slot(AppTokens k, Widget child) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(color: k.chipBg, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: k.border)),
        child: child,
      );
}
