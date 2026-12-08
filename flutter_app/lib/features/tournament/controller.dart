/// The state and the flows of one session's tournament screen: a port of the screen half of js/tournament.js.
/// The engine (engine.dart) is pure; this class holds a working copy of `sessions/{sid}.tourney`, edits it with the
/// engine, asks before anything destructive, and saves through [TournamentStore] (guarded).
library;

import 'package:flutter/foundation.dart';
import 'package:godsmash/core/core.dart';

import '_contracts.dart';
import 'engine.dart';
import 'hof.dart';
import 'hof_service.dart';
import 'store.dart';

/// A yes / no question (js askConfirm). kind: ask | warn | danger
class TnAsk {
  const TnAsk({required this.title, this.body, this.detail, this.kind = 'ask', required this.yes, required this.no});
  final String title;
  final String? body;
  final String? detail;
  final String kind;
  final String yes;
  final String no;
}

typedef AskFn = Future<bool> Function(TnAsk ask);

/// What the main button says and does (js tourStage)
class TnStage {
  const TnStage({required this.act, required this.label, this.disabled = false});
  final String act; // start | draw | play | winner | view | ''
  final String label;
  final bool disabled;
}

class _Undo {
  _Undo(this.snap, {this.clear = false});
  final J snap;
  final bool clear;
  Future<J?>? hofP;
}

/// The score being typed
class TnEdit {
  TnEdit({required this.gi, required this.lab, required this.sa, required this.sb});
  int gi;
  final String lab;
  int sa;
  int sb;
  String err = '';
}

/// The "mark pair out" panel
class TnOut {
  TnOut(this.p);
  final int p;
  String why = 'injury';
  String note = '';
}

class TnController extends ChangeNotifier {
  TnController({required this.sid, required this.store, required this.hof, this.live = const NoLiveBridge()});

  final String sid;
  final TournamentStore store;
  final HofService hof;
  final LiveBridge live;
  AskFn? ask;

  /// Set by the screen: open the Change player sheet for game gi / the series format sheet
  void Function(int gi)? requestSub;
  void Function(String key)? requestFormat;

  Map<String, dynamic> session = {};
  bool canRun = false;
  bool loaded = false;
  Map<String, UserDoc> users = {};
  List<J> realMatches = const [];
  String groupName = '';

  J? T;
  TnEdit? edit;
  int? tab;
  TnOut? out;
  String toast = '';
  bool busy = false;
  String? anim;
  _Undo? _undo;
  int scrollTick = 0;
  bool reducedMotion = false;

  bool get canUndo => _undo != null;

  // ------------------------------------------------------------------ inputs from the providers

  /// A new session document arrived. Do not wipe what someone is typing; do not replace the tournament while saving.
  void onSession(Map<String, dynamic> raw, {required bool canRun, bool notify = true}) {
    session = raw;
    this.canRun = canRun;
    loaded = true;
    if (!(anim != null || busy)) {
      final t = tourOf(raw);
      T = t == null ? null : tourClone(t);
      final e = edit;
      if (e != null) {
        if (T == null) {
          edit = null;
        } else {
          e.gi = tourResolveGi(T, e.gi, e.lab);
          if (e.gi >= tourAll(T!).length) edit = null;
        }
      }
    }
    if (notify) notifyListeners();
  }

  void setUsers(Map<String, UserDoc> u, {bool notify = true}) {
    users = u;
    if (notify) notifyListeners();
  }

  // ------------------------------------------------------------------ names

  String nameOf(String uid) {
    final u = users[uid];
    if (u == null) return uid;
    if (u.displayName.isNotEmpty) return u.displayName;
    final f = '${u.firstName} ${u.lastName}'.trim();
    return f.isNotEmpty ? f : (u.email.contains('@') ? u.email.split('@').first : uid);
  }

  String plain(int i, [Object? g]) => nameOf(tourUid(T!, i, g));
  NameOf get posName => (i) => plain(i);
  String pairPlain(List<int>? m) => m == null || m.isEmpty ? t('tourNobody') : '${plain(m[0])} + ${plain(m[1])}';
  List<String> get players => [for (final p in (session['players'] as List?) ?? const []) '$p'];
  J get sess => {...session, 'id': sid, 'tourney': T};

  // ------------------------------------------------------------------ labels

  bool get randSemi => T != null && tourFmt(T!) == 1 && _n(T!['n']) == 8;
  String get drawWord => t(randSemi ? 'tourWordSemi' : 'tourWordPairs');
  String get drawBtn => t(randSemi ? 'tourBtnSemi' : (T != null && tourFmt(T!) == 2 ? 'tourBtnMake' : 'tourBtnPairs'));

  String labText(Object? lab) {
    final l = '$lab';
    if (l == 'rot') return t('tourBadgeRot');
    if (l.isEmpty) return '';
    final c = l[0], n = l.substring(1);
    if (c == 'S') return t('tourSemi', {'n': n});
    if (c == 'R') return t('tourRound', {'n': n});
    if (c == 'F') return t('tourFinalG', {'n': n});
    return n.isNotEmpty ? t('tourThirdG', {'n': n}) : t('tourThirdPlace');
  }

  /// What the main button says and does for this session now
  TnStage? stage() {
    final n = players.length;
    if (anim != null) return TnStage(act: '', label: t('tourDrawing'), disabled: true);
    final tt = T;
    if (tt == null) {
      if (!canRun) return null;
      if (!tourSizeOk(n)) return TnStage(act: '', label: t(n < tourMinN ? 'tourNeedMin' : 'tourNeedMax', {'n': n}), disabled: true);
      return TnStage(act: 'start', label: t('tourBtnStart', {'n': n, 'est': tourEstimateText(tourEstimate(n))}));
    }
    if (tourComplete(tt)) return TnStage(act: 'winner', label: t('tourBtnWinner'));
    if (!canRun) return TnStage(act: 'view', label: t('tourBtnView'));
    if (tourRotDone(tt) && tt['drawn'] != true) return TnStage(act: 'draw', label: drawBtn);
    final g = tourNext(tt);
    if (g == null) return TnStage(act: 'view', label: t('tourBtnView'));
    if (g['ph'] == 'rot') return TnStage(act: 'play', label: t('tourBtnPlay', {'k': tourGames(tt).where(tourDone).length + 1, 'g': tourGames(tt).length}));
    return TnStage(act: 'play', label: t('tourBtnPlayLab', {'label': labText(g['lab'])}));
  }

  /// The one-line state on the session card
  String line() {
    final tt = T;
    if (tt == null) return t('tourLineNone');
    final ph = tourPhase(tt), played = tourAll(tt).where(tourDone).length;
    if (ph == 3) return t('tourLineDone', {'k': played});
    if (!tourRotDone(tt)) return t('tourLineRot', {'k': tourGames(tt).where(tourDone).length, 'g': tourGames(tt).length});
    if (tt['drawn'] != true) return t('tourLineWait', {'w': drawWord});
    return t('tourLinePlay', {'k': (tt['po'] as List).cast<J>().where(tourDone).length});
  }

  /// 0 rotation, 1 pairs, 2 playoff, 3 winner: the step going on now
  int get viewNow {
    final ph = tourPhase(T!);
    return ph == 1 && T!['drawn'] == true ? 2 : ph;
  }

  int get view {
    final now = viewNow;
    return tab == null || tab! > now ? now : tab!;
  }

  void setTab(int k) {
    final tt = T;
    if (tt == null || k > viewNow) return;
    tab = k == viewNow ? null : k;
    edit = null;
    out = null;
    notifyListeners();
  }

  // ------------------------------------------------------------------ saving

  void _say(String msg) => toast = msg;

  Future<void> _put() async {
    _undo = null;
    busy = true;
    notifyListeners();
    try {
      await store.saveTourney(sid, T!);
      busy = false;
      final tt = T;
      if (tt != null && tourOf({'tourney': tt}) != null && tourComplete(tt)) await hof.save(sess, nameOf);
    } catch (e) {
      busy = false;
      _say(e is TournamentWriteRefused ? flt('fl_tnReadOnly') : t('tourSaveFail'));
      final t0 = tourOf(session);
      T = t0 == null ? null : tourClone(t0);
    }
    notifyListeners();
  }

  void _scroll() {
    scrollTick++;
  }

  Future<bool> _ask(TnAsk a) async => ask == null ? true : await ask!(a);

  // ------------------------------------------------------------------ start and draw

  Future<void> askStart() async {
    final n = players.length;
    if (!tourSizeOk(n)) return;
    final e = tourEstimate(n), booked = tourBookedMin(session), over = booked > 0 && (e['maxMin'] as int) > booked;
    final yes = await _ask(TnAsk(
      title: t('tourStartTitle'),
      body: t('tourStartBody', {'g': e['mix'], 'n': n, 'k': e['k'], 'est': tourEstimateText(e)}),
      detail: over ? t('tourStartLong', {'est': tourFmtDur(e['maxMin'] as num, true), 'booked': tourFmtDur(booked)}) : null,
      kind: over ? 'warn' : 'ask',
      yes: t('tourStartYes'),
      no: t('cancel'),
    ));
    if (!yes || T != null) return;
    await startDraw('teams');
  }

  /// The shuffle on screen, then the real draw is made and saved
  Future<void> startDraw(String kind) async {
    if (anim != null || busy) return;
    toast = '';
    edit = null;
    anim = kind;
    notifyListeners();
    if (!reducedMotion) await Future<void>.delayed(const Duration(milliseconds: 1540));
    anim = null;
    if (kind == 'teams') {
      final ps = players;
      if (T != null || !tourSizeOk(ps.length)) {
        notifyListeners();
        return;
      }
      T = tourNew(ps);
      _say(t('tourTeamsDrawn', {'g': tourGames(T!).length}));
    } else {
      if (T == null || !tourDraw(T!)) {
        notifyListeners();
        return;
      }
      _say(t(randSemi ? 'tourSemiDrawn' : 'tourPairsDrawn'));
    }
    tab = null;
    _scroll();
    await _put();
  }

  /// The main button (js _tnStageAct). Returns 'winner' when the screen should scroll to the podium.
  Future<String?> stageAct() async {
    final st = stage();
    if (st == null || st.disabled) return null;
    final tt = T;
    switch (st.act) {
      case 'start':
        await askStart();
      case 'draw':
        await startDraw('draw');
      case 'play':
        final g = tt == null ? null : tourNext(tt);
        if (g != null) {
          edit = TnEdit(gi: tourAll(tt!).indexWhere((x) => identical(x, g)), lab: '${g['lab'] ?? ''}', sa: 21, sb: 15);
          toast = '';
          _scroll();
          notifyListeners();
        }
      case 'winner':
        return 'winner';
      default:
        notifyListeners();
    }
    return null;
  }

  // ------------------------------------------------------------------ scores

  void openEdit(int gi) {
    final tt = T;
    if (tt == null) return;
    final all = tourAll(tt);
    if (gi < 0 || gi >= all.length) return;
    final g = all[gi];
    toast = '';
    edit = TnEdit(gi: gi, lab: '${g['lab'] ?? ''}', sa: tourDone(g) ? _n(g['sa']) : 21, sb: tourDone(g) ? _n(g['sb']) : 15);
    notifyListeners();
  }

  void adjust(String side, int d) {
    final e = edit;
    if (e == null) return;
    if (side == 'a') {
      e.sa = (e.sa + d).clamp(0, tourMaxScore);
    } else {
      e.sb = (e.sb + d).clamp(0, tourMaxScore);
    }
    e.err = '';
    notifyListeners();
  }

  void setScore(String side, int v) {
    final e = edit;
    if (e == null) return;
    if (side == 'a') {
      e.sa = v.clamp(0, tourMaxScore);
    } else {
      e.sb = v.clamp(0, tourMaxScore);
    }
    e.err = '';
    notifyListeners();
  }

  void cancelEdit() {
    edit = null;
    notifyListeners();
  }

  Future<void> saveScore() async {
    final e = edit, t0 = T;
    if (e == null || t0 == null) return;
    e.gi = tourResolveGi(t0, e.gi, e.lab);
    final all = tourAll(t0);
    if (e.gi < 0 || e.gi >= all.length) {
      edit = null;
      notifyListeners();
      return;
    }
    final g = all[e.gi];
    if (!tourScoreOk(e.sa, e.sb)) {
      e.err = t('tourNoDraw');
      notifyListeners();
      return;
    }
    final imp = tourImpact(t0, g, e.sa, e.sb);
    if (imp != null) {
      final String body = imp['kind'] == 'pairs'
          ? t('tourWarnPairs', {'pairs': [for (final m in imp['pairs'] as List) '${plain((m as List)[0])} + ${plain(m[1])}'].join(', '), 'k': imp['played']})
          : t(imp['kind'] == 'semi' ? 'tourWarnSemi' : (imp['kind'] == 'third' ? 'tourWarnThird' : 'tourWarnFinal'));
      if (!await _ask(TnAsk(title: t('tourCorrect'), body: body, kind: 'warn', yes: t('tourYesChange'), no: t('tourKeep')))) return;
    }
    final t2 = T;
    if (t2 == null) return;
    final all2 = tourAll(t2), gi2 = tourResolveGi(t2, e.gi, e.lab);
    if (gi2 < 0 || gi2 >= all2.length) {
      edit = null;
      notifyListeners();
      return;
    }
    final res = tourApply(t2, all2[gi2], e.sa, e.sb);
    var msg = res['fixed'] == true ? t('tourScoreFixed') : t('tourScoreSaved');
    if (res['pairsChanged'] == true) msg += ' ${t('tourPairsChanged', {'w': drawWord})}';
    if (res['semiReset'] == true) msg += ' ${t('tourSemiReset')}';
    edit = null;
    toast = msg;
    tab = null;
    _scroll();
    await _put();
  }

  // ------------------------------------------------------------------ live score bridge

  /// Count the game on the live score screen (P3); the result comes back through [fromLive]
  Future<void> startLive(int gi) async {
    final tt = T;
    if (tt == null) return;
    final all = tourAll(tt);
    if (gi < 0 || gi >= all.length) return;
    final g = all[gi];
    if (tourDone(g) || g['wo'] == true || g['v'] == true) return;
    if (!live.available) {
      toast = flt('fl_tnLiveSoon');
      notifyListeners();
      return;
    }
    final on = tourOn(g);
    final req = LiveRequest(
      sid: sid,
      gi: gi,
      lab: '${g['lab'] ?? ''}',
      a: [for (final p in on.a) tourUid(tt, p, gi)],
      b: [for (final p in on.b) tourUid(tt, p, gi)],
    );
    final res = await live.startLive(req);
    if (res != null) await fromLive(req.toTour(subs: res.subs), res);
  }

  /// The live score saved a game that was started from the tournament: put its score on that game
  Future<void> fromLive(J tour, TourLiveResult r) async {
    final tt = T;
    if (tt == null) return;
    final win = r.startAt != null && r.endAt != null ? <String, dynamic>{'startAt': r.startAt, 'endAt': r.endAt} : null;
    final ok = tourLiveApply(tt, tour, r.sa, r.sb, r.a, r.b, posName, win);
    if (ok) {
      _say(t('tourLiveSaved'));
      _scroll();
      await _put();
    } else {
      _say(t('tourLiveMismatch'));
      notifyListeners();
    }
  }

  // ------------------------------------------------------------------ a pair out

  void outOpen(int p) {
    final tt = T;
    if (tt == null || tt['drawn'] != true || tourComplete(tt)) return;
    edit = null;
    out = TnOut(p);
    notifyListeners();
  }

  void outWhy(String w) {
    out?.why = w;
    notifyListeners();
  }

  void outCancel() {
    out = null;
    notifyListeners();
  }

  Future<void> saveOut() async {
    final tt = T, o = out;
    if (tt == null || o == null || tt['drawn'] != true) return;
    final pairs = tourPairs(tt);
    if (o.p >= pairs.length || tourOutOf(tt, o.p) != null) {
      out = null;
      notifyListeners();
      return;
    }
    final name = pairPlain((pairs[o.p]['m'] as List).cast<int>());
    if (!await _ask(TnAsk(title: t('tourOutTitle'), body: t('tourOutBody', {'pair': name}), kind: 'warn', yes: t('tourOutYes'), no: t('cancel')))) return;
    final t2 = T;
    if (t2 == null || !tourMarkOut(t2, o.p, o.why, o.note)) {
      out = null;
      notifyListeners();
      return;
    }
    out = null;
    _say(t('tourOutDone', {'pair': name}));
    await _put();
  }

  Future<void> askUndoOut(int p) async {
    final tt = T;
    if (tt == null || tourOutOf(tt, p) == null) return;
    final k = tourUndoImpact(tt, p), name = pairPlain((tourPairs(tt)[p]['m'] as List).cast<int>());
    final body = t('tourOutUndoBody', {'pair': name}) + (k > 0 ? ' ${t('tourOutUndoLoses', {'k': k})}' : '');
    if (!await _ask(TnAsk(title: t('tourOutUndoTitle'), body: body, kind: 'warn', yes: t('tourOutUndoYes'), no: t('cancel')))) return;
    final t2 = T;
    if (t2 == null || !tourUndoOut(t2, p)) {
      notifyListeners();
      return;
    }
    _say(t('tourOutBackDone', {'pair': name}));
    await _put();
  }

  // ------------------------------------------------------------------ stand-ins

  /// Texts of the yes / no before a stand-in (js _tnSubAsk) and the change itself
  Future<void> askSub(int gi, {required int from, required int to, required String why, required String note, required bool all}) async {
    final tt = T;
    if (tt == null) return;
    final games = tourAll(tt);
    if (gi < 0 || gi >= games.length || from < 0) return;
    final g = games[gi];
    final fromN = plain(from), whyT = t('tourWhy_$why');
    final left = all ? games.where((x) => !tourDone(x) && x['v'] != true && (tourOn(x).a.contains(from) || tourOn(x).b.contains(from) || identical(x, g))).length : 1;
    String title, body;
    if (to < 0) {
      title = t('tourSubAskWoT', {'from': fromN});
      body = t('tourSubAskWo', {'from': fromN, 'why': whyT});
    } else {
      final toN = plain(to);
      title = t('tourSubAsk', {'to': toN, 'from': fromN});
      body = all ? t('tourSubAskAll', {'to': toN, 'from': fromN, 'why': whyT, 'k': left}) : t('tourSubAskOne', {'to': toN, 'from': fromN});
    }
    if (!await _ask(TnAsk(title: title, body: body, kind: 'warn', yes: t('tourSubYes'), no: t('tourSubKeep', {'from': fromN})))) return;
    final t2 = T;
    if (t2 == null || !tourSub(t2, gi, from, to, why, note, all, posName)) {
      _say(t('tourSubFail'));
      notifyListeners();
      return;
    }
    _say(to < 0 ? t('tourSubWoDone', {'from': plain(from)}) : t('tourSubDone', {'to': plain(to), 'from': plain(from)}));
    tab = null;
    _scroll();
    await _put();
  }

  Future<void> askBackIn(int i) async {
    final tt = T;
    if (tt == null || tourHurtOf(tt, i) == null) return;
    final name = plain(i);
    if (!await _ask(TnAsk(title: t('tourBackInTitle', {'name': name}), body: t('tourBackInBody', {'name': name}), kind: 'warn', yes: t('tourOutUndoYes'), no: t('cancel')))) return;
    final t2 = T;
    if (t2 == null || !tourBackIn(t2, i, posName)) {
      notifyListeners();
      return;
    }
    _say(t('tourBackInDone', {'name': name}));
    tab = null;
    await _put();
  }

  // ------------------------------------------------------------------ series: remove a game, change format

  String serName(String key) => t(key == 'fin' ? 'tourSerFinal' : 'tourSerThird');

  Future<void> _shortGo(String key, bool Function(J x) fn, String msgKey, [int? fmt]) async {
    final t2 = T;
    if (t2 == null) return;
    final snap = tourClone(t2);
    if (!fn(t2)) {
      notifyListeners();
      return;
    }
    edit = null;
    tab = null;
    _say(t(msgKey, {'s': serName(key), 'f': fmt != null ? t('tourFmtName$fmt') : ''}));
    await _put();
    _undo = _Undo(snap);
    _scroll();
    notifyListeners();
  }

  Future<void> askRemove(int gi) async {
    final tt = T;
    if (tt == null) return;
    final all = tourAll(tt);
    if (gi < 0 || gi >= all.length) return;
    final g = all[gi];
    if (!tourDone(g) || g['wo'] == true || g['v'] == true || !(g['th'] == true || g['fin'] == true)) return;
    final key = g['th'] == true ? 'th' : 'fin';
    final ser = [for (final x in (tt['po'] as List).cast<J>()) if (x[key] == true) x];
    if (ser.indexWhere((x) => identical(x, g)) != 1 || !tourCanShorten(tt, key)) return;
    final lab = labText(g['lab']), lost = tourShortenLoss(tt, key);
    if (!await _ask(TnAsk(
      title: t('tourRmTitle', {'g': lab, 's': serName(key)}),
      body: t('tourRmBody', {'g': lab, 's': serName(key), 'k': lost}),
      kind: 'danger',
      yes: t('tourRmYes'),
      no: t('cancel'),
    ))) {
      return;
    }
    final t2 = T;
    if (t2 == null) return;
    final gi2 = tourResolveGi(t2, gi, '${g['lab']}');
    final all2 = tourAll(t2);
    if (gi2 < 0 || gi2 >= all2.length || all2[gi2]['lab'] != g['lab']) return;
    await _shortGo(key, (x) => tourRemoveGame(x, tourResolveGi(x, gi, '${g['lab']}')) != null, 'tourRmDone');
  }

  Future<void> askFormat(String key, int fmt) async {
    final tt = T;
    if (tt == null || !tourCanFormat(tt, key) || tourSerFmt(tt, key) == fmt) return;
    final lost = tourFormatLoss(tt, key, fmt), nm = serName(key);
    if (lost > 0) {
      if (!await _ask(TnAsk(
        title: t('tourFmtAskTitle', {'s': nm, 'f': t('tourFmtName$fmt')}),
        body: t('tourFmtLoses', {'k': lost, 's': nm}),
        kind: 'danger',
        yes: t('tourFmtYes'),
        no: t('cancel'),
      ))) {
        return;
      }
    }
    await _shortGo(key, (x) => tourSetFormat(x, key, fmt), 'tourFmtDone$fmt', fmt);
  }

  /// The one Undo after a shortened series or a cleared tournament
  Future<void> undo() async {
    final u = _undo;
    if (u == null) return;
    _undo = null;
    if (u.clear) {
      final rec = await u.hofP;
      if (rec != null) await hof.restore(rec);
    }
    T = tourClone(u.snap);
    _say(t('tourUndone'));
    await _put();
    _scroll();
    notifyListeners();
  }

  // ------------------------------------------------------------------ clear the tournament

  /// What goes when the tournament is cleared (js _tnClearLines)
  ({int played, String text}) clearLines() {
    final tt = T!;
    final all = tourAll(tt), played = all.where(tourDone).length, done = tourComplete(tt);
    final l = <String>[];
    final po = (tt['po'] as List).cast<J>();
    l.add(tt['drawn'] != true ? t('tourClrPoNone') : (done ? t('tourClrPoDone') : t('tourClrPoRun', {'a': po.where(tourDone).length, 'b': po.length})));
    final order = done ? tourOrder(tt) : null;
    if (order != null && order[0] >= 0) {
      final p = tourPairs(tt);
      if (order[0] < p.length) {
        final champ = pairPlain((p[order[0]]['m'] as List).cast<int>());
        l.add(t('tourClrChamp', {'c': champ}));
        l.add(t('tourClrHof', {'c': champ}));
      }
    }
    l.add(t('tourClrStay'));
    return (played: played, text: l.join('\n'));
  }

  Future<void> askClear() async {
    final tt = T;
    if (tt == null || !canRun) return;
    final info = clearLines(), done = tourComplete(tt);
    if (!await _ask(TnAsk(
      title: t('tourClrTitle'),
      detail: t('tourClrDetail', {'k': info.played}),
      body: info.text,
      kind: 'danger',
      yes: t('tourClrYes'),
      no: done ? t('cancel') : t('tourKeepPlaying'),
    ))) {
      return;
    }
    final cur = T;
    if (cur == null) return;
    final snap = tourClone(cur), wasDone = tourComplete(cur);
    anim = null;
    edit = null;
    out = null;
    tab = null;
    T = null;
    busy = true;
    notifyListeners();
    var failed = false;
    try {
      await store.clearTourney(sid);
    } catch (e) {
      failed = true;
      _say(e is TournamentWriteRefused ? flt('fl_tnReadOnly') : t('tourSaveFail'));
    }
    busy = false;
    if (failed) {
      T = tourClone(snap);
      notifyListeners();
      return;
    }
    _say(t('tourClrDone'));
    final u = _undo = _Undo(snap, clear: true);
    if (wasDone) {
      u.hofP = hof.take(sid).catchError((Object _) {
        if (identical(_undo, u)) {
          toast = '${t('tourClrDone')} ${t('tourClrHofKept')}';
          notifyListeners();
        }
        return null;
      });
    }
    notifyListeners();
  }

  /// The Hall of Fame record of the finished tournament (for the podium score and the share card), or null
  J? winnerRecord() => T == null ? null : hofRecord(sess, hof.gid, nameOf, '');

  void dismissToast() {
    toast = '';
    notifyListeners();
  }
}

int _n(Object? x) => (x as num).toInt();
