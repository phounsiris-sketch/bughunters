import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../core/data/write_ops.dart' show FieldOp;
import '../../../core/i18n/i18n.dart';
import '../../../core/data/write_guard.dart' show isWriteRefused, writeRefusedText;
import '../../../core/live/live_result.dart';
import '../../../core/models/play_models.dart' show MatchDoc;
import '../logic/live_game.dart';
import '../logic/live_rules.dart';
import '../services/board_data.dart';
import '../services/live_backend.dart';
import '../services/live_store.dart';
import '../tour_port.dart';

/// The screens of the live score (web `liveMode`)
enum LiveMode { pick, setup, count, menu, settings, players, watch, closed }

/// The session a game belongs to, as the engine needs it (built from a SessionDoc by the screen)
class LiveSession {
  const LiveSession({
    required this.id,
    this.date = '',
    this.mode = 'competition',
    this.gameType = 'any',
    this.players = const [],
    this.createdBy = '',
    this.ended = false,
    this.courtName = '',
  });
  final String id;
  final String date;

  /// fun | exercise | competition (the web default is competition)
  final String mode;
  final String gameType;
  final List<String> players;
  final String createdBy;

  /// completed, cancelled or past the payment step: nothing left to count
  final bool ended;
  final String courtName;
}

/// Everything the engine reads from the app. All closures are read when needed, so one engine follows the
/// live data (sessions, names, matches) without being rebuilt.
class LiveInputs {
  LiveInputs({
    required this.uid,
    required this.groupId,
    required this.meName,
    required this.cap,
    required this.session,
    required this.nameOf,
    required this.sessionMatches,
    required this.canAddPlayers,
    required this.canTake,
    required this.teamColors,
    this.themeIdx = 0,
    this.roster,
    this.joinSession,
    this.tourRunning,
    this.canAddGuest,
    this.addGuest,
  });
  final String uid;
  final String groupId;
  final String Function() meName;

  /// Group cap, 30 or 31 (see [capFromGroup])
  final int Function() cap;
  final LiveSession? Function(String sid) session;
  final String Function(String uid) nameOf;
  final List<MatchDoc> Function(String sid) sessionMatches;

  /// Who may add players from the live score (web canEditSessionDetails)
  final bool Function(String sid) canAddPlayers;

  /// Who may take over a board: a player of it, its creator or an editor of sessions (the rules' test)
  final bool Function(String sid) canTake;

  /// Four hex colours: A from, A to, B from, B to (the running theme)
  final List<String> Function() teamColors;
  final int themeIdx;

  /// Group members for the add-player sheet
  final List<String> Function()? roster;

  /// Put a player into the session before he joins a team (null = adding from the group is off)
  final Future<bool> Function(String sid, String uid)? joinSession;

  /// A tournament is running in the session: players cannot be added from here (js lsAddTourBlock)
  final bool Function(String sid)? tourRunning;

  /// Who may create a guest (a manual player): the right of Settings > Players (editConfig)
  final bool Function()? canAddGuest;

  /// Create the guest (a manual player of the group) and return its user id and the result (js lsAddGuest)
  final Future<({AddGuestResult result, String? uid})> Function(String name)? addGuest;
}

/// What adding a guest from the live score led to
enum AddGuestResult { ok, empty, exists, failed }

/// What opening live score for a session leads to
enum OpenKind { ready, adopted, askOther, failed }

class OpenOutcome {
  const OpenOutcome(this.kind, [this.board]);
  final OpenKind kind;

  /// The other phone's cleaned board (for [OpenKind.askOther])
  final Map<String, dynamic>? board;
}

/// A tournament pair or any pair the caller wants to start with
class LivePreset {
  const LivePreset({this.a = const [], this.b = const [], this.type, this.bo, this.tour});
  final List<String> a;
  final List<String> b;
  final String? type;
  final int? bo;
  final Map<String, dynamic>? tour;
}

class PlayersDraft {
  PlayersDraft(this.type, this.a, this.b);
  String type;
  List<String> a;
  List<String> b;
}

/// The Change player sheet of a tournament game (js `_lsChg`): who goes out and for how long
class ChangeSheet {
  ChangeSheet(this.out);
  String? out;
  bool all = false;
}

/// "Players updated" toast with Undo (v281/v286)
class ChangeToast {
  const ChangeToast(this.message);
  final String message;
}

enum SyncLevel { none, ok, warn, bad }

class SyncBadge {
  const SyncBadge(this.level, this.textKey, [this.args = const {}]);
  final SyncLevel level;
  final String textKey;
  final Map<String, Object?> args;
  static const none = SyncBadge(SyncLevel.none, '');
}

const List<String> lsMockIds = ['__p1__', '__p2__', '__p3__', '__p4__', '__p5__', '__p6__'];

/// Name of a practice player ("Player 3"), null for any other id
String? lsMockName(String? uid) {
  final m = RegExp(r'^__p([1-6])__$').firstMatch(uid ?? '');
  return m == null ? null : t('lsMockPlayer', {'n': m.group(1)});
}

/// THE live score engine. One instance per open live screen.
///
/// - [open] runs the entry check of a session (one scorer per session) and loads or creates the game.
/// - [startFromPair] / [startFromSlots] start a game for a caller that already knows the teams (the tournament).
/// - [onFinish] fires when a game is saved (for a tournament game the screen closes and P4 takes the result).
/// - the UI listens to this ChangeNotifier and to [toasts].
class LiveEngine extends ChangeNotifier {
  LiveEngine({
    required this.inputs,
    required this.backend,
    required this.store,
    this.onFinish,
    this.tourPort,
    DateTime Function()? clock,
    Random? random,
    this.shareDelay = const Duration(milliseconds: 250),
    this.heartbeat = const Duration(seconds: 15),
  })  : _clock = clock ?? DateTime.now,
        _rnd = random ?? Random();

  final LiveInputs inputs;
  final LiveBackend backend;
  final LiveStore store;
  final void Function(LiveResult result)? onFinish;
  final LiveTourPort? tourPort;
  final DateTime Function() _clock;
  final Random _rnd;
  final Duration shareDelay;
  final Duration heartbeat;

  // ------------------------------------------------------------------------------------------ state

  LiveGame? game;
  LiveMode mode = LiveMode.closed;
  PlayersDraft? draft;
  String? _target;

  /// The board being watched (cleaned, with `id`), when [mode] is watch
  Map<String, dynamic>? watch;
  bool watchWaiting = false;
  String lostSid = '';
  ChangeToast? changeToast;

  /// The stand-in sheet of a tournament game, null = closed
  ChangeSheet? chg;

  final _toasts = StreamController<String>.broadcast();

  /// Short messages for a snackbar (already translated)
  Stream<String> get toasts => _toasts.stream;

  int _now() => _clock().millisecondsSinceEpoch;
  String get uid => inputs.uid;
  String get dev => store.deviceId;
  String nameOf(String u) => lsMockName(u) ?? inputs.nameOf(u);
  List<String> byName(Iterable<String> l) => byNameAZ(l, nameOf);
  int get cap => inputs.cap();
  void _toast(String key, [Map<String, Object?>? args]) {
    if (!_toasts.isClosed) _toasts.add(t(key, args));
  }

  void _msg(String text) {
    if (!_toasts.isClosed) _toasts.add(text);
  }

  void _changed() => notifyListeners();

  // ------------------------------------------------------------------------------------------ sharing state
  Timer? _shareTimer, _hbTimer, _watchWaitTimer, _chgTimer;
  StreamSubscription<Map<String, dynamic>?>? _boardSub, _watchSub;
  int _shareLast = 0, _syncPendingSince = 0, _watchSeenAt = 0;
  bool _syncFailed = false, _shared = false, _oldDone = false, _saving = false;
  String _sharedSid = '', _boardId = '';
  Map<String, dynamic>? _boardLast;
  Map<String, dynamic>? _npLast;
  _Snap? _chgSnap;
  final Set<String> _endsDone = {};
  bool _swapOn = false;
  bool appVisible = true;
  bool _disposed = false;

  static String boardId(String sid) => 's_$sid';

  // ------------------------------------------------------------------------------------------ open / start

  /// Open live score. With a session id: the entry check, then the game. Without: resume a game being counted, else
  /// the "which session" list ([LiveMode.pick]).
  Future<OpenOutcome> open(String? sid, {LivePreset? preset}) async {
    final saved = store.loadGame();
    if (sid == null && saved != null && inputs.session(saved.sid) != null && (saved.sa + saved.sb > 0 || saved.isReady)) {
      sid = saved.sid;
    }
    if (sid != null && inputs.session(sid) != null) {
      final r = await _entryCheck(sid);
      if (r.kind == OpenKind.askOther || r.kind == OpenKind.adopted || r.kind == OpenKind.failed) return r;
      _openNow(sid, preset: preset);
      return r;
    }
    _openNow(null);
    return const OpenOutcome(OpenKind.ready);
  }

  /// Start (or continue) the game of [sid] without the entry check. [preset] = a pair that is already set.
  void _openNow(String? sid, {LivePreset? preset}) {
    final saved = store.loadGame();
    final s = sid == null ? null : inputs.session(sid);
    if (sid != null && s != null) {
      final fromPreset = !(saved != null && saved.sid == sid) && preset != null ? _fromPreset(sid, preset, s) : null;
      game = saved != null && saved.sid == sid ? saved : (fromPreset ?? _blank(sid, _typeOf(s)));
      if (fromPreset != null) _save();
      mode = game!.isReady ? LiveMode.count : LiveMode.setup;
    } else {
      game = null;
      mode = LiveMode.pick;
    }
    _show();
  }

  String _typeOf(LiveSession s) => s.gameType != 'any' && s.gameType.isNotEmpty ? s.gameType : 'md';

  LiveGame _blank(String sid, String type) => LiveGame(sid: sid, type: type, gid: newGameId(_rnd, _now()), startedAt: _now());

  LiveGame _fromPreset(String sid, LivePreset p, LiveSession s) {
    final g = _blank(sid, p.type ?? _typeOf(s));
    g.a = [...p.a];
    g.b = [...p.b];
    if (p.bo != null) g.bo = p.bo!.clamp(1, 3);
    g.tour = p.tour;
    return g;
  }

  /// Start a game for a pair that is already known (a tournament game): opens on the count screen.
  /// Both teams must be full, else use [startFromSlots].
  Future<OpenOutcome> startFromPair(String sid, List<String> a, List<String> b, {String? type, int bo = 1, Map<String, dynamic>? tour}) async {
    final r = await _entryCheck(sid);
    if (r.kind == OpenKind.askOther || r.kind == OpenKind.failed) return r;
    final s = inputs.session(sid);
    final g = _blank(sid, type ?? (s == null ? 'md' : _typeOf(s)))
      ..a = [...a]
      ..b = [...b]
      ..bo = bo.clamp(1, 3)
      ..tour = tour;
    game = g;
    _target = null;
    mode = g.isReady ? LiveMode.count : LiveMode.setup;
    _save();
    _show();
    _changed();
    return const OpenOutcome(OpenKind.ready);
  }

  /// Start from some slots filled (a team may be empty or half full): opens the setup screen with them in place
  Future<OpenOutcome> startFromSlots(String sid, {List<String> a = const [], List<String> b = const [], String? type, int bo = 1, Map<String, dynamic>? tour}) async {
    final r = await _entryCheck(sid);
    if (r.kind == OpenKind.askOther || r.kind == OpenKind.failed) return r;
    final s = inputs.session(sid);
    game = _blank(sid, type ?? (s == null ? 'md' : _typeOf(s)))
      ..a = [...a]
      ..b = [...b]
      ..bo = bo.clamp(1, 3)
      ..tour = tour;
    _target = null;
    mode = game!.isReady ? LiveMode.count : LiveMode.setup;
    _save();
    _show();
    _changed();
    return const OpenOutcome(OpenKind.ready);
  }

  /// Practice: count points to see how it works. Nothing is saved or kept, no session is needed.
  void tryPractice() {
    final g = _blank('__test__', 'md')..test = true;
    _mockPrefill(g);
    game = g;
    _target = null;
    mode = LiveMode.setup;
    _share();
    _changed();
  }

  void _mockPrefill(LiveGame g) {
    if (g.type == 'singles') {
      g.a = ['__p1__'];
      g.b = ['__p2__'];
    } else {
      g.a = ['__p1__', '__p2__'];
      g.b = ['__p3__', '__p4__'];
    }
  }

  void _show() {
    final g = game;
    if (g != null && !g.test) {
      _sharedSid = g.sid;
      _swapOn = store.swapOn(g.sid);
    }
    if (mode != LiveMode.watch) _boardWatchStart();
    _changed();
  }

  /// Sessions this game could belong to are chosen by the screen (it has the session list). Picks one.
  Future<OpenOutcome> chooseSession(String sid) async {
    if (inputs.session(sid) == null) return const OpenOutcome(OpenKind.failed);
    final r = await _entryCheck(sid);
    if (r.kind == OpenKind.askOther || r.kind == OpenKind.failed || r.kind == OpenKind.adopted) return r;
    if (_sharedSid.isNotEmpty && _sharedSid != sid) await unshare(_sharedSid);
    final s = inputs.session(sid)!;
    game = _blank(sid, _typeOf(s));
    _target = null;
    _save();
    mode = LiveMode.setup;
    _show();
    return r;
  }

  /// Change the session of the running game (settings). The caller asks first when a score would be lost.
  Future<OpenOutcome> pickSession(String sid) async {
    final g = game;
    if (g == null || sid == g.sid) return const OpenOutcome(OpenKind.ready);
    final ty = g.type;
    final r = await _entryCheck(sid);
    if (r.kind == OpenKind.askOther || r.kind == OpenKind.failed || r.kind == OpenKind.adopted) return r;
    if (_sharedSid.isNotEmpty && _sharedSid != sid) await unshare(_sharedSid);
    game = _blank(sid, ty);
    _save();
    mode = LiveMode.setup;
    _show();
    return r;
  }

  // ------------------------------------------------------------------------------------------ entry check / takeover

  bool _stale(Map<String, dynamic>? x) => x == null || _now() - ((x['hbMs'] as int?) ?? 0) > liveBoardMs;

  bool _ended(Map<String, dynamic> x) {
    final s = x['test'] == true ? null : inputs.session('${x['sid']}');
    return s != null && s.ended;
  }

  /// web lsOpenFor: every entry for a real session asks the board first
  Future<OpenOutcome> _entryCheck(String sid) async {
    if (inputs.session(sid) == null) return const OpenOutcome(OpenKind.ready);
    Map<String, dynamic>? raw;
    try {
      raw = await backend.getBoard(boardId(sid));
    } catch (_) {
      return const OpenOutcome(OpenKind.ready);
    }
    if (raw == null) return const OpenOutcome(OpenKind.ready);
    final x = cleanBoard(raw)..['id'] = boardId(sid);
    final sc = x['scorer'] as Map?;
    if (sc == null || sc['dev'] == dev) return const OpenOutcome(OpenKind.ready);
    if ((x['a'] as List).isEmpty || (x['b'] as List).isEmpty || x['phase'] == 'setup') {
      // a setup board is not a game: this phone just becomes the scorer and starts fresh
      final ok = await _takeDo(sid, fresh: true);
      return OpenOutcome(ok == null ? OpenKind.failed : OpenKind.ready);
    }
    if (_stale(x) || _ended(x)) {
      final ok = await _takeDo(sid);
      return OpenOutcome(ok == null ? OpenKind.failed : (ok ? OpenKind.adopted : OpenKind.ready));
    }
    return OpenOutcome(OpenKind.askOther, x);
  }

  /// Does taking this board over need the "Take over?" question? (not when the scorer is gone)
  bool takeoverNeedsConfirm(Map<String, dynamic> board) => !(_stale(board) || _ended(board));

  /// The transaction of the web, as a guarded write of the whole board naming this device as scorer. The rules check
  /// tkFrom against the old scorer's device, so two phones taking over at once cannot both win.
  /// Returns null = failed, true = adopted into this phone, false = the board was gone (start as usual).
  Future<bool?> _takeDo(String sid, {bool fresh = false}) async {
    try {
      final raw = await backend.getBoard(boardId(sid));
      if (raw == null) return false;
      final nd = takeoverData(old: raw, uid: uid, dev: dev, name: inputs.meName(), now: _now(), fresh: fresh);
      await backend.setBoard(boardId(sid), nd);
      if (fresh) return false;
      if (mode == LiveMode.watch) await watchStop(quiet: true);
      final c = cleanBoard(nd);
      game = adoptBoard(c, nd, newGid: () => newGameId(_rnd, _now()));
      _boardLast = nd;
      _boardId = boardId(sid);
      lostSid = '';
      mode = LiveMode.count;
      _swapOn = c['swap'] == true;
      await store.setSwap(sid, _swapOn);
      _save();
      _toast('lsTkDone');
      _show();
      return true;
    } catch (_) {
      _toast('lsTkFail');
      return null;
    }
  }

  /// Take over scoring of a session whose board shows another scorer (after the question, unless the scorer is gone)
  Future<bool> takeOver(String sid) async => (await _takeDo(sid)) == true;

  /// Open the other phone's board read only
  void openWatch(Map<String, dynamic> board) {
    final sv = store.loadGame();
    if (sv != null && sv.sid == board['sid']) {
      store.saveGame(null);
      if (game?.sid == board['sid']) game = null;
    }
    startWatch('${board['id']}', board);
  }

  // ------------------------------------------------------------------------------------------ taps

  /// A point (+1) or a point back (-1). Returns true when the score changed (the screen vibrates).
  bool tap(String side, int delta) {
    final g = game;
    if (g == null || g.over != null) return false;
    final before = g.sa + g.sb;
    final n = lsApply(g, side, delta, cap);
    if (delta > 0 && before == 0 && n.sa + n.sb > 0 && n.firstAt == null) n.firstAt = _now();
    game = n;
    _save();
    _changed();
    return delta > 0 && n.sa + n.sb != before;
  }

  void undo() {
    final g = game;
    if (g == null) return;
    game = lsUndoLast(g);
    _save();
    _changed();
  }

  void menu(bool on) {
    mode = on ? LiveMode.menu : LiveMode.count;
    _changed();
  }

  void openSettings() {
    mode = LiveMode.settings;
    _changed();
  }

  void backToCount() {
    mode = LiveMode.count;
    _changed();
  }

  void changeGame() {
    mode = LiveMode.pick;
    _changed();
  }

  void setBo(int n) {
    final g = game;
    if (g == null) return;
    g.bo = n;
    g.sw = {'A': 0, 'B': 0};
    g.gl = [];
    _save();
    _changed();
  }

  bool get hasScore => game?.hasScore ?? false;

  /// Change the game type (the screen asks first when a score would be lost). Teams are emptied.
  void setType(String x) {
    final g = game;
    if (g == null || g.type == x) return;
    g.type = x;
    g.a = [];
    g.b = [];
    if (g.test) _mockPrefill(g);
    _target = null;
    _save();
    _changed();
  }

  /// Reset everything counted in this match; the pairs stay
  void reset() {
    final g = game;
    if (g == null) return;
    g
      ..sa = 0
      ..sb = 0
      ..hist = []
      ..over = null
      ..serve = 'A'
      ..sw = {'A': 0, 'B': 0}
      ..gl = []
      ..firstAt = null
      ..changes = []
      ..gid = newGameId(_rnd, _now());
    _save();
    mode = LiveMode.count;
    _changed();
  }

  /// Practice: next game (or a new match once decided)
  void testAgain() {
    final g = game;
    if (g == null) return;
    final w = g.over ?? 'A';
    final decided = lsMatchDecided(g, w);
    g.gl = decided ? [] : [...g.gl, GameScore(g.sa, g.sb)];
    final after = lsSeriesAfter(g, w);
    g.sw = decided ? {'A': 0, 'B': 0} : {'A': after.A, 'B': after.B};
    g
      ..sa = 0
      ..sb = 0
      ..hist = []
      ..over = null
      ..serve = w
      ..changes = [];
    _share();
    _changed();
  }

  /// Quit: clear this live game (nothing counted is kept). The screen asks first.
  Future<void> exit() async {
    if (mode == LiveMode.watch) {
      await watchStop();
      return;
    }
    game = null;
    _save();
    mode = LiveMode.closed;
    draft = null;
    _clearChangeToast();
    _changed();
  }

  // ------------------------------------------------------------------------------------------ teams (setup + players editor)

  int get size => (draft?.type ?? game?.type) == 'singles' ? 1 : 2;

  /// The two teams being edited: the draft of the Players editor, else the running game (setup screen)
  ({List<String> a, List<String> b}) get line => draft != null ? (a: draft!.a, b: draft!.b) : (a: game?.a ?? <String>[], b: game?.b ?? <String>[]);

  /// The team the next pool tap fills: a team the user tapped while it has room, else the first team with room
  String? get targetSide {
    final l = line, sz = size;
    if (_target != null && (_target == 'A' ? l.a : l.b).length < sz) return _target;
    if (l.a.length < sz) return 'A';
    if (l.b.length < sz) return 'B';
    return null;
  }

  void setTarget(String side) {
    _target = side == 'B' ? 'B' : 'A';
    _changed();
  }

  void _lineSaved() {
    if (draft == null) _save();
    _changed();
  }

  void addPlayer(String u) {
    final l = line, sz = size, side = targetSide;
    if ([...l.a, ...l.b].contains(u)) return;
    if (side == 'A') l.a.add(u);
    if (side == 'B') l.b.add(u);
    if (side != null && (side == 'A' ? l.a : l.b).length >= sz) _target = null;
    _lineSaved();
  }

  void removePlayer(String side, String u) {
    final l = line;
    (side == 'A' ? l.a : l.b).remove(u);
    _lineSaved();
  }

  /// Swap the two teams' players (a <-> b). In the editor only the draft moves; the score stays with its side.
  void swapTeams() {
    if (draft != null) {
      final x = draft!.a;
      draft!.a = draft!.b;
      draft!.b = x;
    } else if (game != null) {
      final x = game!.a;
      game!.a = game!.b;
      game!.b = x;
    }
    if (_target != null) _target = _target == 'A' ? 'B' : 'A';
    _lineSaved();
  }

  /// Start the game from the setup screen (web lsStart)
  void startMatch() {
    final g = game;
    if (g == null || !g.isReady) return;
    g
      ..np = false
      ..sa = 0
      ..sb = 0
      ..hist = []
      ..over = null
      ..gid = newGameId(_rnd, _now());
    mode = LiveMode.count;
    _save();
    _changed();
  }

  // ---- Players editor (v286): the SAME setup boxes and pool on a draft; the game keeps running underneath

  bool get draftDirty {
    final d = draft, g = game;
    return d != null && g != null && !(teamEq(d.a, g.a) && teamEq(d.b, g.b));
  }

  bool get draftReady {
    final d = draft;
    if (d == null) return false;
    final sz = d.type == 'singles' ? 1 : 2;
    return d.a.length == sz && d.b.length == sz;
  }

  /// Open the editor. [uid] = the player tapped on the count screen: his slot is freed and selected.
  void openPlayers([String? uid]) {
    final g = game;
    if (g == null || g.over != null) return;
    if (g.tour != null && tourPort != null) {
      openChange(uid);
      return;
    }
    _clearChangeToast();
    draft = PlayersDraft(g.type, [...g.a], [...g.b]);
    _target = null;
    if (uid != null) {
      final side = draft!.a.contains(uid) ? 'A' : (draft!.b.contains(uid) ? 'B' : null);
      if (side != null) {
        (side == 'A' ? draft!.a : draft!.b).remove(uid);
        _target = side;
      }
    }
    mode = LiveMode.players;
    _changed();
  }

  // ---- Change player sheet of a tournament game (js lsChangeOpen .. lsChangeIn, _lsChangeDo)

  /// js lsChangeOpen: [uid] = the player tapped on court (selected as the one going out)
  void openChange([String? uid]) {
    final g = game;
    if (g == null || g.over != null) return;
    if (mode == LiveMode.menu) mode = LiveMode.count;
    chg = ChangeSheet(uid != null && [...g.a, ...g.b].contains(uid) ? uid : null);
    _changed();
  }

  void changeClose() {
    if (chg == null) return;
    chg = null;
    _changed();
  }

  void changeOut(String u) {
    chg?.out = u;
    _changed();
  }

  void changeScope(bool all) {
    chg?.all = all;
    _changed();
  }

  /// js tourLiveCands for the player going out now
  TourCands? changeCands() {
    final g = game, c = chg, port = tourPort;
    if (g == null || c == null || c.out == null || port == null || g.tour == null) return null;
    return port.candidates(g.tour!, g.a, g.b, c.out!);
  }

  /// js lsChangeIn: [inn] comes in for the player going out; the sheet closes
  bool changeIn(String inn) {
    final c = chg;
    if (c == null || c.out == null) return false;
    final out = c.out!, all = c.all;
    chg = null;
    final ok = _changeDo(out, inn, all);
    if (!ok) _changed();
    return ok;
  }

  /// js _lsChangeDo: out leaves, [inn] plays. Score, serve, hist and series stay. The stand-in goes to tour.subs
  /// (the tournament writes it when the game is saved, tourLiveApply).
  bool _changeDo(String out, String inn, bool all) {
    final g = game;
    if (g == null || g.over != null || out == inn || ![...g.a, ...g.b].contains(out) || [...g.a, ...g.b].contains(inn)) return false;
    final snap = _snapNow(g);
    final cs = tourPort == null || g.tour == null ? null : tourPort!.candidates(g.tour!, g.a, g.b, out);
    if (cs == null || !cs.cands.any((x) => x.u == inn)) {
      _toast('tourSubFail');
      return false;
    }
    g.a = [for (final u in g.a) u == out ? inn : u];
    g.b = [for (final u in g.b) u == out ? inn : u];
    final tour = {...g.tour!};
    tour['subs'] = [
      ...(tour['subs'] is List ? tour['subs'] as List : const []),
      <String, dynamic>{'from': out, 'to': inn, 'why': all ? 'injury' : 'other', 'note': '', 'all': all},
    ];
    g.tour = tour;
    g.changes.add({'out': out, 'in': inn, 'at': _now(), 'sa': g.sa, 'sb': g.sb});
    if (g.changes.length > 20) g.changes = g.changes.sublist(g.changes.length - 20);
    _changeDone(snap, t('lsChgDone', {'in': nameOf(inn), 'out': nameOf(out)}));
    return true;
  }

  void _closeDraft() {
    draft = null;
    _target = null;
    mode = LiveMode.count;
    _changed();
  }

  /// Back: throws the draft away (the screen asks first when [draftDirty])
  void playersBack() => _closeDraft();

  /// Done: apply the lineup, record the change(s), save, share, and offer Undo. Score, serve, hist, series and gid stay.
  void playersDone() {
    final d = draft, g = game;
    if (d == null || g == null || !draftReady) return;
    if (!draftDirty) {
      _closeDraft();
      return;
    }
    final snap = _snapNow(g);
    final oa = g.a, ob = g.b, na = [...d.a], nb = [...d.b];
    final before = [...oa, ...ob], after = [...na, ...nb];
    final at = _now();
    final outs = [for (final u in before) if (!after.contains(u)) u];
    final ins = [for (final u in after) if (!before.contains(u)) u];
    final ch = g.changes;
    for (var i = 0; i < outs.length; i++) {
      ch.add({'out': outs[i], 'in': i < ins.length ? ins[i] : null, 'at': at, 'sa': g.sa, 'sb': g.sb});
    }
    // a player who stays but plays for the other team now (also after the swap button)
    for (final u in before) {
      if (after.contains(u) && oa.contains(u) != na.contains(u)) {
        ch.add({'out': u, 'in': u, 'at': at, 'sa': g.sa, 'sb': g.sb, 'swap': 1});
      }
    }
    if (ch.length > 20) g.changes = ch.sublist(ch.length - 20);
    g.a = na;
    g.b = nb;
    draft = null;
    _target = null;
    mode = LiveMode.count;
    _changeDone(snap, t('lsPlayersUpdated'));
  }

  _Snap _snapNow(LiveGame g) => _Snap([...g.a], [...g.b], [for (final c in g.changes) {...c}], g.startedAt, g.tour == null ? null : [...(g.tour!['subs'] is List ? g.tour!['subs'] as List : const [])]);

  void _changeDone(_Snap snap, String message) {
    _chgSnap = snap;
    _save();
    changeToast = ChangeToast(message);
    _chgTimer?.cancel();
    _chgTimer = Timer(const Duration(milliseconds: 6000), _clearChangeToast);
    _changed();
  }

  void _clearChangeToast() {
    _chgTimer?.cancel();
    _chgSnap = null;
    if (changeToast != null) {
      changeToast = null;
      if (!_disposed) _changed();
    }
  }

  /// Undo of "Players updated": the lineup as it was (score untouched)
  void undoChange() {
    final sn = _chgSnap, g = game;
    _clearChangeToast();
    if (sn == null || g == null || g.startedAt != sn.t) return;
    g.a = sn.a;
    g.b = sn.b;
    g.changes = sn.changes;
    if (g.tour != null && sn.subs != null) g.tour = {...g.tour!, 'subs': sn.subs};
    _save();
    _toast('lsChgBack');
    _changed();
  }

  // ------------------------------------------------------------------------------------------ next pair

  /// Suggest a fair pair for the empty teams (new pair) or the editor draft
  bool suggestNow() {
    final g = game;
    if (g == null || !(g.np || draft != null)) return false;
    final s = inputs.session(g.sid);
    final last = draft != null ? (a: g.a, b: g.b) : (_npLast != null ? (a: List<String>.from(_npLast!['a'] as List), b: List<String>.from(_npLast!['b'] as List)) : (a: <String>[], b: <String>[]));
    final games = _sessionGames(g.sid, last.a, last.b, _now() - 60000);
    final sug = lsSuggestPair(s?.players ?? [], games, g.type, nameOf);
    if (sug == null) {
      _toast('lsNoMore');
      return false;
    }
    if (draft != null) {
      draft!.a = [...sug.a];
      draft!.b = [...sug.b];
    } else {
      g.a = [...sug.a];
      g.b = [...sug.b];
    }
    _target = null;
    _lineSaved();
    return true;
  }

  /// Games already played in the session as teams (oldest first), plus the one just saved when the list does not have it yet
  List<PlayedGame> _sessionGames(String sid, List<String> la, List<String> lb, int sinceAt) {
    final out = <({List<String> a, List<String> b, int at})>[];
    var has = false;
    for (final m in inputs.sessionMatches(sid)) {
      if (m.teamA.isEmpty && m.teamB.isEmpty) continue;
      final at = m.createdAtMs != 0 ? m.createdAtMs : (m.endAtMs ?? 0);
      out.add((a: m.teamA, b: m.teamB, at: at));
      if (m.createdAtMs >= sinceAt - 2000 && m.live && teamEq(m.teamA, la) && teamEq(m.teamB, lb)) has = true;
    }
    final sorted = stableSortedBy(out);
    final list = [for (final o in sorted) PlayedGame(o.a, o.b)];
    if (!has) list.add(PlayedGame(la, lb));
    return list;
  }

  List<({List<String> a, List<String> b, int at})> stableSortedBy(List<({List<String> a, List<String> b, int at})> l) {
    final idx = <int>[for (var i = 0; i < l.length; i++) i]..sort((x, y) => l[x].at != l[y].at ? l[x].at.compareTo(l[y].at) : x.compareTo(y));
    return [for (final i in idx) l[i]];
  }

  // ------------------------------------------------------------------------------------------ end-of-game / save

  /// "Change ends?" question (shown on the count screen) and whether it is already answered
  String get endsCode => game == null ? '' : lsEndsCode(game!);

  String _gameKey(LiveGame g) => [g.sid, g.gid, g.startedAt, g.saved, g.gl.length, '${g.swA}-${g.swB}'].join('|');

  bool get endsPrompt {
    final g = game;
    if (g == null || mode == LiveMode.menu) return false;
    final c = lsEndsCode(g);
    return c.isNotEmpty && !_endsDone.contains('$c|${_gameKey(g)}');
  }

  void endsDismiss() {
    final g = game;
    if (g == null) return;
    final c = lsEndsCode(g);
    if (c.isNotEmpty) _endsDone.add('$c|${_gameKey(g)}');
    _changed();
  }

  // ------------------------------------------------------------------------------------------ swap sides (display only)

  bool get swapped => mode == LiveMode.watch ? lsViewSwapped(watch?['swap'] == true, store.mirror) : _swapOn;

  /// Team drawn on the left (top on a phone held upright)
  String get leftSide => swapped ? 'B' : 'A';
  List<String> get sideOrder => swapped ? const ['B', 'A'] : const ['A', 'B'];

  /// The Swap-sides button: the scorer flips the drawing (and the watchers follow); a viewer only mirrors locally
  Future<void> swapSides() async {
    if (mode == LiveMode.watch) {
      await store.setMirror(!store.mirror);
      _changed();
      return;
    }
    final g = game;
    if (g == null) return;
    _swapOn = !_swapOn;
    await store.setSwap(g.sid, _swapOn);
    final code = lsEndsCode(g);
    if (code.isNotEmpty) _endsDone.add('$code|${_gameKey(g)}'); // swapping answers "Change ends?"
    _changed();
    _share();
  }

  /// Save the finished game like "Add game score" does, then continue or finish.
  /// next: true = same pairs play on, 'pair' = continue with a new pair, false = finish. Returns the saved result
  /// (null when nothing was saved: practice game, a double tap, a score problem or an error).
  Future<LiveResult?> saveGame(Object next) async {
    final g = game;
    if (g == null || g.test || _saving || g.over == null) return null;
    final s = inputs.session(g.sid);
    if (s == null) {
      _toast('sessionNotFound');
      return null;
    }
    final a = g.sa, b = g.sb;
    final p = scoreProblem(a, b, cap);
    if (p != null) {
      _toast(p.key, p.args);
      return null;
    }
    _saving = true;
    final win = lsGameWindow(startedAt: g.startedAt, firstAt: g.firstAt, now: _now());
    final tour = g.tour, la = [...g.a], lb = [...g.b];
    final mid = MatchDoc.liveId(s.id, g.gid, g.saved);
    final data = <String, dynamic>{
      'type': g.type,
      'teamA': [...g.a],
      'teamB': [...g.b],
      'games': [
        {'a': a, 'b': b}
      ],
      'minutes': win.minutes,
      'startAt': win.startAt,
      'endAt': win.endAt,
      if (g.changes.isNotEmpty) 'changes': g.changes.length > 20 ? g.changes.sublist(0, 20) : [...g.changes],
      'groupId': inputs.groupId,
      'sessionId': s.id,
      'date': s.date,
      'mode': s.mode.isEmpty ? 'competition' : s.mode,
      'court': null,
      'shuttles': 0,
      'createdBy': uid,
      'createdAt': _now(),
      'confirmed': false,
      'live': true,
    };
    final changes = [for (final c in g.changes) {...c}];
    try {
      final created = store.hasSaved(mid) ? false : await backend.saveMatch(mid, data);
      _saving = false;
      await store.addSaved(mid);
      final res = LiveResult(
        sid: s.id,
        matchId: mid,
        teamA: la,
        teamB: lb,
        scoreA: a,
        scoreB: b,
        startAt: win.startAt,
        endAt: win.endAt,
        minutes: win.minutes,
        tour: tour,
        changes: changes,
        created: created,
      );
      if (created) _toast('gameSaved');
      if (tour != null) {
        // a tournament game goes back to the tournament screen
        game = null;
        _save();
        mode = LiveMode.closed;
        _changed();
        onFinish?.call(res);
        return res;
      }
      if (game == null) return res;
      if (next == false) {
        game = null; // session over: leave nothing behind
        _save();
        mode = LiveMode.closed;
        _changed();
        onFinish?.call(res);
        return res;
      }
      final winner = g.over!;
      final decided = lsMatchDecided(g, winner);
      final after = lsSeriesAfter(g, winner);
      g.gl = decided ? [] : [...g.gl, GameScore(g.sa, g.sb)];
      g.sw = decided ? {'A': 0, 'B': 0} : {'A': after.A, 'B': after.B};
      g
        ..changes = []
        ..saved += 1
        ..sa = 0
        ..sb = 0
        ..hist = []
        ..over = null
        ..serve = winner
        ..startedAt = _now()
        ..firstAt = null
        ..gid = newGameId(_rnd, _now());
      if (next == 'pair') {
        g
          ..gl = []
          ..sw = {'A': 0, 'B': 0};
        _applyNextPair(la, lb);
        _save();
        mode = LiveMode.setup;
        _changed();
        onFinish?.call(res);
        return res;
      }
      _save();
      mode = LiveMode.count;
      _changed();
      onFinish?.call(res);
      return res;
    } catch (e) {
      _saving = false;
      _msg(isWriteRefused(e) ? writeRefusedText() : e.toString());
      return null;
    }
  }

  /// v284: a new pair starts with both teams EMPTY. The finished pair is remembered only so the optional
  /// "Suggest a pair" button can count it as the last game.
  void _applyNextPair(List<String> la, List<String> lb) {
    _npLast = {'a': [...la], 'b': [...lb]};
    game!
      ..a = []
      ..b = []
      ..np = true;
    _target = null;
  }

  // ------------------------------------------------------------------------------------------ add a player

  /// Add a session player or a group member to the running teams (web lsAddPick). A group member joins the session first.
  Future<bool> addPickedPlayer(String u) async {
    final g = game;
    if (g == null) return false;
    final s = inputs.session(g.sid);
    if (s == null || !inputs.canAddPlayers(s.id)) return false;
    if (!s.players.contains(u)) {
      if (addBlockedByTour) return false;
      final join = inputs.joinSession;
      if (join == null || !await join(s.id, u)) return false;
    }
    addPlayer(u);
    return true;
  }

  /// A tournament is running in the session of the game: nobody new can join from here (web `_lsJoinSession`)
  bool get addBlockedByTour {
    final g = game;
    return g != null && (inputs.tourRunning?.call(g.sid) ?? false);
  }

  bool get canAddGuest => inputs.canAddGuest?.call() ?? false;

  /// New guest: a manual player of the group, then into the session and the team (web lsAddGuest). Checks the tournament first.
  Future<AddGuestResult> addGuestPlayer(String raw) async {
    final g = game;
    final create = inputs.addGuest;
    if (g == null || create == null || !canAddGuest) return AddGuestResult.failed;
    final s = inputs.session(g.sid);
    if (s == null || !inputs.canAddPlayers(s.id)) return AddGuestResult.failed;
    final name = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty) return AddGuestResult.empty;
    final made = await create(name);
    if (made.result != AddGuestResult.ok || made.uid == null) return made.result;
    final join = inputs.joinSession;
    if (join == null || !await join(s.id, made.uid!)) return AddGuestResult.failed;
    addPlayer(made.uid!);
    return AddGuestResult.ok;
  }

  // ------------------------------------------------------------------------------------------ sync (board)

  /// Phone copy + share. A practice game is never kept on the phone, but it is shared so the watch screen can be tried.
  void _save() {
    final g = game;
    if (g != null && g.test) {
      _share();
      return;
    }
    store.saveGame(g);
    if (g != null) {
      _share();
      _boardWatchStart();
    } else {
      unshare(_sharedSid);
    }
  }

  String get _phase {
    final g = game;
    if (g == null || mode == LiveMode.setup || mode == LiveMode.pick || !g.isReady) return 'setup';
    return g.over != null ? 'over' : 'count';
  }

  /// Publish the running game. The first tap goes out at once; fast taps after it are bundled into one write 250 ms later.
  void _share() {
    final g = game;
    if (g == null) return;
    // not ready (a new pair is being picked): write only when a board of this session already exists, so it can say "setup"
    if (!g.isReady && !(_shared && !g.test && _sharedSid == g.sid)) return;
    _shareTimer?.cancel();
    final wait = max(0, shareDelay.inMilliseconds - (_now() - _shareLast));
    _shareTimer = Timer(Duration(milliseconds: wait), () => _send());
  }

  /// Send the pending write now (tests, and when the app comes back to the screen)
  Future<void> flush() => _send();

  bool get stillScorer {
    final sc = _boardLast?['scorer'];
    if (sc is! Map) return true;
    return sc['dev'] == dev;
  }

  Future<void> _send() async {
    _shareTimer?.cancel();
    final g = game;
    if (g == null) return;
    if (!g.test && !stillScorer) {
      _lost(_boardLast!, _boardId);
      return;
    }
    if (g.gid.isEmpty) g.gid = newGameId(_rnd, _now());
    _shared = true;
    _shareLast = _now();
    if (_syncPendingSince == 0) _syncPendingSince = _now();
    final data = buildBoardData(
      game: g,
      uid: uid,
      dev: dev,
      groupId: inputs.groupId,
      scorerName: inputs.meName(),
      swap: _swapOn,
      themeIdx: inputs.themeIdx,
      teamColorsHex: inputs.teamColors(),
      phase: _phase,
      now: _now(),
    );
    final id = g.test ? uid : boardId(g.sid);
    if (!g.test && !_oldDone) {
      _oldDone = true;
      backend.deleteBoard(uid).catchError((_) {}); // the per-user board of an older version: gone
    }
    _hbStart();
    try {
      await backend.setBoard(id, data);
      _syncPendingSince = 0;
      _syncFailed = false;
    } catch (e) {
      _syncFailed = true; // watching is a bonus: counting never fails because of it
      if (!g.test && e.toString().contains('permission-denied')) unawaited(_recheck());
    }
    _changed();
  }

  /// A write was refused: maybe another phone took over before this phone heard of it. Read the board once.
  Future<void> _recheck() async {
    final g = game;
    if (g == null || g.test) return;
    final sid = g.sid;
    try {
      final x = await backend.getBoard(boardId(sid));
      if (game == null || game!.sid != sid || x == null) return;
      final sc = x['scorer'];
      if (sc is Map && sc['dev'] != null && sc['dev'] != dev) _lost(x, boardId(sid));
    } catch (_) {}
  }

  /// While counting, a tiny write every 15 s tells the watchers the phone is alive
  void _hbStart() {
    if (_hbTimer != null) return;
    _hbTimer = Timer.periodic(heartbeat, (_) => unawaited(heartbeatOnce()));
  }

  /// One heartbeat write (also callable from tests)
  Future<void> heartbeatOnce() async {
    final g = game;
    if (g == null || !appVisible) return;
    try {
      if (g.test) {
        await backend.patchBoard(uid, {'hb': _now()});
        return;
      }
      if (!stillScorer) return;
      await backend.patchBoard(boardId(g.sid), {'hb': _now(), 'hbAt': FieldOp.serverTimestamp});
    } catch (_) {}
  }

  /// Back on the screen: push the current score so the watchers catch up at once
  void onResumed() {
    appVisible = true;
    if (game != null && _shared) unawaited(_send());
  }

  /// Stop sharing: the heartbeat, the pending write and the board listener (nothing is deleted here)
  void _shareStop() {
    _shareTimer?.cancel();
    _hbTimer?.cancel();
    _hbTimer = null;
    _syncPendingSince = 0;
    _syncFailed = false;
    _shared = false;
    _boardWatchStop();
  }

  /// Exit or finish: remove the board. Only the current scorer deletes a session board.
  Future<void> unshare(String? sid) async {
    _shareStop();
    try {
      await backend.deleteBoard(uid);
    } catch (_) {}
    final id = (sid == null || sid.isEmpty) ? _sharedSid : sid;
    _sharedSid = '';
    _boardLast = null;
    if (id.isEmpty) return;
    try {
      final b = await backend.getBoard(boardId(id));
      final sc = b?['scorer'];
      if (b != null && sc is Map && sc['dev'] == dev) await backend.deleteBoard(boardId(id));
    } catch (_) {}
  }

  /// One extra listener on this session's board while counting: how the old scorer learns that another phone took over
  void _boardWatchStart() {
    final g = game;
    if (g == null || g.test) return;
    final id = boardId(g.sid);
    if (_boardSub != null && _boardId == id) return;
    _boardWatchStop();
    _boardId = id;
    try {
      _boardSub = backend.watchBoard(id).listen((x) {
        if (x == null) {
          _boardLast = null;
          return;
        }
        _boardLast = x;
        final sc = x['scorer'];
        if (game != null && !game!.test && mode != LiveMode.watch && sc is Map && sc['dev'] != null && '${sc['dev']}'.isNotEmpty && sc['dev'] != dev) {
          _lost(x, id);
        }
      }, onError: (_) {});
    } catch (_) {
      _boardSub = null;
    }
  }

  void _boardWatchStop() {
    _boardSub?.cancel();
    _boardSub = null;
    _boardId = '';
    _boardLast = null;
  }

  /// Another phone is the scorer now: stop writing, drop the local count, keep watching the same board
  void _lost(Map<String, dynamic> x, String id) {
    final g = game;
    if (g == null || x['scorer'] is! Map) return;
    lostSid = g.sid;
    _shareStop();
    store.saveGame(null);
    game = null;
    _sharedSid = '';
    draft = null;
    _clearChangeToast();
    final name = '${(x['scorer'] as Map)['name'] ?? ''}';
    _toast('lsTkLost', {'name': name.isEmpty ? t('lsTkNoName') : name});
    final nd = cleanBoard(x)..['id'] = id;
    startWatch(id, nd);
  }

  // ------------------------------------------------------------------------------------------ watch (follow another phone's board)

  /// Open a board read only (an iPad on a stand, a friend's phone). [first] = the board already read.
  void startWatch(String id, Map<String, dynamic> first) {
    watch = {...first, 'id': id};
    game = null;
    mode = LiveMode.watch;
    _watchSeenAt = _now();
    _followWaitStop();
    _watchSub?.cancel();
    _watchSub = backend.watchBoard(id).listen(_onWatchDoc, onError: (_) {
      if (!watchWaiting) watchStop();
    });
    _changed();
  }

  void _onWatchDoc(Map<String, dynamic>? raw) {
    final w = watch;
    if (raw == null) {
      // the scorer saved the finished game (the board is removed): stay on the result and wait for the next game
      if (w != null && w['over'] != null && mode == LiveMode.watch) {
        _followWaitStart();
        return;
      }
      _toast('lsEnded');
      watchStop();
      return;
    }
    _watchSeenAt = _now();
    final id = '${w?['id'] ?? ''}';
    final nd = cleanBoard(raw)..['id'] = id;
    if (nd['phase'] == 'setup') {
      if (w != null && w['over'] != null && mode == LiveMode.watch) {
        if (!watchWaiting) _followWaitStart();
        return;
      }
      _toast('lsEnded');
      watchStop();
      return;
    }
    // an older update that arrives late must not roll the score back
    if (w != null && w['id'] == id && ((raw['updatedAt'] as num?) ?? 0) < ((w['updatedAt'] as num?) ?? 0)) {
      _changed();
      return;
    }
    nd['updatedAt'] = raw['updatedAt'];
    final kind = lsFollowKind(w, nd);
    if (kind == 'other') {
      _toast('lsEnded');
      watchStop();
      return;
    }
    if (kind == 'next') {
      _followGo(nd);
      return;
    }
    final sideMoved = w != null && (w['swap'] == true) != (nd['swap'] == true);
    watch = nd;
    if (sideMoved) _toast('lsSidesChanged');
    _changed();
  }

  void _followWaitStart() {
    _watchWaitTimer?.cancel();
    watchWaiting = true;
    _watchWaitTimer = Timer(const Duration(minutes: 15), () {
      _watchWaitTimer = null;
      if (!watchWaiting) return;
      watchWaiting = false;
      _toast('lsEnded');
      watchStop();
    });
    _changed();
  }

  void _followWaitStop() {
    _watchWaitTimer?.cancel();
    _watchWaitTimer = null;
    watchWaiting = false;
  }

  void _followGo(Map<String, dynamic> nd) {
    _followWaitStop();
    watch = nd;
    _watchSeenAt = _now();
    final teams = '${byName(List<String>.from(nd['a'] as List)).map(nameOf).join(' + ')} vs ${byName(List<String>.from(nd['b'] as List)).map(nameOf).join(' + ')}';
    _toast('lsNextUp', {'teams': teams});
    _changed();
  }

  /// Stop watching. quiet = no close (the caller opens something else).
  Future<void> watchStop({bool quiet = false}) async {
    _followWaitStop();
    await _watchSub?.cancel();
    _watchSub = null;
    watch = null;
    if (mode == LiveMode.watch) mode = LiveMode.closed;
    _changed();
  }

  /// May this phone take over the board being watched?
  bool get canTakeWatched {
    final w = watch;
    return w != null && w['scorer'] != null && w['test'] != true && inputs.canTake('${w['sid']}');
  }

  /// The badge on the screen: a warning on the counting phone, "Live" or "Delayed" on the watching screen
  SyncBadge syncBadge({bool online = true}) {
    if (mode == LiveMode.watch) {
      final ago = _watchSeenAt == 0 ? 0 : _now() - _watchSeenAt;
      if (!online) return const SyncBadge(SyncLevel.bad, 'lsSyncOffline');
      if (watchWaiting) return SyncBadge.none;
      if (ago > 40000) return SyncBadge(SyncLevel.warn, 'lsSyncDelayed', {'s': (ago / 1000).round()});
      return const SyncBadge(SyncLevel.ok, 'lsSyncLive');
    }
    if (game != null && _shared) {
      final stuck = _syncPendingSince != 0 && _now() - _syncPendingSince > 3000;
      if (_syncFailed || stuck || !online) return const SyncBadge(SyncLevel.bad, 'lsSyncNot');
    }
    return SyncBadge.none;
  }

  @override
  void dispose() {
    _disposed = true;
    _shareTimer?.cancel();
    _hbTimer?.cancel();
    _watchWaitTimer?.cancel();
    _chgTimer?.cancel();
    _boardSub?.cancel();
    _watchSub?.cancel();
    _toasts.close();
    super.dispose();
  }
}

class _Snap {
  _Snap(this.a, this.b, this.changes, this.t, [this.subs]);
  final List<dynamic>? subs;
  final List<String> a;
  final List<String> b;
  final List<Map<String, dynamic>> changes;
  final int t;
}
