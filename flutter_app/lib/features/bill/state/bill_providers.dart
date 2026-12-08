/// Riverpod glue of the bill package: the service, who is acting, the group's money, roster, courts.
/// Everything reads the core providers (lib/core/state/providers.dart).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';

import '../bill_service.dart';
import '../logic/perms.dart';

final billServiceProvider = Provider<BillService>((ref) {
  final repos = ref.watch(reposProvider);
  return BillService(repos: repos, reads: RepoBillReads(repos));
});

/// Who acts and what they may do. The four permission keys are read once here (so event handlers can use it).
final actorProvider = Provider<Actor>((ref) {
  final perms = {for (final k in const ['createPoll', 'editSession', 'editBill', 'editConfig']) k: ref.watch(canProvider(k))};
  return Actor(uid: ref.watch(currentUidProvider), can: (k) => perms[k] ?? false);
});

/// Currency of the group on screen: symbol and the rounding unit of payments (LAK 1000, THB and USD 1)
typedef GroupMoney = ({String symbol, int roundTo});

final groupMoneyProvider = Provider<GroupMoney>((ref) {
  final c = ref.watch(currentGroupProvider)?.currency ?? Currency.lak;
  return (symbol: c.symbol, roundTo: c.roundTo);
});

/// The group's roster: active members, plus the manual players of the group (js rebuildGroupCache)
final rosterProvider = Provider<List<UserDoc>>((ref) {
  final gid = ref.watch(currentGroupIdProvider);
  if (gid == null) return const [];
  final members = ref.watch(groupMembersProvider(gid)).value ?? const <MemberDoc>[];
  final active = {for (final m in members) if (m.status == 'active') m.uid};
  final all = ref.watch(usersProvider).value ?? const <UserDoc>[];
  return [for (final u in all) if (u.manual ? u.groupId == gid : active.contains(u.id)) u];
});

/// The courts of the group (js DB_CACHE.courts): its own copies once it has them, else the priced directory courts
final groupCourtListProvider = Provider<List<CourtDoc>>((ref) {
  final gid = ref.watch(currentGroupIdProvider);
  final group = ref.watch(currentGroupProvider);
  if (gid == null) return const [];
  final own = ref.watch(groupCourtsProvider(gid)).value ?? const <CourtDoc>[];
  List<CourtDoc> sorted(Iterable<CourtDoc> l) => l.toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  if (own.isNotEmpty) return sorted(own);
  final prices = group?.courtPrices ?? const <String, dynamic>{};
  final dir = ref.watch(courtsProvider).value ?? const <CourtDoc>[];
  return sorted([for (final c in dir) if (prices[c.id] != null) c]);
});

/// js findCourt: the group's courts (also by the directory court they were copied from), then the directory
CourtDoc? findCourtIn(String? id, List<CourtDoc> groupCourts, List<CourtDoc> directory) {
  if (id == null || id.isEmpty) return null;
  for (final c in groupCourts) {
    if (c.id == id) return c;
  }
  for (final c in groupCourts) {
    if (c.sourceId == id) return c;
  }
  for (final c in directory) {
    if (c.id == id) return c;
  }
  return null;
}

class CourtLookup {
  CourtLookup(this.groupCourts, this.directory, this.group);
  final List<CourtDoc> groupCourts;
  final List<CourtDoc> directory;
  final GroupDoc? group;

  CourtDoc? find(String? id) => findCourtIn(id, groupCourts, directory);

  /// js courtPrice
  double price(CourtDoc? c) => c == null ? 0 : c.priceFor(groupCourtPrices: group?.courtPrices);
}

final courtLookupProvider = Provider<CourtLookup>((ref) => CourtLookup(
      ref.watch(groupCourtListProvider),
      ref.watch(courtsProvider).value ?? const <CourtDoc>[],
      ref.watch(currentGroupProvider),
    ));

/// Plain (unescaped) display name: name, else the start of the email, else "Unknown player" (js plainUserName / getUserName)
String plainUserName(UserDoc? u) {
  if (u == null) return t('unknownPlayer');
  if (u.displayName.isNotEmpty) return u.displayName;
  if (u.email.isNotEmpty) return u.email.split('@').first;
  return t('unknownPlayer');
}

/// Sessions of the current group (empty list while loading or without a group)
final sessionsProvider = Provider<AsyncValue<List<SessionDoc>>>((ref) {
  final gid = ref.watch(currentGroupIdProvider);
  if (gid == null) return const AsyncData(<SessionDoc>[]);
  return ref.watch(groupSessionsProvider(gid));
});

final pollsProvider = Provider<AsyncValue<List<PollDoc>>>((ref) {
  final gid = ref.watch(currentGroupIdProvider);
  if (gid == null) return const AsyncData(<PollDoc>[]);
  return ref.watch(groupPollsProvider(gid));
});

/// Shuttlecock brands of the group
final brandsProvider = Provider<List<ShuttlecockDoc>>((ref) {
  final gid = ref.watch(currentGroupIdProvider);
  if (gid == null) return const [];
  return ref.watch(groupShuttlecocksProvider(gid)).value ?? const <ShuttlecockDoc>[];
});

/// The data URL (or http address) behind an "img:{id}" reference; null while loading or when missing
final imageSourceProvider = FutureProvider.family<String?, String>((ref, src) async {
  final id = ImageDoc.idOf(src);
  if (id == null) return src.isEmpty ? null : src;
  return (await ref.watch(reposProvider).images.getDoc(id))?.data;
});

/// Payment QR codes of a person (qrcodes/{uid})
final qrProvider = FutureProvider.family<QrDoc?, String>((ref, uid) => ref.watch(reposProvider).qrcodes.getDoc(uid));

/// One session, live (js showSessionDetail snapshot). Null while it does not exist.
final sessionDocProvider = StreamProvider.family<SessionDoc?, String>((ref, id) => ref.watch(reposProvider).sessions.watchDoc(id));

/// js qrFor: the QR to show for paying [type] (court / shuttle / dinner), the person's main one first
String? qrFor(QrDoc? qr, String? type) {
  if (qr == null) return null;
  return (type != null ? qr.image(type) : null) ?? qr.image('main') ?? qr.image('court') ?? qr.image('shuttle') ?? qr.image('dinner');
}

/// js qrExtras: type QRs that differ from the main one
List<({String type, String url})> qrExtras(QrDoc? qr) {
  if (qr == null) return const [];
  final main = qrFor(qr, null);
  return [
    for (final k in const ['court', 'shuttle', 'dinner'])
      if (qr.image(k) != null && qr.image(k) != main) (type: k, url: qr.image(k)!),
  ];
}
