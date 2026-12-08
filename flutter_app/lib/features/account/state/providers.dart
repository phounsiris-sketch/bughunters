import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/core.dart';
import '../logic/image_logic.dart';

/// My users/{uid} doc, live
final myProfileProvider = StreamProvider<UserDoc?>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(reposProvider).users.watchDoc(uid);
});

/// My userPrivate/{uid} (dob, relationship, mine, health): only I can read it
final myPrivateProvider = StreamProvider<UserPrivateDoc?>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(reposProvider).userPrivate.watchDoc(uid);
});

/// groupSecrets/{gid}: null when I may not read it
final groupSecretProvider = FutureProvider.family<GroupSecretDoc?, String>((ref, gid) async {
  try {
    return await ref.watch(reposProvider).groupSecrets.getDoc(gid);
  } catch (_) {
    return null;
  }
});

/// qrcodes/{uid}
final qrProvider = StreamProvider.family<QrDoc?, String>((ref, uid) => ref.watch(reposProvider).qrcodes.watchDoc(uid));

/// A group by id (any signed-in user may read it): used by the join flow
final groupByIdProvider = FutureProvider.family<GroupDoc?, String>((ref, gid) => ref.watch(reposProvider).groups.getDoc(gid));

/// My memberships keyed by gid, and group docs of those groups, for the switcher and the groups page
final myGroupsInfoProvider = Provider<Map<String, GroupDoc>>((ref) => {for (final g in ref.watch(myGroupsProvider).value ?? const <GroupDoc>[]) g.id: g});

/// js imgSrc: an "img:{id}" reference or a data URL -> bytes (cached per app run). null while missing.
final imageBytesProvider = FutureProvider.family<Uint8List?, String>((ref, refOrUrl) async {
  final direct = bytesFromDataUrl(refOrUrl);
  if (direct != null) return direct;
  final id = ImageDoc.idOf(refOrUrl);
  if (id == null) return null;
  final doc = await ref.watch(reposProvider).images.getDoc(id);
  return doc == null ? null : bytesFromDataUrl(doc.data);
});
