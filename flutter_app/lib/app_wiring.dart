import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'app_routes.dart';
import 'core/core.dart';
import 'features/account/screens/groups_flow.dart' show showGroupSwitcher;
import 'features/account/slots.dart';
import 'share_my_card.dart' show ShareMyCardButton;
import 'features/bill/_contracts.dart' as bill_slots;
import 'features/bill/screens/polls_screen.dart' show PollAutoConfirmer;
import 'features/bill/screens/session_details_sheet.dart' show showSessionDetailsSheet;
import 'features/bill/state/bill_providers.dart' as bill_state;
import 'features/bill/state/flows.dart' show deleteSessionFlow;
import 'features/bill/state/poll_flows.dart' show PollFlows;
import 'features/live/engine/live_engine.dart' show LivePreset;
import 'features/live/ui/live_screen.dart' show LiveScreen;
import 'features/live/ui/session_games_tab.dart' show SessionGamesTab;
import 'features/places_social/places_social.dart' as places;
import 'features/rank_home/_contracts.dart' as rank_slots;
import 'features/rank_home/logic/stat_match.dart' show StatMatch;
import 'features/rank_home/routes.dart' as rank_home;
import 'features/rank_home/widgets/profile_stats.dart' show ProfileStats;
import 'features/tournament/_contracts.dart' as tour_slots;
import 'features/tournament/engine.dart' as tour_engine;
import 'features/tournament/hof_view.dart' show HallOfFameView;
import 'features/tournament/tournament_panel.dart' show TournamentPanel;

/// Where the feature packages are connected to each other. Each package defines the seams it needs (slots, ports,
/// providers); this file is the only one that knows who fills them.
///
List<Override> integrationOverrides() => [
      routeTableProvider.overrideWithValue(featureRoutes()),
      shellBuilderProvider.overrideWithValue(
        // PushTapRouter routes notification taps (needs the router, so it sits inside the shell route);
        // PollAutoConfirmer confirms due polls on the organiser's phone while the app is open.
        (context, location, child) => places.PushTapRouter(
          child: PollAutoConfirmer(child: rank_home.AppShell(location: location, child: child)),
        ),
      ),

      // P2 session detail slots
      bill_slots.sessionGamesTabBuilderProvider.overrideWithValue((context, sid) => SessionGamesTab(sid)),
      bill_slots.tournamentPanelBuilderProvider.overrideWithValue((context, sid) => TournamentPanel(sessionId: sid)),
      bill_slots.courtPickerBuilderProvider.overrideWithValue(
        (context, courts, selectedId, onPick) => places.CourtPicker(value: selectedId, onChanged: (c) => onPick(c.id)),
      ),
      bill_slots.dinnerRestaurantFieldBuilderProvider.overrideWithValue(
        (context, dinner, onChanged) => places.RestaurantPicker(value: '${dinner['restaurantId'] ?? ''}', onChanged: onChanged),
      ),
      bill_slots.tournamentPortProvider.overrideWithValue(const TournamentEnginePort()),

      // P4 -> P3: start a live game for a tournament pair
      tour_slots.liveBridgeProvider.overrideWith((ref) => TournamentLiveBridge(ref.watch(rootNavigatorKeyProvider))),

      // P5 slots
      rank_slots.tourMergeProvider.overrideWithValue(mergeTournamentGames),
      rank_slots.hofTabBuilderProvider.overrideWithValue((context) => const HallOfFameView()),
      rank_slots.homeHealthProvider.overrideWith((ref) {
        final ws = ref.watch(places.myWorkoutsProvider);
        final today = DateTime.now();
        final sum = places.healthRangeSummary(ws, places.healthRangeBounds('month', 0, today));
        final weeks = places.healthMonthWeeks([for (final x in ws) (date: x.date, totalMin: x.totalMin)], today);
        return rank_slots.HomeHealth(totalMin: sum.totalMin, kcal: sum.kcal, hasKcal: sum.hasKcal, sessions: sum.sessions, weeks: [for (final x in weeks) (n: x.n, min: x.min, now: x.now)]);
      }),
      bill_slots.healthLeadersBuilderProvider.overrideWithValue((context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: const [places.HealthDashCard(), places.HealthLatestCard()])),
      rank_slots.pushStateProvider.overrideWith((ref) => ref.watch(places.pushOnProvider) ? 'on' : 'off'),
      rank_slots.groupSwitcherProvider.overrideWithValue((context) => showGroupSwitcher(context)),
      rank_slots.gameCardActionsProvider.overrideWithValue(rank_slots.GameCardActions(
        editPoll: (context, ref, id) {
          final poll = (ref.read(bill_state.pollsProvider).value ?? const <PollDoc>[]).where((p) => p.id == id).firstOrNull;
          if (poll != null) PollFlows(context, ref).edit(poll);
        },
        editDetails: (context, ref, id) {
          final s = (ref.read(bill_state.sessionsProvider).value ?? const <SessionDoc>[]).where((x) => x.id == id).firstOrNull;
          if (s != null) showSessionDetailsSheet(context, s);
        },
        openBill: (context, ref, id) => GoRouter.of(context).push(Routes.sessionPath(id, tab: 'bill')),
        deletePoll: (context, ref, id) {
          final poll = (ref.read(bill_state.pollsProvider).value ?? const <PollDoc>[]).where((p) => p.id == id).firstOrNull;
          if (poll != null) PollFlows(context, ref).delete(poll, unconfirm: false);
        },
        deleteSession: (context, ref, id) {
          final s = (ref.read(bill_state.sessionsProvider).value ?? const <SessionDoc>[]).where((x) => x.id == id).firstOrNull;
          if (s != null) deleteSessionFlow(context, ref, s);
        },
      )),
    ];

/// Fills the slots of the account screens with the P6 widgets. A static hook (the account package reads it directly),
/// so it is called once from main() before runApp.
void installAccountSlots() {
  AccountSlots.story = (c, uid, editable) => places.StoryCard(uid: uid, editable: editable);
  AccountSlots.gear = (c, uid, editable) => places.GearCard(uid: uid, editable: editable);
  AccountSlots.healthForm = (c) => const places.HealthDetailsCard();
  AccountSlots.configTab = (c, tab) => switch (tab) {
        'courts' => const places.CourtsTab(),
        'restaurants' => const places.RestaurantsTab(),
        'shuttle' => const places.ShuttleTab(),
        _ => SlotPlaceholder('config_$tab'),
      };
  AccountSlots.statsTiles = (c, uid) => ProfileStats(uid: uid);
  AccountSlots.shareCard = (c) => const ShareMyCardButton();
  AccountSlots.pushRows = (c) => const places.PushSettingsTile();
  AccountSlots.reportsRow = (c) => const _ReportsRow();
  AccountSlots.personMenu = (c, uid) => _PersonMenuButton(uid: uid);
}

/// Settings row that opens the reports inbox (admins only: the account screen already checks the role)
class _ReportsRow extends StatelessWidget {
  const _ReportsRow();
  @override
  Widget build(BuildContext context) => ListTile(
        key: const ValueKey('reportsRow'),
        leading: const Icon(Icons.flag_outlined),
        title: Text(context.t('reportsTitle')),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.go(Routes.reports),
      );
}

class _PersonMenuButton extends ConsumerWidget {
  const _PersonMenuButton({required this.uid});
  final String uid;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Align(
        alignment: Alignment.centerRight,
        child: IconButton(
          key: const ValueKey('personMenuBtn'),
          tooltip: context.t('moreActions'),
          icon: const Icon(Icons.more_horiz),
          onPressed: () => places.showPersonMenu(context, ref, uid),
        ),
      );
}

// ---------------------------------------------------------------------------------------------------- P2 <- P4 engine

/// The tournament engine bits the session player edit needs (js tourPlayersChange / tourSwap)
class TournamentEnginePort implements bill_slots.TournamentPort {
  const TournamentEnginePort();

  @override
  bool isRunning(Map<String, dynamic> session) {
    final t = tour_engine.tourOf(session);
    return t != null && !tour_engine.tourComplete(t);
  }

  @override
  List<String> currentIds(Map<String, dynamic> session) {
    final t = tour_engine.tourOf(session);
    if (t != null) return tour_engine.tourCurIds(t);
    final p = session['players'];
    return p is List ? [for (final x in p) '$x'] : const <String>[];
  }

  @override
  Map<String, dynamic>? swap(Map<String, dynamic> session, String from, String to) {
    final t = tour_engine.tourOf(session);
    if (t == null) return null;
    final copy = tour_engine.tourClone(t);
    return tour_engine.tourSwap(copy, from, to, null) ? copy : null;
  }
}

// ---------------------------------------------------------------------------------------------------- P5 <- P4 merge

/// js tourMergeMatches for the stats code: the saved matches plus the real games of every session tournament
List<StatMatch> mergeTournamentGames(List<StatMatch> real, List<SessionDoc> sessions, String gid) {
  Map<String, dynamic> toMap(StatMatch m) => {
        'id': m.id,
        'date': m.date,
        'teamA': m.teamA,
        'teamB': m.teamB,
        'games': [for (final g in m.games) {'a': g.a, 'b': g.b}],
        'minutes': m.minutes,
        'sessionId': m.sessionId,
        'tid': m.tid,
        'createdBy': m.createdBy,
        'createdAt': m.createdAt,
      };
  final byId = {for (final m in real) m.id: m};
  final merged = tour_engine.tourMergeMatches(
    [for (final m in real) toMap(m)],
    [for (final s in sessions) <String, dynamic>{...s.toMap(), 'id': s.id}],
    gid,
  );
  return [for (final m in merged) byId['${m['id']}'] ?? StatMatch.fromMap(m)];
}

// ---------------------------------------------------------------------------------------------------- P4 -> P3 live

/// Opens the live score on the pair of a tournament game and hands the saved result back.
class TournamentLiveBridge implements tour_slots.LiveBridge {
  TournamentLiveBridge(this._navKey);
  final GlobalKey<NavigatorState> _navKey;

  @override
  bool get available => _navKey.currentState != null;

  @override
  Future<tour_slots.TourLiveResult?> startLive(tour_slots.LiveRequest request) async {
    final nav = _navKey.currentState;
    if (nav == null) return null;
    final done = Completer<tour_slots.TourLiveResult?>();
    final pushed = nav.push<void>(MaterialPageRoute<void>(
      builder: (_) => LiveScreen(
        sid: request.sid,
        preset: LivePreset(a: request.a, b: request.b, type: 'md', bo: 1, tour: request.toTour()),
        onFinish: (r) {
          if (!done.isCompleted) done.complete(tourResultOf(r));
        },
      ),
    ));
    // closed without saving a game: nothing comes back
    unawaited(pushed.then((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (!done.isCompleted) done.complete(null);
    }));
    return done.future;
  }
}

/// P3's [LiveResult] as the tournament wants it. A player change in the live game is a stand-in (reason unknown: "other").
tour_slots.TourLiveResult tourResultOf(LiveResult r) => tour_slots.TourLiveResult(
      sa: r.scoreA,
      sb: r.scoreB,
      a: r.teamA,
      b: r.teamB,
      subs: [
        for (final c in r.changes)
          if (c['swap'] != true && '${c['out'] ?? ''}'.isNotEmpty && '${c['in'] ?? ''}'.isNotEmpty)
            <String, dynamic>{'from': '${c['out']}', 'to': '${c['in']}', 'why': 'other', 'note': '', 'all': false},
      ],
      startAt: r.startAt,
      endAt: r.endAt,
    );
