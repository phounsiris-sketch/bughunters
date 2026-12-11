import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../core/core.dart';
import '../engine/live_engine.dart';
import 'change_sheet.dart';
import 'count_view.dart';
import 'live_support.dart';
import 'pick_settings_view.dart';
import 'setup_view.dart';
import 'watch_view.dart';

/// The full-screen live score (route `/live/:sid`, outside the shell). Owns one [LiveEngine], keeps the screen awake
/// while it is open, and shows each [LiveMode] with the right view.
///
/// [onFinish] is called when a game is saved (the tournament package passes its handler). [preset] starts the game with a
/// pair that is already set. [engine] lets a caller (or a test) bring its own engine.
class LiveScreen extends ConsumerStatefulWidget {
  const LiveScreen({super.key, this.sid, this.onFinish, this.preset, this.engine, this.keepAwake = true, this.autoOpen = true, this.watchBoard});
  final String? sid;
  final void Function(LiveResult result)? onFinish;
  final LivePreset? preset;
  final LiveEngine? engine;
  final bool keepAwake;

  /// false = the caller already put the engine in the state to show (tests, or a caller that started a game itself)
  final bool autoOpen;

  /// A board to open read only at once (the Home live banner; web lsWatch). Includes practice boards.
  final Map<String, dynamic>? watchBoard;

  @override
  ConsumerState<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends ConsumerState<LiveScreen> with WidgetsBindingObserver {
  late final LiveEngine engine;
  late final bool _ownsEngine;
  StreamSubscription<String>? _toastSub;
  ChangeToast? _shownToast;
  bool _closing = false;
  bool _chgOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ownsEngine = widget.engine == null;
    engine = widget.engine ?? createLiveEngine(ref, onFinish: widget.onFinish);
    engine.addListener(_onEngine);
    _toastSub = engine.toasts.listen((m) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m), duration: const Duration(seconds: 3)));
    });
    if (widget.keepAwake) WakelockPlus.enable();
    if (widget.autoOpen) WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  Future<void> _open() async {
    if (widget.watchBoard != null) {
      engine.openWatch(widget.watchBoard!);
      return;
    }
    final r = await engine.open(widget.sid, preset: widget.preset);
    if (!mounted) return;
    if (r.kind == OpenKind.askOther) await _askOther(r.board!);
    if (r.kind == OpenKind.failed && engine.mode == LiveMode.closed) _leave();
  }

  Future<void> _askOther(Map<String, dynamic> board) async {
    var picked = false;
    await showOtherScorerSheet(context, engine, board, onWatch: () {
      picked = true;
      engine.openWatch(board);
    }, onTake: () async {
      picked = true;
      if (engine.takeoverNeedsConfirm(board)) {
        final nm = '${(board['scorer'] as Map)['name']}'.isEmpty ? t('lsTkNoName') : '${(board['scorer'] as Map)['name']}';
        if (!await askYes(context, '${t('lsTkAsk', {'name': nm})}\n${t('lsTkAskBody', {'sa': board['sa'], 'sb': board['sb']})}', yes: t('lsTkYes'))) {
          _leave();
          return;
        }
      }
      if (await engine.takeOver('${board['sid']}')) return;
      _leave();
    });
    if (!picked && mounted) _leave(); // sheet dismissed: nothing was chosen
  }

  void _onEngine() {
    if (!mounted) return;
    if (engine.mode == LiveMode.closed && !_closing && engine.game == null && engine.watch == null) {
      _closing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _leave(toGames: true));
    }
    if (engine.chg != null && !_chgOpen) {
      _chgOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (mounted && engine.chg != null) await showChangeSheet(context, engine);
        _chgOpen = false;
      });
    }
    final ct = engine.changeToast;
    if (ct != null && !identical(ct, _shownToast)) {
      _shownToast = ct;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(ct.message), duration: const Duration(seconds: 6), action: SnackBarAction(label: t('lsUndo'), onPressed: engine.undoChange)));
    }
    setState(() {});
  }

  void _leave({bool toGames = false}) {
    if (!mounted) return;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    final sid = widget.sid;
    if (context.canPop()) {
      context.pop();
    } else if (toGames && sid != null) {
      context.go(Routes.sessionPath(sid, tab: 'games'));
    } else {
      context.go('/home');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      engine.onResumed();
    } else if (state == AppLifecycleState.paused) {
      engine.appVisible = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _toastSub?.cancel();
    engine.removeListener(_onEngine);
    if (widget.keepAwake) WakelockPlus.disable();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    if (_ownsEngine) engine.dispose();
    super.dispose();
  }

  /// Sessions that can be counted: today or earlier, not cancelled/done, and I am a player or may edit
  List<LiveSession> _sessions() {
    final gid = ref.read(currentGroupIdProvider) ?? '';
    final uid = ref.read(currentUidProvider) ?? '';
    final admin = ref.read(canProvider('editSession'));
    final now = DateTime.now();
    final today = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final out = [
      for (final s in ref.read(groupSessionsProvider(gid)).value ?? const <SessionDoc>[])
        if (s.status != 'cancelled' && s.status != 'completed' && s.date.compareTo(today) <= 0 && (s.players.contains(uid) || admin)) liveSessionOf(s)
    ].where((s) => !s.ended).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return out;
  }

  Future<void> _exit() async {
    final g = engine.game;
    if (await askYes(context, t(g != null && g.test ? 'lsExitTestConfirm' : 'lsExitConfirm'), danger: true)) await engine.exit();
  }

  Future<void> _fullscreen() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  Future<void> _back() async {
    switch (engine.mode) {
      case LiveMode.watch:
        await engine.watchStop();
      case LiveMode.menu:
        engine.menu(false);
      case LiveMode.settings:
        engine.backToCount();
      case LiveMode.players:
        if (engine.draftDirty && !await askYes(context, t('lsPeDiscard'), danger: true)) return;
        engine.playersBack();
      case LiveMode.setup:
        if (engine.game?.test == true) {
          await _exit();
        } else {
          engine.changeGame();
        }
      case LiveMode.pick:
        _leave();
      case LiveMode.count:
        await _exit();
      case LiveMode.closed:
        _leave();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final colors = teamColorsFor(ref.watch(themeChoiceProvider));
    final g = engine.game;
    Widget body;
    switch (engine.mode) {
      case LiveMode.pick:
        body = PickView(
          engine: engine,
          sessions: _sessions(),
          onClose: _leave,
          onChoose: (sid) async {
            final r = await engine.chooseSession(sid);
            if (r.kind == OpenKind.askOther && mounted) await _askOther(r.board!);
          },
        );
      case LiveMode.setup:
      case LiveMode.players:
        body = g == null ? const SizedBox.shrink() : SetupView(engine: engine, colors: colors, onBack: _back, onChangeSession: engine.changeGame);
      case LiveMode.settings:
        body = g == null
            ? const SizedBox.shrink()
            : SettingsView(
                engine: engine,
                colors: colors,
                sessions: _sessions(),
                onPickSession: (sid) async {
                  if (sid == g.sid) return;
                  if (g.hasScore && !await askYes(context, t('lsLoseScoreConfirm'), danger: true)) return;
                  final r = await engine.pickSession(sid);
                  if (r.kind == OpenKind.askOther && mounted) await _askOther(r.board!);
                },
              );
      case LiveMode.watch:
        body = WatchView(engine: engine, onExit: () => engine.watchStop(), onTakeOver: _takeOverWatched);
      case LiveMode.count:
      case LiveMode.menu:
        body = g == null ? const SizedBox.shrink() : CountView(engine: engine, colors: colors, onExit: _exit, onFullscreen: _fullscreen);
      case LiveMode.closed:
        body = Center(child: CircularProgressIndicator(color: tk.accent));
    }
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(backgroundColor: engine.mode == LiveMode.count || engine.mode == LiveMode.menu || engine.mode == LiveMode.watch ? Colors.black : tk.bg, body: body),
    );
  }

  Future<void> _takeOverWatched() async {
    final w = engine.watch;
    if (w == null) return;
    if (engine.takeoverNeedsConfirm(w)) {
      final nm = '${(w['scorer'] as Map)['name']}'.isEmpty ? t('lsTkNoName') : '${(w['scorer'] as Map)['name']}';
      if (!await askYes(context, '${t('lsTkAsk', {'name': nm})}\n${t('lsTkAskBody', {'sa': w['sa'], 'sb': w['sb']})}', yes: t('lsTkYes'))) return;
    }
    await engine.takeOver('${w['sid']}');
  }
}
