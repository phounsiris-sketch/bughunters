import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/core.dart';
import 'logic/push_contract.dart';
import 'services/push_service.dart';

/// Games anyone can join (status open | full)
final openGamesProvider = StreamProvider<List<OpenGameDoc>>((ref) {
  if (ref.watch(currentUidProvider) == null) return Stream.value(const <OpenGameDoc>[]);
  return ref.watch(reposProvider).openGames.watchOpen();
});

final invitesInProvider = StreamProvider<List<InviteDoc>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const <InviteDoc>[]);
  return ref.watch(reposProvider).invites.watchTo(uid);
});

final invitesOutProvider = StreamProvider<List<InviteDoc>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(const <InviteDoc>[]);
  return ref.watch(reposProvider).invites.watchFrom(uid);
});

/// People who opted in to play-buddies (users.buddy.on == true)
final buddiesProvider = StreamProvider<List<UserDoc>>((ref) {
  if (ref.watch(currentUidProvider) == null) return Stream.value(const <UserDoc>[]);
  return ref.watch(reposProvider).users.watchWhere({'buddy.on': true});
});

/// Gear for sale (everyone signed in may read gear)
final forSaleGearProvider = StreamProvider<List<GearDoc>>((ref) => ref.watch(reposProvider).gear.watchForSale());

final gearOfUserProvider = StreamProvider.family<List<GearDoc>, String>((ref, uid) => ref.watch(reposProvider).gear.watchOfUser(uid));

/// My private record (health, mine): owner only. Never logged.
final myPrivateProvider = StreamProvider<UserPrivateDoc?>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(reposProvider).userPrivate.watchDoc(uid);
});

final reviewsProvider = StreamProvider<List<RestaurantReviewDoc>>((ref) => ref.watch(reposProvider).restaurantReviews.watchAll());

/// Courts the current group uses (its own copy, or the directory courts it priced)
final myUserDocProvider = Provider<UserDoc?>((ref) {
  final uid = ref.watch(currentUidProvider);
  return uid == null ? null : ref.watch(usersByIdProvider)[uid];
});

/// "all" or a city (js publicCity), saved on the phone like the web localStorage "publicCity"
class PublicCity extends Notifier<String> {
  static const key = 'publicCity';
  @override
  String build() {
    final p = ref.watch(sharedPrefsProvider);
    final saved = p.getString(key);
    final g = ref.watch(currentGroupProvider);
    final c = City.norm(saved ?? g?.city);
    return c.isEmpty ? 'Vientiane' : c;
  }

  void set(String v) {
    state = v;
    ref.read(sharedPrefsProvider).setString(key, v);
  }
}

final publicCityProvider = NotifierProvider<PublicCity, String>(PublicCity.new);

/// Device push. Overridden in tests; the real one needs Firebase (created lazily).
final pushGatewayProvider = Provider<PushGateway>((ref) => FirebasePushGateway());

final pushServiceProvider = Provider<PushService>((ref) => PushService(repos: ref.watch(reposProvider), gateway: ref.watch(pushGatewayProvider)));

/// Is push on for this phone (remembered like the web `pushOn_<uid>`)
class PushOn extends Notifier<bool> {
  @override
  bool build() => ref.watch(sharedPrefsProvider).getBool('pushOn_${ref.watch(currentUidProvider)}') ?? false;

  Future<bool> turnOn(String lang) async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return false;
    final ok = await ref.read(pushServiceProvider).enable(uid, lang);
    state = ok;
    await ref.read(sharedPrefsProvider).setBool('pushOn_$uid', ok);
    return ok;
  }

  Future<void> turnOff() async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    await ref.read(pushServiceProvider).disable(uid);
    state = false;
    await ref.read(sharedPrefsProvider).remove('pushOn_$uid');
  }
}

final pushOnProvider = NotifierProvider<PushOn, bool>(PushOn.new);

/// A notification tap that must switch group first (route `group`)
String pushPathFor(PushTarget t) => t.path;
