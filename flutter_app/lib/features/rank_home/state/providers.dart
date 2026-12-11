import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/core.dart';
import '../_contracts.dart';
import '../logic/home_logic.dart';
import '../logic/notifications.dart';
import '../logic/stat_match.dart';
import '../logic/stats_core.dart';

/// A tiny settable value (Riverpod 3 has no StateProvider).
class Val<T> extends Notifier<T> {
  Val(this._init);
  final T Function(Ref ref) _init;
  @override
  T build() => _init(ref);
  void set(T v) => state = v;
}

NotifierProvider<Val<T>, T> valProvider<T>(T Function(Ref ref) init) => NotifierProvider<Val<T>, T>(() => Val<T>(init));

/// js GROUPS_ON: the group features (Rankings, Community tabs) are on while someone is signed in
final groupsOnProvider = Provider<bool>((ref) => ref.watch(currentUidProvider) != null);

/// Clock in ms. Tests override it.
final nowFnProvider = Provider<int Function()>((ref) => () => DateTime.now().millisecondsSinceEpoch);

/// Ticks once a minute so "game starts soon", "closes in" and other time based items refresh
final minuteTickProvider = StreamProvider<int>((ref) => Stream.periodic(const Duration(minutes: 1), (i) => i));

/// Local ISO date of "now" (js _todayIso)
String todayLocalIso(int nowMs) => isoOf(DateTime.fromMillisecondsSinceEpoch(nowMs));

// ---------------------------------------------------------------------------------------- stats

/// The saved matches plus tournament games of the current group, oldest first (js lastMatches).
/// PERF NOTE: the web also reads every match of the group (Elo needs the whole history); this is the one full
/// collection read of this package. The All matches list pages 20 days at a time on screen only.
final statMatchesProvider = Provider<List<StatMatch>>((ref) {
  final gid = ref.watch(currentGroupIdProvider);
  if (gid == null) return const [];
  final real = [for (final d in ref.watch(groupMatchesProvider(gid)).value ?? const <MatchDoc>[]) StatMatch.fromDoc(d)];
  final sessions = ref.watch(groupSessionsProvider(gid)).value ?? const <SessionDoc>[];
  final merged = ref.watch(tourMergeProvider)(sortOldestFirst(real), sessions, gid);
  return sortOldestFirst(merged);
});

/// Everything the Rankings, Progress, Rivals and Home read (js computeStats + stats-core)
final statsEngineProvider = Provider<StatsEngine>((ref) {
  final matches = ref.watch(statMatchesProvider);
  final today = todayLocalIso(ref.read(nowFnProvider)());
  return StatsEngine(matches, today: today, nameOf: (u) => userNameOf(ref.read(usersByIdProvider), u));
});

/// Display name of a user (rebuilds when users change)
final userNameProvider = Provider<String Function(String)>((ref) {
  final users = ref.watch(usersByIdProvider);
  return (u) => userNameOf(users, u);
});

/// js statsScope (saved on the phone)
final statsScopeProvider = valProvider<String>((ref) {
  final v = ref.read(sharedPrefsProvider).getString('statsScope');
  return statsScopes.any((s) => s.$1 == v) ? v! : 'all';
});

void setStatsScope(WidgetRef ref, String scope) {
  ref.read(statsScopeProvider.notifier).set(scope);
  ref.read(sharedPrefsProvider).setString('statsScope', scope);
}

/// ranking | h2h | hof
final statsTabProvider = valProvider<String>((ref) => 'ranking');

/// "See all" opened on the pair / player list
final rankExpandProvider = valProvider<({bool pairs, bool players})>((ref) => (pairs: false, players: false));

/// Whose rivals the Rivals tab shows (null = me)
final h2hUserProvider = valProvider<String?>((ref) => null);

/// Period of Rivals and All matches (js maPeriod, shared): month | 30d | 1y | all
final maPeriodProvider = valProvider<String>((ref) => '30d');

/// Cards of Rivals opened with "See all" (card id -> true)
final h2hOpenProvider = valProvider<Set<String>>((ref) => <String>{});

/// Filters of All matches (js ma* globals)
class MaState {
  const MaState({this.user, this.result = 'all', this.type = 'all', this.partner = '', this.opp = '', this.oppPair = '', this.days = maDaysPage, this.open = const {}});
  static const int maDaysPage = 20;

  /// null = me
  final String? user;
  final String result;
  final String type;
  final String partner;
  final String opp;
  final String oppPair;

  /// Days drawn so far (paging: 20 at a time)
  final int days;

  /// date -> opened / folded by the person
  final Map<String, bool> open;

  MaState copy({Object? user = _keep, String? result, String? type, String? partner, String? opp, String? oppPair, int? days, Map<String, bool>? open}) => MaState(
        user: identical(user, _keep) ? this.user : user as String?,
        result: result ?? this.result,
        type: type ?? this.type,
        partner: partner ?? this.partner,
        opp: opp ?? this.opp,
        oppPair: oppPair ?? this.oppPair,
        days: days ?? this.days,
        open: open ?? this.open,
      );
  static const Object _keep = Object();
}

final maStateProvider = valProvider<MaState>((ref) => const MaState());

// ---------------------------------------------------------------------------------------- games, home

/// Polls and sessions of the current group
final currentPollsProvider = Provider<List<PollDoc>>((ref) {
  final gid = ref.watch(currentGroupIdProvider);
  return gid == null ? const [] : ref.watch(groupPollsProvider(gid)).value ?? const <PollDoc>[];
});
final currentSessionsProvider = Provider<List<SessionDoc>>((ref) {
  final gid = ref.watch(currentGroupIdProvider);
  return gid == null ? const [] : ref.watch(groupSessionsProvider(gid)).value ?? const <SessionDoc>[];
});

/// Sessions that have an active live board (the Home "playing now" card). One listener on the group's boards, like the web.
final liveSidsProvider = Provider<Set<String>>((ref) {
  final gid = ref.watch(currentGroupIdProvider);
  if (gid == null) return const {};
  ref.watch(minuteTickProvider);
  final now = ref.read(nowFnProvider)();
  final boards = ref.watch(groupLiveBoardsProvider(gid)).value ?? const <LiveBoardDoc>[];
  return {for (final b in boards) if (!b.isTest && b.sid.isNotEmpty && liveBoardActive(b, now)) b.sid};
});

/// Active boards (for the Home banner and the score line of the next game)
final activeBoardsProvider = Provider<List<LiveBoardDoc>>((ref) {
  final gid = ref.watch(currentGroupIdProvider);
  if (gid == null) return const [];
  ref.watch(minuteTickProvider);
  final now = ref.read(nowFnProvider)();
  return [for (final b in ref.watch(groupLiveBoardsProvider(gid)).value ?? const <LiveBoardDoc>[]) if (!b.isTest && liveBoardActive(b, now)) b];
});

/// Home banners (web liveNowHtml): every active board, practice boards too (they carry the "Test" badge)
final homeLiveBoardsProvider = Provider<List<LiveBoardDoc>>((ref) {
  final gid = ref.watch(currentGroupIdProvider);
  if (gid == null) return const [];
  ref.watch(minuteTickProvider);
  final now = ref.read(nowFnProvider)();
  return [for (final b in ref.watch(groupLiveBoardsProvider(gid)).value ?? const <LiveBoardDoc>[]) if (liveBoardActive(b, now)) b];
});

final gamesFilterProvider = valProvider<String>((ref) => 'upcoming');

/// Rounding unit and symbol of the group's currency
final currencyProvider = Provider<Currency>((ref) => ref.watch(currentGroupProvider)?.currency ?? Currency.lak);

// ---------------------------------------------------------------------------------------- notifications

String _seenKey(String uid) => 'notifSeen_$uid';
String _hideKey(String uid) => 'notifHidden_$uid';

/// Last time the bell was opened (ms), saved per user on the phone
class NotifSeen extends Notifier<int> {
  @override
  int build() {
    final uid = ref.watch(currentUidProvider) ?? '';
    return int.tryParse(ref.read(sharedPrefsProvider).getString(_seenKey(uid)) ?? '') ?? 0;
  }

  void markNow(int ms) {
    state = ms;
    final uid = ref.read(currentUidProvider) ?? '';
    ref.read(sharedPrefsProvider).setString(_seenKey(uid), '$ms');
  }
}

final notifSeenProvider = NotifierProvider<NotifSeen, int>(NotifSeen.new);

class NotifHiddenNotifier extends Notifier<NotifHidden> {
  @override
  NotifHidden build() {
    final uid = ref.watch(currentUidProvider) ?? '';
    return NotifHidden.parse(ref.read(sharedPrefsProvider).getString(_hideKey(uid)));
  }

  void _save(NotifHidden h) {
    state = h;
    final uid = ref.read(currentUidProvider) ?? '';
    ref.read(sharedPrefsProvider).setString(_hideKey(uid), h.toJson());
  }

  void dismiss(String id) => _save(state.withId(id));
  void clearAll(int nowMs) => _save(state.clearedAt(nowMs));
}

final notifHiddenProvider = NotifierProvider<NotifHiddenNotifier, NotifHidden>(NotifHiddenNotifier.new);

/// Join-play invites sent to me (bell)
final invitesInProvider = StreamProvider<List<InviteDoc>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const <InviteDoc>[]);
  return ref.watch(reposProvider).invites.watchTo(uid);
});

/// The bell list (js computeNotifications)
final notificationsProvider = Provider<List<NotifEvent>>((ref) {
  final me = ref.watch(currentUidProvider);
  final gid = ref.watch(currentGroupIdProvider);
  if (me == null) return const [];
  ref.watch(minuteTickProvider);
  final group = ref.watch(currentGroupProvider);
  final cur = ref.watch(currencyProvider);
  final member = ref.watch(currentMemberProvider);
  return computeNotifications(NotifInput(
    me: me,
    nowMs: ref.read(nowFnProvider)(),
    polls: ref.watch(currentPollsProvider),
    sessions: ref.watch(currentSessionsProvider),
    invitesIn: ref.watch(invitesInProvider).value ?? const <InviteDoc>[],
    members: gid == null ? const [] : ref.watch(groupMembersProvider(gid)).value ?? const <MemberDoc>[],
    groupName: group?.name ?? '',
    isGroupAdmin: member?.role.isAdmin ?? false,
    nameOf: ref.watch(userNameProvider),
    t: tr,
    minPlayers: group?.minPlayers ?? 4,
    hidden: ref.watch(notifHiddenProvider),
    roundTo: cur.roundTo,
    currencySymbol: cur.symbol,
  ));
});

final unreadCountProvider = Provider<int>((ref) => unreadCount(ref.watch(notificationsProvider), ref.watch(notifSeenProvider)));

/// Tab badges: polls to answer and payments to make
final tabBadgesProvider = Provider<TabBadges>((ref) {
  final me = ref.watch(currentUidProvider) ?? '';
  ref.watch(minuteTickProvider);
  return tabBadges(me, ref.watch(currentPollsProvider), ref.watch(currentSessionsProvider), todayLocalIso(ref.read(nowFnProvider)()));
});

/// userPrivate/{uid}/pushLog, newest 20, read once per call (js: orderBy at desc, limit 20, no live listener)
final pushLogProvider = FutureProvider.autoDispose<List<PushLogDoc>>((ref) async {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return const <PushLogDoc>[];
  return ref.watch(reposProvider).pushLog(uid).getWhere(const {}, orderBy: 'at', descending: true, limit: 20);
});

/// Newest push log entry time (1 read per sign-in), for the unseen dot
final pushLatestProvider = FutureProvider<int>((ref) async {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return 0;
  final l = await ref.watch(reposProvider).pushLog(uid).getWhere(const {}, orderBy: 'at', descending: true, limit: 1);
  return l.isEmpty ? 0 : (l.first.atMs ?? 0);
});

final pushSeenProvider = NotifierProvider<PushSeen, int>(PushSeen.new);

class PushSeen extends Notifier<int> {
  @override
  int build() {
    final uid = ref.watch(currentUidProvider) ?? '';
    return int.tryParse(ref.read(sharedPrefsProvider).getString('pushLogSeen_$uid') ?? '') ?? 0;
  }

  void markSeen(int ms) {
    state = ms;
    final uid = ref.read(currentUidProvider) ?? '';
    ref.read(sharedPrefsProvider).setString('pushLogSeen_$uid', '$ms');
  }
}

/// Should the bell show its small dot (js pbBellDot)
final bellDotProvider = Provider<bool>((ref) {
  final latest = ref.watch(pushLatestProvider).value ?? 0;
  return bellDot(ref.watch(unreadCountProvider), ref.watch(pushStateProvider), latest > ref.watch(pushSeenProvider));
});
