import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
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
    final k = AppTokens.of(context);
    final me = ref.watch(currentUidProvider);
    if (me == null) return const SizedBox.shrink();
    final nowMs = ref.read(nowFnProvider)();
    final polls = ref.watch(currentPollsProvider);
    final sessions = ref.watch(currentSessionsProvider);
    final liveSids = ref.watch(liveSidsProvider);
    final next = homeNextGame(polls, sessions, nowMs, liveSids);
    final matches = ref.watch(statMatchesProvider);
    final boards = ref.watch(activeBoardsProvider);
    final cur = ref.watch(currencyProvider);
    final pay = myPaymentSummary(me, sessions, roundTo: cur.roundTo);
    final nextLive = next != null && next.live;
    final gid = ref.watch(currentGroupIdProvider);
    final loading = gid == null || ref.watch(groupMatchesProvider(gid)).isLoading;
    final cards = <Widget>[
      PlayCard(me: me),
      SpendCard(me: me),
      RatingCard(me: me),
      PayCard(pay: pay, symbol: cur.symbol),
    ];
    return ListView(
      key: const PageStorageKey('home'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Padding(padding: const EdgeInsets.only(bottom: 10), child: Row(children: [Icon(rhIcon('dashboard'), color: k.text), const SizedBox(width: 8), Text(context.t('navDashboard'), style: TextStyle(color: k.text, fontSize: 22, fontWeight: FontWeight.w800))])),
        for (final b in boards) _LiveBanner(board: b),
        _PayNote(pay: pay, symbol: cur.symbol),
        const _HwCard(),
        if (matches.isEmpty && !loading) const _StartCard(),
        if (nextLive) NextCard(game: next, nowMs: nowMs),
        StatStrip(cards: cards),
        const SizedBox(height: 12),
        const _ShortcutGrid(),
        if (!nextLive) NextCard(game: next, nowMs: nowMs),
      ],
    );
  }
}

// ----------------------------------------------------------------------------------- live banner, pay note

class _LiveBanner extends ConsumerWidget {
  const _LiveBanner({required this.board});
  final LiveBoardDoc board;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final nameOf = ref.watch(userNameProvider);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: k.card,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: ValueKey('liveBanner-${board.id}'),
          borderRadius: BorderRadius.circular(14),
          onTap: () => context.push(Routes.livePath(board.sid)),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: k.red.withValues(alpha: 0.6))),
            child: Row(children: [
              Icon(rhIcon('scoreboard'), color: k.red),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.t('lsLiveNow'), style: TextStyle(color: k.text, fontWeight: FontWeight.w800)),
                  Text('${board.sa} – ${board.sb} · ${[...board.a, ...board.b].map(nameOf).join(', ')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: k.textMuted, fontSize: 12)),
                ]),
              ),
              Text(context.t('lsWatch'), style: TextStyle(color: k.accent, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      ),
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: c.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: const ValueKey('payNote'),
          borderRadius: BorderRadius.circular(14),
          onTap: () => context.go('/payments'),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: c.withValues(alpha: 0.6))),
            child: Row(children: [
              Badge(label: Text('$n'), child: Icon(isOwe ? rhIcon('wallet') : rhIcon('users'), size: 24, color: c)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(isOwe ? context.t('payNoteOwe', {'n': n}) : context.t('payNoteWaiting'), style: TextStyle(color: k.textMuted, fontSize: 12)),
                  Text('${fmtShortNum(isOwe ? pay.oweTotal : pay.owedTotal)} $symbol', style: TextStyle(color: k.text, fontSize: 22, fontWeight: FontWeight.w800)),
                  Text(
                    isOwe ? '${context.t('payNoteTo', {'names': names(owe)})}${owed.isNotEmpty ? ' · ${context.t('payNoteAlso', {'amount': '${fmtShortNum(pay.owedTotal)} $symbol'})}' : ''}' : context.t('payNoteFrom', {'names': names(owed)}),
                    style: TextStyle(color: k.textMuted, fontSize: 12),
                  ),
                ]),
              ),
              Text('${isOwe ? context.t('payNoteCta') : context.t('payNoteCtaOwed')} ›', style: TextStyle(color: c, fontWeight: FontWeight.w800)),
            ]),
          ),
        ),
      ),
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

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        key: const ValueKey('hwCard'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: k.border)),
        child: Row(children: [
          Text(_marks[sp.id] ?? '✨', style: const TextStyle(fontSize: 26)),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(context.t('${sp.nameKey}Title'), style: TextStyle(color: k.text, fontWeight: FontWeight.w800)), Text(context.t('${sp.nameKey}Sub'), style: TextStyle(color: k.textMuted, fontSize: 12))])),
          FilledButton(
            key: const ValueKey('hwGo'),
            onPressed: () {
              hide();
              ref.read(themeChoiceProvider.notifier).setSpecial(sp.id);
            },
            child: Text(context.t('hwGo')),
          ),
          IconButton(key: const ValueKey('hwHide'), tooltip: context.t('cancel'), onPressed: hide, icon: const Icon(Icons.close, size: 18)),
        ]),
      ),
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
    Widget row(int n, String label, String path) => InkWell(
          onTap: () => context.go(path),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [CircleAvatar(radius: 12, backgroundColor: k.primary, child: Text('$n', style: const TextStyle(color: Colors.white, fontSize: 12))), const SizedBox(width: 10), Expanded(child: Text(label, style: TextStyle(color: k.text))), const Icon(Icons.chevron_right)]),
          ),
        );
    return RhCard(
      key: const ValueKey('startCard'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.t('onbTitle'), style: TextStyle(color: k.text, fontWeight: FontWeight.w800, fontSize: 16)),
        row(1, context.t('onbS1'), Routes.publicPath(tab: 'games')),
        row(2, context.t('onbS2'), Routes.publicPath(tab: 'buddies')),
        row(3, context.t('onbS3'), '/groups'),
        TextButton(
          key: const ValueKey('onbHide'),
          onPressed: () {
            prefs.setBool('onbHidden', true);
            setState(() {});
          },
          child: Text(context.t('onbHide')),
        ),
      ]),
    );
  }
}

// ----------------------------------------------------------------------------------- stat cards (swipe)

class _Hs extends StatelessWidget {
  const _Hs({required this.icon, required this.title, required this.onTap, required this.child});
  final String icon;
  final String title;
  final VoidCallback onTap;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Material(
        color: k.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: k.border)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [Icon(rhIcon(icon), size: 16, color: k.accent), const SizedBox(width: 6), Expanded(child: Text(title, style: TextStyle(color: k.textSecondary, fontWeight: FontWeight.w700, fontSize: 13)))]),
              const SizedBox(height: 8),
              Expanded(child: child),
            ]),
          ),
        ),
      ),
    );
  }
}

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
      icon: 'court',
      title: context.t('homePlay'),
      onTap: () => context.go('/stats'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(text: '${sm.played} ', style: TextStyle(color: k.text, fontSize: 30, fontWeight: FontWeight.w800), children: [TextSpan(text: context.t('homeGamesMonth'), style: TextStyle(color: k.textMuted, fontSize: 12, fontWeight: FontWeight.w500))])),
        const SizedBox(height: 6),
        games.isEmpty
            ? Text(context.t('gamesEmpty'), style: TextStyle(color: k.textMuted, fontSize: 13))
            : Row(children: [
                for (final g in games)
                  Container(
                    key: ValueKey('dot-${g.m.id}'),
                    margin: const EdgeInsets.only(right: 5),
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: (g.won ? k.stSettled : k.red).withValues(alpha: 0.2)),
                    child: Text(g.won ? context.t('winShort') : context.t('lossShort'), style: TextStyle(color: g.won ? k.stSettled : k.red, fontSize: 11, fontWeight: FontWeight.w800)),
                  ),
              ]),
        const Spacer(),
        Row(children: [
          Icon(rhIcon('chart'), size: 18, color: k.accent),
          const SizedBox(width: 4),
          Text('${e.elo.ratingText(me)}${delta != 0 ? ' ${delta > 0 ? '+' : ''}$delta' : ''}', style: TextStyle(color: k.text, fontWeight: FontWeight.w700)),
          const SizedBox(width: 14),
          if (sm.winRate != null) ...[Icon(rhIcon('medal'), size: 18, color: k.accent), const SizedBox(width: 4), Flexible(child: Text('${sm.winRate}% ${context.t('homeWinRate')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: k.text, fontWeight: FontWeight.w700)))],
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
    final k = AppTokens.of(context);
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
      icon: 'bill',
      title: context.t('homeSpending'),
      onTap: () => context.go(Routes.dashboardPath(tab: 'spending')),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(text: '${fmtShortNum(total)} ${cur.symbol} ', style: TextStyle(color: k.text, fontSize: 26, fontWeight: FontWeight.w800), children: [TextSpan(text: '${now.year}', style: TextStyle(color: k.textMuted, fontSize: 12, fontWeight: FontWeight.w500))])),
        Text('${context.t('homeShare')} ${fmtShortNum(mine)} ${cur.symbol}', style: TextStyle(color: k.textMuted, fontSize: 13)),
        const Spacer(),
        SizedBox(
          height: 52,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < shown.length; i++)
              Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Container(width: 18, height: 8 + 28 * (max > 0 ? (shown[i].grand / max) : 0), decoration: BoxDecoration(color: k.accent.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(4))),
                  Text(monthShortOf(first + i, lang: context.lang), maxLines: 1, style: TextStyle(color: k.textMuted, fontSize: 11)),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// js _homeRatingCard: my number and how it moved
class RatingCard extends ConsumerWidget {
  const RatingCard({super.key, required this.me});
  final String me;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final e = ref.watch(statsEngineProvider);
    final p = e.elo.players[me];
    final hist = p?.history ?? const <RatingPoint>[];
    final vals = [for (final h in hist.length > 12 ? hist.sublist(hist.length - 12) : hist) h.r];
    final delta = p != null && p.monthStart != null ? jsRound(p.rating - p.monthStart!).toInt() : 0;
    final best = hist.isNotEmpty ? hist.map((h) => h.r).reduce((a, b) => a > b ? a : b) : e.elo.ratingOf(me).toDouble();
    return _Hs(
      icon: 'ranking',
      title: context.t('homeRating'),
      onTap: () => showProgressSheet(context, ref, me),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(text: e.elo.ratingText(me), style: TextStyle(color: k.text, fontSize: 30, fontWeight: FontWeight.w800), children: [if (delta != 0) TextSpan(text: '  ${delta > 0 ? '▲ +' : '▼ '}$delta', style: TextStyle(color: delta > 0 ? k.stSettled : k.red, fontSize: 12, fontWeight: FontWeight.w700))])),
        if (vals.length > 1) Expanded(child: SparkChart(vals, height: 52, baseline: ratingStart, area: true, ringLast: true)) else const Spacer(),
        Row(children: [
          Icon(rhIcon('crown'), size: 14, color: k.accent),
          const SizedBox(width: 4),
          Text('${context.t('homeBest')} ${p != null && p.comp > 0 ? jsRound(best).toInt() : '–'}', style: TextStyle(color: k.textSecondary, fontSize: 12)),
          const SizedBox(width: 12),
          Icon(rhIcon('court'), size: 14, color: k.accent),
          const SizedBox(width: 4),
          Text('${e.statsFor(me, 'all').played} ${context.t('gamesWord')}', style: TextStyle(color: k.textSecondary, fontSize: 12)),
        ]),
      ]),
    );
  }
}

/// js _homePayCard: what I owe and what others owe me
class PayCard extends StatelessWidget {
  const PayCard({super.key, required this.pay, required this.symbol});
  final PaySummary pay;
  final String symbol;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return _Hs(
      icon: 'wallet',
      title: context.t('homePayments'),
      onTap: () => context.go('/payments'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (pay.oweTotal > 0)
          Text.rich(TextSpan(text: '${fmtShortNum(pay.oweTotal)} $symbol ', style: TextStyle(color: k.text, fontSize: 26, fontWeight: FontWeight.w800), children: [TextSpan(text: context.t('homeYouOwe'), style: TextStyle(color: k.textMuted, fontSize: 12, fontWeight: FontWeight.w500))]))
        else
          Row(children: [Icon(Icons.check_circle_outline, size: 26, color: k.stSettled), const SizedBox(width: 6), Text(context.t('homeAllPaid'), style: TextStyle(color: k.textSecondary))]),
        const Spacer(),
        Row(children: [Icon(rhIcon('users'), size: 18, color: k.accent), const SizedBox(width: 4), Flexible(child: Text('${context.t('homeOwedToYou')} ${fmtShortNum(pay.owedTotal)} $symbol', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: k.text, fontWeight: FontWeight.w600)))]),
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
  late final PageController _ctl = PageController(viewportFraction: 0.88);
  Timer? _timer;
  DateTime _hold = DateTime.fromMillisecondsSinceEpoch(0);
  int _page = 0;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _tick());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) => _foreground = s == AppLifecycleState.resumed;

  void _tick() {
    if (!mounted || !_foreground || DateTime.now().isBefore(_hold) || !_ctl.hasClients) return;
    if (MediaQuery.of(context).disableAnimations) return;
    final n = widget.cards.length;
    if (n < 2) return;
    _ctl.animateToPage((_page + 1) % n, duration: const Duration(milliseconds: 400), curve: Curves.easeOut);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Column(children: [
      SizedBox(
        key: const ValueKey('homeStrip'),
        height: 176,
        child: Listener(
          onPointerDown: (_) => _hold = DateTime.now().add(const Duration(seconds: 8)),
          child: PageView(controller: _ctl, padEnds: false, onPageChanged: (i) => setState(() => _page = i), children: widget.cards),
        ),
      ),
      const SizedBox(height: 8),
      Row(key: const ValueKey('homeStripDots'), mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < widget.cards.length; i++) Container(margin: const EdgeInsets.symmetric(horizontal: 3), width: i == _page ? 16 : 7, height: 7, decoration: BoxDecoration(color: i == _page ? k.accent : k.border, borderRadius: BorderRadius.circular(4))),
      ]),
    ]);
  }
}

// ----------------------------------------------------------------------------------- shortcuts

class _ShortcutGrid extends ConsumerWidget {
  const _ShortcutGrid();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    Widget tile(IconData ic, String label, Color c, VoidCallback on, {String? key}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Material(
              color: k.card.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                key: key == null ? null : ValueKey('tile-$key'),
                borderRadius: BorderRadius.circular(16),
                onTap: on,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 76),
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: k.border)),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(ic, size: 28, color: c), const SizedBox(height: 6), Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(color: k.text, fontSize: 13, fontWeight: FontWeight.w600))]),
                ),
              ),
            ),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        tile(rhIcon('court'), context.t('homeShortCourt'), k.primary, () => context.go(Routes.publicPath(tab: 'games')), key: 'court'),
        tile(rhIcon('users'), context.t('homeShortFriends'), k.blue, () => context.go(Routes.publicPath(tab: 'buddies')), key: 'friends'),
        tile(rhIcon('other'), context.t('homeMarket'), k.orange, () => context.go(Routes.publicPath(tab: 'market')), key: 'market'),
      ]),
      Padding(padding: const EdgeInsets.fromLTRB(4, 14, 0, 8), child: Row(children: [Icon(Icons.add, size: 16, color: k.textSecondary), const SizedBox(width: 6), Text(context.t('homeCreate'), style: TextStyle(color: k.textSecondary, fontWeight: FontWeight.w700))])),
      Row(children: [
        tile(rhIcon('vote'), context.t('homeVote'), k.blue, () => context.push('/poll-create'), key: 'vote'),
        tile(rhIcon('court'), context.t('homeShortPlay'), k.primary, () => context.push('/session-create'), key: 'play'),
        tile(rhIcon('manual'), context.t('homeShortScore'), k.orange, () => homeAddScore(context, ref), key: 'score'),
        tile(rhIcon('scoreboard'), context.t('homeShortLive'), k.red, () => openLiveScore(context, ref), key: 'live'),
      ]),
    ]);
  }
}

// ----------------------------------------------------------------------------------- next game

/// People (avatars, up to 6 then +n) (js peopleHtml)
class PeopleRow extends StatelessWidget {
  const PeopleRow(this.uids, {super.key, this.size = 24, this.max = 6});
  final List<String> uids;
  final double size;
  final int max;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final shown = uids.take(max).toList();
    return Row(children: [
      RhAvatarStack(shown, size: size),
      if (uids.length > max) Padding(padding: const EdgeInsets.only(left: 6), child: Text('+${uids.length - max}', style: TextStyle(color: k.textMuted, fontSize: 12))),
    ]);
  }
}

/// js voteBarHtml
class VoteBar extends StatelessWidget {
  const VoteBar({super.key, required this.inN, required this.outN, this.need = 0});
  final int inN;
  final int outN;
  final int need;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final empty = inN + outN == 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: SizedBox(height: 8, child: Row(children: [if (inN > 0) Expanded(flex: inN, child: ColoredBox(color: k.stSettled)), if (outN > 0) Expanded(flex: outN, child: ColoredBox(color: k.red.withValues(alpha: 0.7))), if (empty) Expanded(child: ColoredBox(color: k.chipBg))])),
      ),
      const SizedBox(height: 4),
      Row(children: [
        Icon(Icons.check, size: 14, color: k.stSettled),
        Text(' $inN', style: TextStyle(color: k.stSettled, fontSize: 12, fontWeight: FontWeight.w700)),
        if (outN > 0) ...[const SizedBox(width: 10), Icon(Icons.close, size: 14, color: k.red), Text(' $outN', style: TextStyle(color: k.red, fontSize: 12, fontWeight: FontWeight.w700))],
        if (need > 0) ...[const SizedBox(width: 10), Text(context.t('pollNeed', {'n': need}), style: TextStyle(color: k.textMuted, fontSize: 12))],
      ]),
    ]);
  }
}

/// js _homeNextCard: the soonest game I can act on: a game being played now, an open vote or a session coming up
class NextCard extends ConsumerWidget {
  const NextCard({super.key, required this.game, required this.nowMs});
  final NextGame? game;
  final int nowMs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final g = game;
    if (g == null) {
      return RhCard(
        key: const ValueKey('nextEmpty'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [Icon(rhIcon('sessions'), size: 16, color: k.accent), const SizedBox(width: 6), Text(context.t('homeNextGame'), style: TextStyle(color: k.textSecondary, fontWeight: FontWeight.w700))]),
          Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(context.t('homeNoNext'), style: TextStyle(color: k.textMuted))),
          FilledButton.icon(key: const ValueKey('nextVote'), onPressed: () => context.push('/poll-create'), icon: Icon(rhIcon('vote')), label: Text(context.t('homeVote'))),
        ]),
      );
    }
    final live = g.live;
    final nameOf = ref.watch(userNameProvider);
    final boards = ref.watch(activeBoardsProvider);
    final w = g.window;
    final tag = live
        ? Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.circle, size: 9, color: k.red), const SizedBox(width: 4), Text('${context.t('momLive')}${w != null && w.timed ? ' · ${elapsedText(nowMs - w.start, (key, [v]) => context.t(key, v))}' : ''}', key: const ValueKey('nextLiveTag'), style: TextStyle(color: k.red, fontWeight: FontWeight.w800, fontSize: 12))])
        : Pill(g.kind == 'poll' ? context.t('homeVote') : context.t('homeGame'), color: k.blue);
    final children = <Widget>[
      Row(children: [Icon(rhIcon('sessions'), size: 16, color: k.accent), const SizedBox(width: 6), Expanded(child: Text(context.t(live ? 'momPlayingNow' : 'homeNextGame'), style: TextStyle(color: k.textSecondary, fontWeight: FontWeight.w700))), tag]),
      const SizedBox(height: 10),
      Row(children: [
        CalPage(g.date),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Icon(rhIcon('clock'), size: 18, color: k.textMuted), const SizedBox(width: 6), Text(g.time.isEmpty ? '–' : g.time, style: TextStyle(color: k.text, fontWeight: FontWeight.w600))]),
          const SizedBox(height: 6),
          Row(children: [Icon(rhIcon('pin'), size: 18, color: k.textMuted), const SizedBox(width: 6), Expanded(child: Text(g.court.isEmpty ? '–' : g.court, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: k.text, fontWeight: FontWeight.w600)))]),
        ])),
      ]),
      const SizedBox(height: 12),
    ];
    if (g.kind == 'poll') {
      final np = NormPoll.of(g.poll!);
      final inUids = np.uidsFor(0), all = np.responses.length;
      children.addAll([
        VoteBar(inN: inUids.length, outN: all - inUids.length),
        const SizedBox(height: 8),
        PeopleRow(inUids),
        const SizedBox(height: 10),
        FilledButton(key: const ValueKey('nextVoteNow'), onPressed: () => context.go('/polls'), child: Text(context.t('homeVoteNow'))),
      ]);
    } else if (live) {
      final bd = boards.where((b) => b.sid == g.id).firstOrNull;
      if (bd != null) {
        children.addAll([
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [Text('${bd.sa}', style: TextStyle(color: k.text, fontSize: 30, fontWeight: FontWeight.w800)), Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text('–', style: TextStyle(color: k.textMuted, fontSize: 24))), Text('${bd.sb}', style: TextStyle(color: k.text, fontSize: 30, fontWeight: FontWeight.w800))]),
          Text('${bd.a.map(nameOf).join(' & ')}  vs  ${bd.b.map(nameOf).join(' & ')}', textAlign: TextAlign.center, style: TextStyle(color: k.textSecondary, fontSize: 13)),
        ]);
      } else {
        children.add(PeopleRow(g.session!.players));
      }
      children.addAll([
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: FilledButton.icon(key: const ValueKey('nextLive'), onPressed: () => context.push(Routes.livePath(g.id)), icon: Icon(rhIcon('scoreboard'), size: 16), label: Text(context.t(bd != null ? 'lsWatch' : 'lsTitle')))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton.icon(key: const ValueKey('nextAddScore'), onPressed: () => context.go(Routes.sessionPath(g.id, tab: 'games')), icon: const Icon(Icons.add, size: 16), label: Text(context.t('homeAddScore')))),
        ]),
      ]);
    } else {
      children.addAll([
        PeopleRow(g.session!.players),
        const SizedBox(height: 10),
        FilledButton(key: const ValueKey('nextOpen'), onPressed: () => context.go(Routes.sessionPath(g.id)), child: Text(context.t('homeOpen'))),
      ]);
    }
    return Container(
      key: ValueKey('next-${g.key}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: live ? k.red.withValues(alpha: 0.6) : k.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}
