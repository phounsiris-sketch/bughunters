import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/gs_text_util.dart';
import '../../../core/ui/ui.dart';
import '../../live/logic/live_game.dart';
import '../../live/ui/live_support.dart' show liveStoreProvider;
import '../_contracts.dart';
import '../actions.dart';
import '../logic/home_logic.dart';
import '../logic/poll_util.dart';
import '../state/providers.dart';
import '../widgets/rh_widgets.dart';
import 'stats_sheets.dart';

/// js home.js: what matters to me right now. Order: live banners, payment notice, seasonal card, first-open helper,
/// a game being played, my stat cards (swipe), shortcuts, create tiles, next game.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});
  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> with WidgetsBindingObserver {
  Timer? _pulse;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startPulse();
  }

  /// js _homePulseStart: every 20 s the clock times and elapsed minutes move (no work in the background)
  void _startPulse() {
    _pulse?.cancel();
    _pulse = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPulse();
      if (mounted) setState(() {});
    } else {
      _pulse?.cancel(); // battery: nothing runs while the app is in the background
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pulse?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUidProvider);
    if (me == null) return const SizedBox.shrink();
    final nowMs = ref.read(nowFnProvider)();
    final polls = ref.watch(currentPollsProvider);
    final sessions = ref.watch(currentSessionsProvider);
    final liveSids = ref.watch(liveSidsProvider);
    final next = homeNextGame(polls, sessions, nowMs, liveSids);
    final matches = ref.watch(statMatchesProvider);
    final boards = ref.watch(homeLiveBoardsProvider);
    final cur = ref.watch(currencyProvider);
    final pay = myPaymentSummary(me, sessions, roundTo: cur.roundTo);
    final nextLive = next != null && next.live;
    final gid = ref.watch(currentGroupIdProvider);
    final loading = gid == null || ref.watch(groupMatchesProvider(gid)).isLoading;
    final cards = <Widget>[
      PlayCard(me: me),
      SpendCard(me: me),
      RatingCard(me: me),
      if (ref.watch(homeHealthProvider) != null) const HealthHomeCard(),
      PayCard(pay: pay, symbol: cur.symbol),
    ];
    Widget pad(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: Gs.s4), child: w);
    return ListView(
      key: const PageStorageKey('home'),
      padding: const EdgeInsets.only(bottom: Gs.s5),
      children: [
        pad(PageTitle(icon: 'dashboard', text: context.t('navDashboard'))),
        if (_resumeGame(ref, sessions) case final g?) pad(_ResumeBanner(game: g, onChanged: () => setState(() {}))),
        for (final b in boards) pad(_LiveBanner(board: b)),
        pad(_PayNote(pay: pay, symbol: cur.symbol)),
        pad(const _HwCard()),
        if (matches.isEmpty && !loading) pad(const _StartCard()),
        if (nextLive) pad(NextCard(game: next, nowMs: nowMs)),
        StatStrip(cards: cards),
        const SizedBox(height: Gs.s3),
        pad(const _ShortcutGrid()),
        if (!nextLive) pad(NextCard(game: next, nowMs: nowMs)),
      ],
    );
  }
}

// ----------------------------------------------------------------------------------- live banner, pay note

/// js lsInProgress: a live score still counted on this phone (not over, someone scored, its session still open).
/// A game whose session was ended or cancelled is dropped from the phone.
LiveGame? _resumeGame(WidgetRef ref, List<SessionDoc> sessions) {
  final store = ref.read(liveStoreProvider);
  final g = store.loadGame();
  if (g == null || g.over != null || !(g.sa + g.sb > 0)) return null;
  SessionDoc? ses;
  for (final s in sessions) {
    if (s.id == g.sid) ses = s;
  }
  if (ses == null) return null;
  if (ses.status == 'completed' || ses.status == 'cancelled' || sessionStep(ses) == 3) {
    store.saveGame(null);
    return null;
  }
  return g;
}

/// css .home-live + .home-live-x (web home.js): "Live score in progress", score, Continue, and a X that drops it after asking
class _ResumeBanner extends ConsumerWidget {
  const _ResumeBanner({required this.game, required this.onChanged});
  final LiveGame game;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gs.s2),
      child: Row(children: [
        Expanded(
          child: GsCard(
            key: const ValueKey('resumeBanner'),
            onTap: () => context.push(Routes.livePath(game.sid)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: Gs.s3),
            borderColor: k.primary,
            radius: Gs.rMenu,
            child: Row(children: [
              GsIcon('scoreboard', size: 22, color: k.accent),
              const SizedBox(width: Gs.s3),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.t('lsResume'), style: GsText.bodyMedium.copyWith(color: k.text, fontWeight: FontWeight.w700)),
                  Text('${game.sa} – ${game.sb}', style: GsText.small.copyWith(color: k.textMuted)),
                ]),
              ),
              Text(context.t('lsContinue'), style: GsText.small.copyWith(color: k.accent, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
        GsPressable(
          key: const ValueKey('resumeBannerX'),
          semanticLabel: context.t('cancel'),
          onTap: () async {
            if (await askYes(context, context.t('lsExitConfirm'), danger: true, yes: context.t('confirm'))) {
              await ref.read(liveStoreProvider).saveGame(null);
              onChanged();
            }
          },
          child: SizedBox(width: 44, height: 44, child: Center(child: GsIcon('close', size: 16, color: k.textMuted))),
        ),
      ]),
    );
  }
}

/// css .home-live: card, 1.5px primary border, accent glyph, "Watch" in accent
class _LiveBanner extends ConsumerWidget {
  const _LiveBanner({required this.board});
  final LiveBoardDoc board;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final nameOf = ref.watch(userNameProvider);
    return GsCard(
      key: ValueKey('liveBanner-${board.id}'),
      onTap: () => context.push(Routes.livePath(board.sid.isEmpty ? '_' : board.sid), extra: <String, dynamic>{...board.raw, 'id': board.id}),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: Gs.s3),
      borderColor: k.primary,
      radius: Gs.rMenu,
      child: Row(children: [
        GsIcon('scoreboard', size: 28, color: k.accent),
        const SizedBox(width: Gs.s3),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(board.isTest ? '${context.t('lsLiveNow')} · ${context.t('lsTestBadge')}' : context.t('lsLiveNow'), style: GsText.bodyMedium.copyWith(color: k.text, fontWeight: FontWeight.w700)),
            Text('${board.sa} – ${board.sb} · ${[...board.a, ...board.b].map(nameOf).join(', ')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: GsText.small.copyWith(color: k.textMuted)),
          ]),
        ),
        Text(context.t('lsWatch'), style: GsText.small.copyWith(color: k.accent, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

/// js payBoxHtml: orange "you still owe" notice, or a calm green "waiting for you"
class _PayNote extends ConsumerWidget {
  const _PayNote({required this.pay, required this.symbol});
  final PaySummary pay;
  final String symbol;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owe = PaySummary.sorted(pay.owe), owed = PaySummary.sorted(pay.owed);
    if (owe.isEmpty && owed.isEmpty) return const SizedBox.shrink();
    final k = AppTokens.of(context);
    final nameOf = ref.watch(userNameProvider);
    String names(List<PayGroup> l) => '${l.take(2).map((g) => nameOf(g.uid)).join(', ')}${l.length > 2 ? ' +${l.length - 2}' : ''}';
    final isOwe = owe.isNotEmpty;
    final c = isOwe ? k.orange : k.stSettled;
    final n = isOwe ? pay.oweCount : pay.owedCount;
    return GsCard(
      key: const ValueKey('payNote'),
      onTap: () => context.go('/payments'),
      color: c.withValues(alpha: 0.14),
      borderColor: c.withValues(alpha: 0.6),
      radius: Gs.rMenu,
      padding: const EdgeInsets.all(Gs.s3),
      child: Row(children: [
        GsBadge(count: n, child: GsIcon(isOwe ? 'wallet' : 'users', size: 28, color: c)),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(isOwe ? context.t('payNoteOwe', {'n': n}) : context.t('payNoteWaiting'), style: GsText.small.copyWith(color: k.textMuted)),
            Text('${fmtShortNum(isOwe ? pay.oweTotal : pay.owedTotal)} $symbol', style: TextStyle(color: k.text, fontSize: 22, fontWeight: FontWeight.w800)),
            Text(
              isOwe ? '${context.t('payNoteTo', {'names': names(owe)})}${owed.isNotEmpty ? ' · ${context.t('payNoteAlso', {'amount': '${fmtShortNum(pay.owedTotal)} $symbol'})}' : ''}' : context.t('payNoteFrom', {'names': names(owed)}),
              style: GsText.small.copyWith(color: k.textMuted),
            ),
          ]),
        ),
        Text('${isOwe ? context.t('payNoteCta') : context.t('payNoteCtaOwed')} ›', style: GsText.amount.copyWith(color: c, fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

/// js _hwCard: inside a special theme's date window, offer it once (until tried or hidden)
class _HwCard extends ConsumerStatefulWidget {
  const _HwCard();
  @override
  ConsumerState<_HwCard> createState() => _HwCardState();
}

class _HwCardState extends ConsumerState<_HwCard> {
  static const _marks = {'halloween': '🎃', 'cny': '🏮', 'orbs': '🔮', 'pirate': '🏴‍☠️', 'reaper': '🦋', 'doraemon': '🔔', 'valentine': '💝', 'jujutsu': '👁️'};

  @override
  Widget build(BuildContext context) {
    final prefs = ref.read(sharedPrefsProvider);
    final now = DateTime.fromMillisecondsSinceEpoch(ref.read(nowFnProvider)());
    final sp = Specials.all.where((s) => s.windowFrom != null && s.inWindow(now)).firstOrNull;
    if (sp == null || prefs.getBool('spHidden_${sp.id}') == true) return const SizedBox.shrink();
    final choice = ref.watch(themeChoiceProvider);
    if (choice.special == sp.id) return const SizedBox.shrink();
    final k = AppTokens.of(context);
    void hide() {
      prefs.setBool('spHidden_${sp.id}', true);
      setState(() {});
    }

    return GsCard(
      key: const ValueKey('hwCard'),
      radius: Gs.rMenu,
      padding: const EdgeInsets.all(Gs.s3),
      child: Row(children: [
        Text(_marks[sp.id] ?? '✨', style: const TextStyle(fontSize: 26)),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(context.t('${sp.nameKey}Title'), style: GsText.bodyMedium.copyWith(color: k.text, fontWeight: FontWeight.w700)), Text(context.t('${sp.nameKey}Sub'), style: GsText.small.copyWith(color: k.textMuted))])),
        GsButton(key: const ValueKey('hwGo'), label: context.t('hwGo'), size: GsButtonSize.small, expand: false, onPressed: () {
          hide();
          ref.read(themeChoiceProvider.notifier).setSpecial(sp.id);
        }),
        const SizedBox(width: Gs.s1),
        GsPressable(key: const ValueKey('hwHide'), onTap: hide, semanticLabel: context.t('cancel'), child: Padding(padding: const EdgeInsets.all(Gs.s2), child: GsIcon('close', size: 18, color: k.textMuted))),
      ]),
    );
  }
}

class _StartCard extends ConsumerStatefulWidget {
  const _StartCard();
  @override
  ConsumerState<_StartCard> createState() => _StartCardState();
}

class _StartCardState extends ConsumerState<_StartCard> {
  @override
  Widget build(BuildContext context) {
    final prefs = ref.read(sharedPrefsProvider);
    if (prefs.getBool('onbHidden') == true) return const SizedBox.shrink();
    final k = AppTokens.of(context);
    Widget row(int n, String label, String path) => GsPressable(
          onTap: () => context.go(path),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Gs.s2),
            child: Row(children: [
              Container(width: 24, height: 24, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: k.primary), child: Text('$n', style: GsText.badge.copyWith(color: Colors.white))),
              const SizedBox(width: 10),
              Expanded(child: Text(label, style: GsText.bodyMedium.copyWith(color: k.text))),
              GsIcon('chevron', size: 18, color: k.textMuted),
            ]),
          ),
        );
    return GsCard(
      key: const ValueKey('startCard'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.t('onbTitle'), style: GsText.sheetTitle.copyWith(color: k.text, fontWeight: FontWeight.w800)),
        const SizedBox(height: Gs.s1),
        row(1, context.t('onbS1'), Routes.publicPath(tab: 'games')),
        row(2, context.t('onbS2'), Routes.publicPath(tab: 'buddies')),
        row(3, context.t('onbS3'), '/groups'),
        GsPressable(
          key: const ValueKey('onbHide'),
          onTap: () {
            prefs.setBool('onbHidden', true);
            setState(() {});
          },
          child: Padding(padding: const EdgeInsets.only(top: Gs.s2), child: Center(child: Text(context.t('onbHide'), style: GsText.btnSm.copyWith(color: k.accentText(Theme.of(context).brightness))))),
        ),
      ]),
    );
  }
}

// ----------------------------------------------------------------------------------- stat cards (swipe)

String _up(String s) => hasLao(s) ? s : s.toUpperCase();

/// css .hs-card: gradient card, white text, radius 22. [kind] picks the gradient: play / rating brand, spend blue to teal, pay orange.
enum _HsKind { play, spend, pay, rating, health }

/// css `.hs-play/.hs-spend/.hs-pay/.hs-rating` fixed pairs (styles.css 4653-4657) and the special-theme overrides (5896-6306).
/// Order inside: play, spend, pay, rating.
const _hsSpecial = <String, List<List<int>>>{
  'halloween': [[0xFF7C3AED, 0xFFC2410C], [0xFF4C1D95, 0xFF7C2D12], [0xFF9A3412, 0xFFC2410C], [0xFF3B0764, 0xFF6D28D9]],
  'cny': [[0xFFB91C1C, 0xFF7F1D1D], [0xFF92400E, 0xFF78350F], [0xFFB45309, 0xFF92400E], [0xFF9F1239, 0xFF7F1D1D]],
  'orbs': [[0xFFD97706, 0xFFB45309], [0xFF1D4ED8, 0xFF1E3A8A], [0xFFC2410C, 0xFF9A3412], [0xFF2563EB, 0xFF1D4ED8]],
  'reaper': [[0xFFC2410C, 0xFF7C2D12], [0xFF27272A, 0xFF09090B], [0xFFB45309, 0xFF92400E], [0xFF52525B, 0xFF27272A]],
  'pirate': [[0xFFDC2626, 0xFF991B1B], [0xFF1D4ED8, 0xFF1E3A8A], [0xFFD97706, 0xFFB45309], [0xFF2563EB, 0xFF1D4ED8]],
  'doraemon': [[0xFFE11D48, 0xFF9F1239], [0xFF1D4ED8, 0xFF1E3A8A], [0xFFD97706, 0xFFB45309], [0xFF2563EB, 0xFF1D4ED8]],
  'valentine': [[0xFFE11D48, 0xFF9F1239], [0xFF881337, 0xFF4C0519], [0xFFBE123C, 0xFF9F1239], [0xFFF43F5E, 0xFFBE123C]],
  'jujutsu': [[0xFF6D28D9, 0xFF4C1D95], [0xFF1E1B4B, 0xFF0B0A1E], [0xFF0369A1, 0xFF075985], [0xFF7C3AED, 0xFF5B21B6]],
};

/// The two gradient colours of a stat card (web fixed pairs; the special theme overrides apply in dark mode only).
/// null for the health card (keeps its own look) and for play without an override (palette primary > blue).
List<Color> _hsGradientColors(_HsKind kind, AppTokens k, ThemeChoice choice) {
  final sp = choice.dark && choice.special.isNotEmpty ? _hsSpecial[choice.special] : null;
  List<Color> pair(List<int> v) => [Color(v[0]), Color(v[1])];
  switch (kind) {
    case _HsKind.play:
      return sp != null ? pair(sp[0]) : [k.primary, k.blue];
    case _HsKind.spend:
      return sp != null ? pair(sp[1]) : const [Color(0xFF1E40AF), Color(0xFF0E7490)];
    case _HsKind.pay:
      return sp != null ? pair(sp[2]) : const [Color(0xFF9A3412), Color(0xFFC2410C)];
    case _HsKind.rating:
      return sp != null ? pair(sp[3]) : const [Color(0xFF0F766E), Color(0xFF2563EB)];
    case _HsKind.health:
      const black = Color(0xFF000000);
      return [Color.lerp(k.primary, black, .35)!, Color.lerp(k.blue, k.primary, .3)!];
  }
}

/// A card tells the strip how tall its content is (css: the card is as high as its content, min 150)
class _HsHeight extends Notification {
  const _HsHeight(this.src, this.h);
  final int src;
  final double h;
}

class _Hs extends ConsumerStatefulWidget {
  const _Hs({required this.kind, required this.icon, required this.title, required this.onTap, required this.child});
  final _HsKind kind;
  final String icon;
  final String title;
  final VoidCallback onTap;
  final Widget child;

  @override
  ConsumerState<_Hs> createState() => _HsState();
}

class _HsState extends ConsumerState<_Hs> {
  final _box = GlobalKey();

  void _report() {
    final h = _box.currentContext?.size?.height;
    if (h != null && mounted) _HsHeight(identityHashCode(this), h + 28).dispatch(context);
  }

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final choice = ref.watch(themeChoiceProvider);
    final c = _hsGradientColors(widget.kind, k, choice);
    WidgetsBinding.instance.addPostFrameCallback((_) => _report());
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: GsPressable(
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: c), borderRadius: BorderRadius.circular(22), boxShadow: k.cardShadow),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Colors.white),
            // centred when it fits; never an overflow stripe when a long translation does not
            child: LayoutBuilder(
              builder: (context, cs) => SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: cs.maxHeight),
                  child: Column(key: _box, mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      GsIcon(widget.icon, size: 16, color: Colors.white),
                      const SizedBox(width: Gs.s2),
                      Expanded(child: Text(_up(widget.title), maxLines: 1, overflow: TextOverflow.ellipsis, style: GsText.cardTitle.copyWith(color: Colors.white, letterSpacing: hasLao(widget.title) ? 0 : 1))),
                    ]),
                    const SizedBox(height: Gs.s2),
                    widget.child,
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// css .hs-big 24/700 (Batch 4), .hs-big small 12/500, .hs-row 13/600
const _hsBig = TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: Colors.white, height: 1.15);
const _hsSmall = TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Colors.white);
const _hsRow = TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white);

/// js _homePlayCard: games this month, my last results as dots, rating and win rate
class PlayCard extends ConsumerWidget {
  const PlayCard({super.key, required this.me});
  final String me;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final e = ref.watch(statsEngineProvider);
    final p = e.elo.players[me];
    final games = e.formStrip(me, 5);
    final sm = e.statsFor(me, 'month');
    final delta = p != null && p.monthStart != null ? jsRound(p.rating - p.monthStart!).toInt() : 0;
    return _Hs(
      kind: _HsKind.play,
      icon: 'shuttle',
      title: context.t('homePlay'),
      onTap: () => context.go('/stats'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(text: '${sm.played} ', style: _hsBig, children: [TextSpan(text: context.t('homeGamesMonth'), style: _hsSmall)])),
        const SizedBox(height: Gs.s2),
        games.isEmpty
            ? Text(context.t('gamesEmpty'), style: _hsSmall)
            : Row(children: [
                for (final g in games)
                  Container(
                    key: ValueKey('dot-${g.m.id}'),
                    margin: const EdgeInsets.only(right: Gs.s1),
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: g.won ? Colors.white : Colors.white.withValues(alpha: .3)),
                    child: Text(g.won ? context.t('winShort') : context.t('lossShort'), style: TextStyle(color: g.won ? k.primary : Colors.white, fontSize: 12, fontWeight: FontWeight.w700, height: 1)),
                  ),
              ]),
        const SizedBox(height: Gs.s3),
        Wrap(spacing: 14, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            const GsIcon('ranking', size: 18, color: Colors.white),
            const SizedBox(width: Gs.s1),
            Text('${e.elo.ratingText(me)}${delta != 0 ? ' ${delta > 0 ? '+' : ''}$delta' : ''}', style: _hsRow),
          ]),
          if (sm.winRate != null)
            Row(mainAxisSize: MainAxisSize.min, children: [
              const GsIcon('medal', size: 18, color: Colors.white),
              const SizedBox(width: Gs.s1),
              Text('${sm.winRate}% ${context.t('homeWinRate')}', style: _hsRow),
            ]),
        ]),
      ]),
    );
  }
}

/// js _homeSpendCard: this year's total, a small bar per month, my share
class SpendCard extends ConsumerWidget {
  const SpendCard({super.key, required this.me});
  final String me;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.fromMillisecondsSinceEpoch(ref.read(nowFnProvider)());
    final cur = ref.watch(currencyProvider);
    final sessions = ref.watch(currentSessionsProvider);
    final sums = spendByMonth(sessions, me, now.year, now.month - 1, roundTo: cur.roundTo);
    var total = 0.0, mine = 0.0, max = 0.0;
    for (final s in sums) {
      total += s.grand;
      mine += s.mine;
      if (s.grand > max) max = s.grand;
    }
    final shown = sums.length > 4 ? sums.sublist(sums.length - 4) : sums;
    final first = sums.length - shown.length;
    return _Hs(
      kind: _HsKind.spend,
      icon: 'bill',
      title: context.t('homeSpending'),
      onTap: () => context.go(Routes.dashboardPath(tab: 'spending')),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(text: '${fmtShortNum(total)} ${cur.symbol} ', style: _hsBig, children: [TextSpan(text: '${now.year}', style: _hsSmall)])),
        Text('${context.t('homeShare')} ${fmtShortNum(mine)} ${cur.symbol}', style: _hsSmall),
        const SizedBox(height: Gs.s3),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < shown.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox(
                    height: 44,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                    widthFactor: .7,
                    child: Container(
                      height: 44 * (max > 0 ? ((shown[i].grand / max * 100).round().clamp(4, 100)) : 4) / 100,
                      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.white, Colors.white.withValues(alpha: .55)]), borderRadius: const BorderRadius.vertical(top: Radius.circular(4))),
                    ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(monthShortOf(first + i, lang: context.lang), maxLines: 1, style: _hsSmall),
                ]),
              ),
            ],
          ],
        ),
      ]),
    );
  }
}

/// js _homeRatingCard: my number and how it moved
/// Web homeHealthCardHtml: this month in minutes, one bar per week (current week brightest); opens Health on Month
class HealthHomeCard extends ConsumerWidget {
  const HealthHomeCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final h = ref.watch(homeHealthProvider);
    if (h == null) return const SizedBox.shrink();
    final top = h.weeks.fold<num>(0, (a, w) => w.min > a ? w.min : a);
    final m = top == 0 ? 1 : top;
    String hmm(int min) => '${min ~/ 60}:${(min % 60).toString().padLeft(2, '0')}';
    return _Hs(
      kind: _HsKind.health,
      icon: 'chart',
      title: context.t('healthTitle'),
      onTap: () => context.push('/health?k=month'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(text: '${hmm(h.totalMin)} ', style: _hsBig, children: [TextSpan(text: context.t('healthThisMonth'), style: _hsSmall)])),
        const SizedBox(height: Gs.s2),
        SizedBox(
          height: 48,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final w in h.weeks)
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Container(width: 14, height: (w.min > 0 ? 6 : 3) + (w.min / m) * 24, decoration: BoxDecoration(color: Colors.white.withValues(alpha: w.now ? 1 : .55), borderRadius: BorderRadius.circular(3))),
                  const SizedBox(height: 2),
                  Text(context.t('healthWeekShort', {'n': w.n}), style: _hsSmall.copyWith(fontSize: 10, height: 1)),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: Gs.s1),
        Text('${h.hasKcal ? '${h.kcal} ${context.t('healthKcalUnit')} · ' : ''}${h.sessions} ${context.t('healthSessions')}', style: _hsSmall),
      ]),
    );
  }
}

class RatingCard extends ConsumerWidget {
  const RatingCard({super.key, required this.me});
  final String me;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = ref.watch(statsEngineProvider);
    final p = e.elo.players[me];
    final hist = p?.history ?? const <RatingPoint>[];
    final vals = [for (final h in hist.length > 12 ? hist.sublist(hist.length - 12) : hist) h.r];
    final delta = p != null && p.monthStart != null ? jsRound(p.rating - p.monthStart!).toInt() : 0;
    final best = hist.isNotEmpty ? hist.map((h) => h.r).reduce((a, b) => a > b ? a : b) : e.elo.ratingOf(me).toDouble();
    return _Hs(
      kind: _HsKind.rating,
      icon: 'ranking',
      title: context.t('homeRating'),
      onTap: () => showProgressSheet(context, ref, me),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(text: e.elo.ratingText(me), style: _hsBig, children: [if (delta != 0) TextSpan(text: '  ${delta > 0 ? '▲ +' : '▼ '}$delta', style: _hsSmall.copyWith(fontWeight: FontWeight.w700))])),
        if (vals.length > 1)
          // css .hs-spark: width 100%, height auto (viewBox 232 x 76), max 76, margin-top 6
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: LayoutBuilder(builder: (context, cs) {
              final hh = (cs.maxWidth * 76 / 232).clamp(0.0, 76.0);
              return SizedBox(key: const ValueKey('ratingChart'), height: hh, width: cs.maxWidth, child: CustomPaint(painter: _WhiteSpark(vals)));
            }),
          )
        else
          const SizedBox(height: Gs.s3),
        Wrap(spacing: Gs.s3, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            const GsIcon('crown', size: 16, color: Colors.white),
            const SizedBox(width: Gs.s1),
            Text('${context.t('homeBest')} ${p != null && p.comp > 0 ? jsRound(best).toInt() : '–'}', style: _hsSmall),
          ]),
          Row(mainAxisSize: MainAxisSize.min, children: [
            const GsIcon('court', size: 16, color: Colors.white),
            const SizedBox(width: Gs.s1),
            Text('${e.statsFor(me, 'all').played} ${context.t('gamesWord')}', style: _hsSmall),
          ]),
        ]),
      ]),
    );
  }
}

/// web `_homeRatingCard` svg (viewBox -6 -6 232 76): area under the line, dashed line at the start rating, a dot per game,
/// the last one ringed. Strokes keep their pixel width (vector-effect: non-scaling-stroke); dots scale with the box.
class _WhiteSpark extends CustomPainter {
  _WhiteSpark(this.vals);
  final List<double> vals;
  static const double w = 220, h = 64;
  @override
  void paint(Canvas canvas, Size size) {
    final lo = [...vals, ratingStart].reduce((a, b) => a < b ? a : b) - 6, hi = [...vals, ratingStart].reduce((a, b) => a > b ? a : b) + 6;
    final sc = size.width / (w + 12);
    Offset pt(double x, double y) => Offset((x + 6) * sc, (y + 6) * sc);
    double yOf(double v) => h - (v - lo) / (hi - lo) * h;
    Offset at(int i) => pt(i * w / (vals.length - 1), yOf(vals[i]));
    final last = vals.length - 1;
    // dashed start-rating line (stroke 1, rgba .55, dash 3 3)
    final by = yOf(ratingStart);
    final base = Paint()..color = Colors.white.withValues(alpha: .55)..style = PaintingStyle.stroke..strokeWidth = 1;
    var x = 0.0;
    while (x < w * sc) {
      canvas.drawLine(Offset(6 * sc + x, (by + 6) * sc), Offset(6 * sc + (x + 3).clamp(0, w * sc), (by + 6) * sc), base);
      x += 6;
    }
    final line = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < vals.length; i++) {
      line.lineTo(at(i).dx, at(i).dy);
    }
    final area = Path.from(line)
      ..lineTo(pt(w, h).dx, pt(w, h).dy)
      ..lineTo(pt(0, h).dx, pt(0, h).dy)
      ..close();
    canvas.drawPath(area, Paint()..color = Colors.white.withValues(alpha: .22));
    canvas.drawPath(line, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round);
    final dot = Paint()..color = Colors.white.withValues(alpha: .85);
    for (var i = 0; i < last; i++) {
      canvas.drawCircle(at(i), 2.4 * sc, dot);
    }
    canvas.drawCircle(at(last), 6 * sc, Paint()..color = Colors.white.withValues(alpha: .6)..style = PaintingStyle.stroke..strokeWidth = 1.5);
    canvas.drawCircle(at(last), 3.4 * sc, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_WhiteSpark old) => old.vals != vals;
}

/// js _homePayCard: what I owe and what others owe me
class PayCard extends StatelessWidget {
  const PayCard({super.key, required this.pay, required this.symbol});
  final PaySummary pay;
  final String symbol;
  @override
  Widget build(BuildContext context) {
    return _Hs(
      kind: _HsKind.pay,
      icon: 'wallet',
      title: context.t('homePayments'),
      onTap: () => context.go('/payments'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (pay.oweTotal > 0)
          Text.rich(TextSpan(text: '${fmtShortNum(pay.oweTotal)} $symbol ', style: _hsBig, children: [TextSpan(text: context.t('homeYouOwe'), style: _hsSmall)]))
        else
          Row(children: [const GsIcon('check', size: 28, color: Colors.white), const SizedBox(width: 6), Text(context.t('homeAllPaid'), style: _hsRow)]),
        const SizedBox(height: Gs.s3),
        Row(children: [const GsIcon('users', size: 18, color: Colors.white), const SizedBox(width: Gs.s1), Flexible(child: Text('${context.t('homeOwedToYou')} ${fmtShortNum(pay.owedTotal)} $symbol', maxLines: 1, overflow: TextOverflow.ellipsis, style: _hsRow))]),
      ]),
    );
  }
}

/// The swipe strip with dots; slides on by itself every 3 s, a touch pauses it 8 s; waits in the background and
/// stays still when the phone asks for reduced motion (js _homeSlideStart)
class StatStrip extends StatefulWidget {
  const StatStrip({super.key, required this.cards});
  final List<Widget> cards;
  @override
  State<StatStrip> createState() => _StatStripState();
}

class _StatStripState extends State<StatStrip> with WidgetsBindingObserver {
  PageController? _ctl;
  Timer? _timer;
  DateTime _hold = DateTime.fromMillisecondsSinceEpoch(0);
  int _page = 0;
  bool _foreground = true;
  double _h = 150;
  final _heights = <int, double>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _tick());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) => _foreground = s == AppLifecycleState.resumed;

  void _tick() {
    final c = _ctl;
    if (!mounted || !_foreground || DateTime.now().isBefore(_hold) || c == null || !c.hasClients) return;
    if (MediaQuery.of(context).disableAnimations) return;
    final n = widget.cards.length;
    if (n < 2) return;
    c.animateToPage((_page + 1) % n, duration: const Duration(milliseconds: 400), curve: Curves.easeOut);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _ctl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return LayoutBuilder(builder: (context, c) {
      // css .hs-card: width min(240px, 76vw), 10 gap; the first card sits 10 from the edge
      const lead = 10.0;
      final page = (c.maxWidth * .76).clamp(0.0, 240.0) + 10;
      final fraction = (page / (c.maxWidth - lead)).clamp(0.3, 1.0);
      if (_ctl == null || (_ctl!.viewportFraction - fraction).abs() > .001) {
        _ctl?.dispose();
        _ctl = PageController(viewportFraction: fraction, initialPage: _page);
      }
      return Column(children: [
        SizedBox(
          key: const ValueKey('homeStrip'),
          height: _h,
          child: Listener(
            onPointerDown: (_) => _hold = DateTime.now().add(const Duration(seconds: 8)),
            child: Padding(
              padding: const EdgeInsets.only(left: lead),
              child: NotificationListener<_HsHeight>(
                onNotification: (n) {
                  _heights[n.src] = n.h;
                  final nh = _heights.values.fold<double>(150, (a, b) => b > a ? b : a).ceilToDouble();
                  if (nh != _h) setState(() => _h = nh);
                  return true;
                },
                child: PageView(controller: _ctl, padEnds: false, clipBehavior: Clip.none, onPageChanged: (i) => setState(() => _page = i), children: widget.cards),
              ),
            ),
          ),
        ),
        const SizedBox(height: Gs.s2),
        Row(key: const ValueKey('homeStripDots'), mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < widget.cards.length; i++) Container(margin: const EdgeInsets.symmetric(horizontal: 3), width: i == _page ? 18 : 7, height: 7, decoration: BoxDecoration(color: i == _page ? k.primary : k.border, borderRadius: BorderRadius.circular(4))),
        ]),
      ]);
    });
  }
}

// ----------------------------------------------------------------------------------- shortcuts

/// css .home-sc / .home-new: glass tile, big icon over a label
class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.label, required this.color, required this.onTap, required this.tileKey, required this.height, required this.iconSize});
  final String icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final String tileKey;
  final double height;
  final double iconSize;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: GsPressable(
        key: ValueKey('tile-$tileKey'),
        onTap: onTap,
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(color: k.card.withValues(alpha: dark ? .06 : .6), borderRadius: BorderRadius.circular(Gs.rLg), border: Border.all(color: k.border, width: Gs.bw)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            GsMenuIcon(icon, visual: iconSize, color: color),
            const SizedBox(height: Gs.s2),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600).copyWith(color: k.text)),
          ]),
        ),
      ),
    );
  }
}

class _ShortcutGrid extends ConsumerWidget {
  const _ShortcutGrid();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    Widget big(String icon, String label, Color c, VoidCallback on, String key) => _Tile(icon: icon, label: label, color: c, onTap: on, tileKey: key, height: 92, iconSize: 50);
    Widget small(String icon, String label, Color c, VoidCallback on, String key) => _Tile(icon: icon, label: label, color: c, onTap: on, tileKey: key, height: 79, iconSize: 40);
    const gap = SizedBox(width: 10);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        big('court', context.t('homeShortCourt'), k.primary, () => context.go(Routes.publicPath(tab: 'games')), 'court'),
        gap,
        big('friends', context.t('homeShortFriends'), k.blue, () => context.go(Routes.publicPath(tab: 'buddies')), 'friends'),
        gap,
        big('market', context.t('homeMarket'), k.orange, () => context.go(Routes.publicPath(tab: 'market')), 'market'),
      ]),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 0, 8),
        child: Row(children: [
          Container(width: 14, height: 14, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: k.primary.withValues(alpha: .6)), child: const GsIcon('plus', size: 10, color: Colors.white)),
          const SizedBox(width: Gs.s2),
          Text(_up(context.t('homeCreate')), style: GsText.cardTitle.copyWith(color: k.textSecondary, letterSpacing: hasLao(context.t('homeCreate')) ? 0 : 1.5)),
        ]),
      ),
      Row(children: [
        small('poll', context.t('homeVote'), k.blue, () => context.push('/poll-create'), 'vote'),
        const SizedBox(width: 8),
        small('game', context.t('homeShortPlay'), k.primary, () => context.push('/session-create'), 'play'),
        const SizedBox(width: 8),
        small('score', context.t('homeShortScore'), k.orange, () => homeAddScore(context, ref), 'score'),
        const SizedBox(width: 8),
        small('live', context.t('homeShortLive'), k.red, () => openLiveScore(context, ref), 'live'),
      ]),
    ]);
  }
}

// ----------------------------------------------------------------------------------- next game

/// People: avatar + first name, up to [max] then +n (js peopleHtml). [onGradient] = white text for the gradient card.
class PeopleRow extends ConsumerWidget {
  const PeopleRow(this.uids, {super.key, this.size = 24, this.max = 6, this.onGradient = false});
  final List<String> uids;
  final double size;
  final int max;
  final bool onGradient;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final nameOf = ref.watch(userNameProvider);
    final fg = onGradient ? Colors.white : k.text;
    final shown = uids.take(max).toList();
    return Wrap(spacing: 12, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
      for (final u in shown)
        Row(mainAxisSize: MainAxisSize.min, children: [
          RhAvatar(u, size: size),
          const SizedBox(width: 6),
          Text(nameOf(u), maxLines: 1, style: GsText.body.copyWith(color: fg, fontWeight: FontWeight.w500)),
        ]),
      if (uids.length > max)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: onGradient ? Colors.white.withValues(alpha: .22) : k.chipBg, borderRadius: BorderRadius.circular(Gs.rPill)),
          child: Text('+${uids.length - max}', style: GsText.small.copyWith(color: onGradient ? Colors.white : k.textMuted, fontWeight: FontWeight.w700)),
        ),
    ]);
  }
}

/// js voteBarHtml; [onGradient] = the white version of the gradient card (.home-next .vote-bar)
class VoteBar extends StatelessWidget {
  const VoteBar({super.key, required this.inN, required this.outN, this.need = 0, this.onGradient = false});
  final int inN;
  final int outN;
  final int need;
  final bool onGradient;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final empty = inN + outN == 0;
    final okC = onGradient ? Colors.white : k.stSettled;
    final noC = onGradient ? Colors.white : k.red;
    final mutedC = onGradient ? Colors.white : k.textMuted;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(
          height: 8,
          child: ColoredBox(
            color: onGradient ? Colors.white.withValues(alpha: .25) : Colors.transparent,
            child: Row(children: [
              if (inN > 0) Expanded(flex: inN, child: ColoredBox(color: okC)),
              if (outN > 0) Expanded(flex: outN, child: ColoredBox(color: onGradient ? Colors.white.withValues(alpha: .45) : k.red.withValues(alpha: 0.7))),
              if (empty) Expanded(child: ColoredBox(color: onGradient ? Colors.transparent : k.chipBg)),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 4),
      Row(children: [
        GsIcon('check', size: 14, color: okC),
        Text(' $inN', style: GsText.small.copyWith(color: okC, fontWeight: FontWeight.w700)),
        if (outN > 0) ...[const SizedBox(width: 10), GsIcon('close', size: 14, color: noC), Text(' $outN', style: GsText.small.copyWith(color: noC, fontWeight: FontWeight.w700))],
        if (need > 0) ...[const SizedBox(width: 10), Text(context.t('pollNeed', {'n': need}), style: GsText.small.copyWith(color: mutedC))],
      ]),
    ]);
  }
}

/// js _homeNextCard: the soonest game I can act on: a game being played now, an open vote or a session coming up
class NextCard extends ConsumerWidget {
  const NextCard({super.key, required this.game, required this.nowMs});
  final NextGame? game;
  final int nowMs;

  Widget _white(String label, VoidCallback onTap, {Key? key, String? icon, bool outlined = false}) => _NextButton(key: key, label: label, onTap: onTap, icon: icon, outlined: outlined);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final g = game;
    if (g == null) {
      return GsCard(
        key: const ValueKey('nextEmpty'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [GsIcon('sessions', size: 20, color: k.accent), const SizedBox(width: Gs.s2), Text(_up(context.t('homeNextGame')), style: GsText.cardTitle.copyWith(color: k.textSecondary, letterSpacing: hasLao(context.t('homeNextGame')) ? 0 : 1.5))]),
          Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(context.t('homeNoNext'), style: GsText.body.copyWith(color: k.textMuted))),
          GsButton(key: const ValueKey('nextVote'), onPressed: () => context.push('/poll-create'), icon: 'vote', label: context.t('homeVote')),
        ]),
      );
    }
    final live = g.live;
    final nameOf = ref.watch(userNameProvider);
    final boards = ref.watch(activeBoardsProvider);
    final w = g.window;
    const wText = TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600);
    Widget tag(Widget inner) => Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: Colors.white.withValues(alpha: .22), borderRadius: BorderRadius.circular(Gs.rPill)), child: inner);
    final tagText = TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: hasLao(context.t('homeGame')) ? 0 : .5);
    final tagW = live
        ? tag(Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: k.red)),
            const SizedBox(width: 6),
            Text('${context.t('momLive')}${w != null && w.timed ? ' · ${elapsedText(nowMs - w.start, (key, [v]) => context.t(key, v))}' : ''}', key: const ValueKey('nextLiveTag'), style: tagText),
          ]))
        : tag(Row(mainAxisSize: MainAxisSize.min, children: [
            if (g.kind != 'poll') ...[const GsIcon('shuttle', size: 16, color: Colors.white), const SizedBox(width: 6)],
            Text(_up(g.kind == 'poll' ? context.t('homeVote') : context.t('homeGame')), style: tagText),
          ]));
    final titleKey = live ? 'momPlayingNow' : 'homeNextGame';
    final children = <Widget>[
      Row(children: [
        GsIcon.auto('calendar', size: 18),
        const SizedBox(width: Gs.s3),
        Expanded(child: Text(_up(context.t(titleKey)), maxLines: 1, overflow: TextOverflow.ellipsis, style: GsText.cardTitle.copyWith(color: Colors.white, letterSpacing: hasLao(context.t(titleKey)) ? 0 : 1.5))),
        tagW,
      ]),
      const SizedBox(height: Gs.s3),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        CalPage(g.date, onGradient: true),
        const SizedBox(width: Gs.s3),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [GsIcon.auto('clock', size: 19), const SizedBox(width: Gs.s3), Text(g.time.isEmpty ? '–' : g.time, style: wText)]),
          const SizedBox(height: Gs.s2),
          Row(children: [GsIcon.auto('pin', size: 19), const SizedBox(width: Gs.s3), Expanded(child: Text(g.court.isEmpty ? '–' : g.court, maxLines: 1, overflow: TextOverflow.ellipsis, style: wText))]),
        ])),
      ]),
      const SizedBox(height: Gs.s3),
    ];
    Widget count(int n) => Row(children: [GsIcon.auto('users', size: 19), const SizedBox(width: Gs.s3), Text('$n', style: wText)]);
    if (g.kind == 'poll') {
      final np = NormPoll.of(g.poll!);
      final inUids = np.uidsFor(0), all = np.responses.length;
      children.addAll([
        VoteBar(inN: inUids.length, outN: all - inUids.length, onGradient: true),
        const SizedBox(height: Gs.s2),
        count(inUids.length),
        const SizedBox(height: Gs.s2),
        PeopleRow(inUids, onGradient: true),
        const SizedBox(height: Gs.s3),
        _white(context.t('homeVoteNow'), () => context.go('/polls'), key: const ValueKey('nextVoteNow')),
      ]);
    } else if (live) {
      final bd = boards.where((b) => b.sid == g.id).firstOrNull;
      if (bd != null) {
        const big = TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800);
        children.addAll([
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [Text('${bd.sa}', style: big), Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text('–', style: big.copyWith(fontWeight: FontWeight.w500))), Text('${bd.sb}', style: big)]),
          Text('${bd.a.map(nameOf).join(' & ')}  vs  ${bd.b.map(nameOf).join(' & ')}', textAlign: TextAlign.center, style: GsText.sheetBody.copyWith(color: Colors.white)),
        ]);
      } else {
        children.addAll([count(g.session!.players.length), const SizedBox(height: Gs.s2), PeopleRow(g.session!.players, onGradient: true)]);
      }
      children.addAll([
        const SizedBox(height: Gs.s3),
        Row(children: [
          Expanded(child: _white(context.t(bd != null ? 'lsWatch' : 'lsTitle'), () => context.push(Routes.livePath(g.id)), key: const ValueKey('nextLive'), icon: 'scoreboard')),
          const SizedBox(width: Gs.s2),
          Expanded(child: _white(context.t('homeAddScore'), () => context.go(Routes.sessionPath(g.id, tab: 'games')), key: const ValueKey('nextAddScore'), icon: 'plus', outlined: true)),
        ]),
      ]);
    } else {
      children.addAll([
        count(g.session!.players.length),
        const SizedBox(height: Gs.s2),
        PeopleRow(g.session!.players, onGradient: true),
        const SizedBox(height: Gs.s3),
        _white(context.t('homeOpen'), () => context.go(Routes.sessionPath(g.id)), key: const ValueKey('nextOpen')),
      ]);
    }
    return Container(
      key: ValueKey('next-${g.key}'),
      margin: const EdgeInsets.only(bottom: Gs.s3),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(gradient: GsGradients.brand(k), borderRadius: BorderRadius.circular(22), boxShadow: k.cardShadow),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

/// White button on the gradient card (css .home-next .btn-next)
class _NextButton extends StatelessWidget {
  const _NextButton({super.key, required this.label, required this.onTap, this.icon, this.outlined = false});
  final String label;
  final VoidCallback onTap;
  final String? icon;
  final bool outlined;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final fg = outlined ? Colors.white : k.primary;
    return GsPressable(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: Gs.btnH),
        padding: const EdgeInsets.all(Gs.s3),
        decoration: BoxDecoration(color: outlined ? Colors.transparent : Colors.white, borderRadius: BorderRadius.circular(Gs.rMd), border: outlined ? Border.all(color: Colors.white.withValues(alpha: .7), width: Gs.bw) : null),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (icon != null) ...[GsIcon(icon!, size: 16, color: fg), const SizedBox(width: 6)],
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: GsText.btn.copyWith(color: fg))),
        ]),
      ),
    );
  }
}
