import '../../../core/core.dart';
import 'geo.dart';

/// Port of js/restaurants.js pure parts.
const int restNameMin = 2, restNameMax = 60, restLocMax = 120, restCommentMax = 200;
const double restDupKm = 0.3;

/// js _normName: lower case, letters and digits only, single spaces. DEVIATION: combining marks (Lao vowels and tone
/// marks) are kept; the web regex turned them into spaces, so two different Lao names could look equal.
String normName(String? s) => (s ?? '').toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

class RestStats {
  const RestStats(this.avg, this.n);
  final double avg;
  final int n;
}

/// js restaurantStats
RestStats restaurantStats(List<RestaurantReviewDoc> reviews, String restId) {
  final rs = reviews.where((r) => r.restaurantId == restId).toList();
  if (rs.isEmpty) return const RestStats(0, 0);
  final sum = rs.fold<int>(0, (s, r) => s + r.stars);
  return RestStats(sum / rs.length, rs.length);
}

/// js starsText: "★★★★☆"
String starsText(num n) {
  final full = (n + 0.5).floor();
  return [for (var i = 1; i <= 5; i++) i <= full ? '★' : '☆'].join();
}

class RestValidation {
  const RestValidation(this.error, this.dup);

  /// i18n key or null
  final String? error;
  final RestaurantDoc? dup;
}

/// js validateRestaurant
RestValidation validateRestaurant({
  required String name,
  required String location,
  double? lat,
  double? lng,
  required List<RestaurantDoc> existing,
  String? excludeId,
}) {
  final n = name.trim(), loc = location.trim();
  if (n.length < restNameMin || n.length > restNameMax) return const RestValidation('restNameInvalid', null);
  if (loc.length > restLocMax) return const RestValidation('restLocTooLong', null);
  final pinned = hasPin(lat, lng);
  if (loc.isEmpty && !pinned) return const RestValidation('restNeedPlace', null);
  if (pinned && (lat! < -90 || lat > 90 || lng! < -180 || lng > 180)) return const RestValidation('restPinInvalid', null);
  final key = normName(n);
  RestaurantDoc? dup;
  for (final r in existing) {
    if (dup != null || r.id == excludeId || normName(r.name) != key) continue;
    if (!hasPin(r.lat, r.lng) || !pinned || distanceKm(LatLngPoint(r.lat!, r.lng!), LatLngPoint(lat!, lng!)) < restDupKm) dup = r;
  }
  return RestValidation(dup != null ? 'restDuplicate' : null, dup);
}

/// js _restFilter / master list: name or location contains the query, sorted by name
List<RestaurantDoc> filterRestaurants(List<RestaurantDoc> all, String q) {
  final key = normName(q);
  final l = all.where((r) => key.isEmpty || normName(r.name).contains(key) || normName(r.location).contains(key)).toList();
  l.sort((a, b) => a.name.compareTo(b.name));
  return l;
}

/// Edit / delete rights (js _restCanManage, _restCanDelete; same as the rules)
bool restCanManage(RestaurantDoc r, {required String uid, required bool editConfig, required bool superAdmin}) =>
    r.createdBy == uid || editConfig || superAdmin;
bool restCanDelete(RestaurantDoc r, {required String uid, required bool superAdmin}) => r.createdBy == uid || superAdmin;

/// The restaurant doc map for a new item (js _restSave)
Map<String, dynamic> newRestaurantData({
  required String name,
  required String location,
  double? lat,
  double? lng,
  required String uid,
  required int nowMs,
  String? photo,
}) =>
    {
      'name': name.trim().replaceAll(RegExp(r'\s+'), ' '),
      'location': location.trim(),
      'lat': lat,
      'lng': lng,
      'createdBy': uid,
      'createdAt': nowMs,
      'photo': ?photo,
    };

/// Edit = full set (the rules compare createdBy), keep creator and created time
Map<String, dynamic> editRestaurantData({
  required RestaurantDoc old,
  required String name,
  required String location,
  double? lat,
  double? lng,
  required String uid,
  required int nowMs,
  String? photo,
}) =>
    {
      'name': name.trim().replaceAll(RegExp(r'\s+'), ' '),
      'location': location.trim(),
      'lat': lat,
      'lng': lng,
      'createdBy': old.createdBy.isNotEmpty ? old.createdBy : uid,
      'createdAt': old.createdAtMs ?? nowMs,
      'updatedAt': nowMs,
      'updatedBy': uid,
      'photo': photo ?? old.photo,
    };

/// Review doc (js saveRestaurantReview): id restaurantId_uid
Map<String, dynamic> reviewData({
  required String restId,
  required String uid,
  required int stars,
  required String comment,
  required String sessionId,
  required String gid,
  required int nowMs,
}) =>
    {
      'restaurantId': restId,
      'uid': uid,
      'stars': stars,
      'comment': comment.trim().length > restCommentMax ? comment.trim().substring(0, restCommentMax) : comment.trim(),
      'sessionId': sessionId,
      'gid': gid,
      'updatedAt': nowMs,
    };
