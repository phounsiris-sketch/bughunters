import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/firebase_write_backend.dart';
import '../data/repos.dart';
import '../env/app_env.dart';
import '../models/core_models.dart';
import 'group_context.dart';
import 'prefs.dart';

/// The environment of this build. Overridden in main() with the validated [AppEnv].
final appEnvProvider = Provider<AppEnv>(
  (ref) => throw UnimplementedError('appEnvProvider must be overridden in main() with AppEnv.fromDefines()'),
);

/// All repositories (typed reads, guarded writes). Tests override this with a fake backend.
final reposProvider = Provider<GsRepos>((ref) {
  final env = ref.watch(appEnvProvider);
  return GsRepos(env: env, db: () => FirebaseFirestore.instance, backend: FirebaseWriteBackend(FirebaseFirestore.instance));
});

/// Signed-in user (null = signed out)
final authUserProvider = StreamProvider<User?>((ref) => FirebaseAuth.instance.authStateChanges());

final currentUidProvider = Provider<String?>((ref) => ref.watch(authUserProvider).value?.uid);

final isSuperAdminProvider = Provider<bool>((ref) => isSuperAdminEmail(ref.watch(authUserProvider).value?.email));

// ---------------------------------------------------------------------------------- group context

/// My memberships (all statuses), live
final myMembershipsProvider = StreamProvider<List<MemberDoc>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const <MemberDoc>[]);
  return ref.watch(reposProvider).members.watchMine(uid);
});

/// The groups I am an active member of, sorted by name
final myGroupsProvider = FutureProvider<List<GroupDoc>>((ref) async {
  final ms = await ref.watch(myMembershipsProvider.future);
  final repos = ref.watch(reposProvider);
  final ids = {for (final m in ms) if (m.isActive) m.gid};
  final docs = await Future.wait(ids.map(repos.groups.getDoc));
  return docs.whereType<GroupDoc>().toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
});

/// The group the user picked in the switcher (js localStorage "group"); null = the default rule
class SelectedGroupId extends Notifier<String?> {
  @override
  String? build() => ref.watch(sharedPrefsProvider).getString(PrefKeys.group);

  void select(String? gid) {
    state = gid;
    final p = ref.read(sharedPrefsProvider);
    if (gid == null) {
      p.remove(PrefKeys.group);
    } else {
      p.setString(PrefKeys.group, gid);
    }
  }
}

final selectedGroupIdProvider = NotifierProvider<SelectedGroupId, String?>(SelectedGroupId.new);

/// The group on screen (id), null when I am in no active group
final currentGroupIdProvider = Provider<String?>((ref) {
  final ms = ref.watch(myMembershipsProvider).value ?? const <MemberDoc>[];
  return pickCurrentGroupId(memberships: ms, saved: ref.watch(selectedGroupIdProvider));
});

final currentGroupProvider = Provider<GroupDoc?>((ref) {
  final id = ref.watch(currentGroupIdProvider);
  final groups = ref.watch(myGroupsProvider).value ?? const <GroupDoc>[];
  for (final g in groups) {
    if (g.id == id) return g;
  }
  return null;
});

/// My membership of the current group
final currentMemberProvider = Provider<MemberDoc?>((ref) {
  final id = ref.watch(currentGroupIdProvider);
  final ms = ref.watch(myMembershipsProvider).value ?? const <MemberDoc>[];
  for (final m in ms) {
    if (m.gid == id) return m;
  }
  return null;
});

/// js can(key): createPoll | editSession | editBill | editConfig
final canProvider = Provider.family<bool, String>(
  (ref, perm) => memberCan(ref.watch(currentMemberProvider), perm, superAdmin: ref.watch(isSuperAdminProvider)),
);

// ---------------------------------------------------------------------------------- shared data
// One listener per collection and group, kept while the app runs (the web dbStartCache). Group scoped reads
// always filter by groupId, because firestore.rules refuse a list query that does not prove the group.

/// Every user (real and manual). Any signed-in user may read all.
final usersProvider = StreamProvider<List<UserDoc>>((ref) {
  if (ref.watch(currentUidProvider) == null) return Stream.value(const <UserDoc>[]);
  return ref.watch(reposProvider).users.watchAll();
});

/// uid -> UserDoc
final usersByIdProvider = Provider<Map<String, UserDoc>>(
  (ref) => {for (final u in ref.watch(usersProvider).value ?? const <UserDoc>[]) u.id: u},
);

final groupSessionsProvider = StreamProvider.family<List<SessionDoc>, String>(
  (ref, gid) => ref.watch(reposProvider).sessions.watchGroup(gid),
);
final groupPollsProvider = StreamProvider.family<List<PollDoc>, String>(
  (ref, gid) => ref.watch(reposProvider).polls.watchGroup(gid),
);
final groupMatchesProvider = StreamProvider.family<List<MatchDoc>, String>(
  (ref, gid) => ref.watch(reposProvider).matches.watchGroup(gid),
);
final groupMembersProvider = StreamProvider.family<List<MemberDoc>, String>(
  (ref, gid) => ref.watch(reposProvider).members.watchOfGroup(gid),
);
final groupShuttlecocksProvider = StreamProvider.family<List<ShuttlecockDoc>, String>(
  (ref, gid) => ref.watch(reposProvider).shuttlecocks.watchGroup(gid),
);
final groupCourtsProvider = StreamProvider.family<List<CourtDoc>, String>(
  (ref, gid) => ref.watch(reposProvider).groupCourts.watchGroup(gid),
);
final groupLiveBoardsProvider = StreamProvider.family<List<LiveBoardDoc>, String>(
  (ref, gid) => ref.watch(reposProvider).liveGames.watchGroup(gid),
);

/// Public court directory
final courtsProvider = StreamProvider<List<CourtDoc>>((ref) => ref.watch(reposProvider).courts.watchAll());

/// Shared restaurant list
final restaurantsProvider = StreamProvider<List<RestaurantDoc>>((ref) => ref.watch(reposProvider).restaurants.watchAll());

/// A group's Hall of Fame
final hallOfFameProvider = StreamProvider.family<List<HofDoc>, String>(
  (ref, gid) => ref.watch(reposProvider).hallOfFame(gid).watchAll(),
);

/// Session by id in a group, null while loading or when missing
final sessionByIdProvider = Provider.family<SessionDoc?, ({String gid, String id})>((ref, key) {
  final list = ref.watch(groupSessionsProvider(key.gid)).value ?? const <SessionDoc>[];
  for (final s in list) {
    if (s.id == key.id) return s;
  }
  return null;
});
