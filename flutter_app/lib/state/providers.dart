import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../services/repository.dart';

final repositoryProvider = Provider<Repository>((ref) => Repository(FirebaseFirestore.instance));

/// Signed-in user (null = signed out).
final authStateProvider = StreamProvider<User?>((ref) => FirebaseAuth.instance.authStateChanges());

/// Groups the signed-in user is an active member of.
final myGroupsProvider = FutureProvider<List<GroupInfo>>((ref) async {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return const <GroupInfo>[];
  return ref.watch(repositoryProvider).myGroups(user.uid);
});

/// The group picked in the app bar (null = the default, see [currentGroupProvider]).
class SelectedGroup extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? id) => state = id;
}

final selectedGroupProvider = NotifierProvider<SelectedGroup, String?>(SelectedGroup.new);

/// The group on screen. Same default as the web: the picked one, else "main",
/// else the first group by name.
final currentGroupProvider = Provider<GroupInfo?>((ref) {
  final groups = ref.watch(myGroupsProvider).value ?? const <GroupInfo>[];
  if (groups.isEmpty) return null;
  final picked = ref.watch(selectedGroupProvider);
  for (final g in groups) {
    if (g.id == picked) return g;
  }
  for (final g in groups) {
    if (g.id == 'main') return g;
  }
  return groups.first;
});

final userNamesProvider = FutureProvider<Map<String, String>>((ref) {
  final user = ref.watch(authStateProvider).value;
  if (user == null) return const <String, String>{};
  return ref.watch(repositoryProvider).userNames();
});

final sessionsProvider = StreamProvider.family<List<Session>, String>(
  (ref, groupId) => ref.watch(repositoryProvider).sessions(groupId),
);

/// Key: "<groupId>|<sessionId>".
final sessionMatchesProvider = StreamProvider.family<List<MatchRecord>, String>((ref, key) {
  final i = key.indexOf('|');
  return ref.watch(repositoryProvider).matchesOfSession(key.substring(0, i), key.substring(i + 1));
});

/// Name of a player, like the web getUserName.
String playerName(Map<String, String> names, String uid) => names[uid] ?? 'Unknown player';
