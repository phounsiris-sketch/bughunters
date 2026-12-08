import 'enums.dart';
import 'field_utils.dart';
import 'gs_doc.dart';

/// courts/{id} (public directory, any verified user edits) and groupCourts/{gid}_{cid} (a group's own copy with its
/// price). {name, location, lat, lng, phone, courtsCount, courtLabels, hours, aircon, photo, priceBands[{from,to,price}],
/// price, groupId, sourceId, createdBy, createdAt}
class CourtDoc extends GsDoc {
  CourtDoc(super.id, super.raw);
  factory CourtDoc.fromMap(String id, Map<String, dynamic> m) => CourtDoc(id, m);

  String get name => asStr(raw['name']);
  String get location => asStr(raw['location']);
  double? get lat => asNumOrNull(raw['lat'])?.toDouble();
  double? get lng => asNumOrNull(raw['lng'])?.toDouble();
  String get phone => asStr(raw['phone']);
  int get courtsCount => asInt(raw['courtsCount'], 1);
  /// How the courts of the venue are named: "number" (default) or "letter" (the web stores this string)
  String get courtLabels => raw['courtLabels'] == 'letter' ? 'letter' : 'number';

  /// Opening hours as the web stores them: free text, e.g. "06:00-23:00"
  String get hours => asStr(raw['hours']);
  bool get aircon => raw['aircon'] == true;
  String? get photo => asStrOrNull(raw['photo']);

  /// [{from: "18:00", to: "21:00", price}]
  List<Map<String, dynamic>> get priceBands => asMapList(raw['priceBands']);

  /// A group court has its own price; a directory court has `pricePerHour` (before groups) or the group's courtPrices
  double get price => asDouble(raw['price']);
  double get pricePerHour => asDouble(raw['pricePerHour']);
  String get groupId => asStr(raw['groupId']);

  /// Directory court this group court was copied from
  String? get sourceId => asStrOrNull(raw['sourceId']);
  String get createdBy => asStr(raw['createdBy']);
  int? get createdAtMs => flexMillis(raw['createdAt']);

  /// true = a group's own court (groupCourts)
  bool get isGroupCourt => groupId.isNotEmpty;

  /// js/groups.js courtPrice: a group court has its own price, a directory court the group's courtPrices[id],
  /// else its pricePerHour.
  double priceFor({Map<String, dynamic>? groupCourtPrices}) {
    if (isGroupCourt) return price;
    final p = groupCourtPrices?[id];
    if (p is num) return p.toDouble();
    return pricePerHour;
  }
}

/// shuttlecocks/{id}: {groupId, brand, name, pricePerTube, cocksPerTube}
class ShuttlecockDoc extends GsDoc {
  ShuttlecockDoc(super.id, super.raw);
  factory ShuttlecockDoc.fromMap(String id, Map<String, dynamic> m) => ShuttlecockDoc(id, m);

  String get groupId => asStr(raw['groupId']);
  String get brand => asStr(raw['brand']);
  String get name => asStr(raw['name'], brand);
  /// Price of one tube. The web field is `pricePerTube` (older docs may have `price`)
  double get pricePerTube => asDouble(raw['pricePerTube'], asDouble(raw['price']));
  double get price => pricePerTube;
  int get cocksPerTube => asInt(raw['cocksPerTube'], 12);
}

/// restaurants/{id}: {name, location, lat, lng, photo "img:{id}", createdBy, createdAt, groupId?}
class RestaurantDoc extends GsDoc {
  RestaurantDoc(super.id, super.raw);
  factory RestaurantDoc.fromMap(String id, Map<String, dynamic> m) => RestaurantDoc(id, m);

  String get name => asStr(raw['name']);
  String get location => asStr(raw['location']);
  double? get lat => asNumOrNull(raw['lat'])?.toDouble();
  double? get lng => asNumOrNull(raw['lng'])?.toDouble();
  String? get photo => asStrOrNull(raw['photo']);
  String get groupId => asStr(raw['groupId']);
  String get createdBy => asStr(raw['createdBy']);
  int? get createdAtMs => flexMillis(raw['createdAt']);
}

/// restaurantReviews/{restaurantId}_{uid}: {uid, restaurantId, sessionId, stars 1..5, comment (max 200)}.
/// Allowed only for someone in the diner list of the session (rules dinedAt).
class RestaurantReviewDoc extends GsDoc {
  RestaurantReviewDoc(super.id, super.raw);
  factory RestaurantReviewDoc.fromMap(String id, Map<String, dynamic> m) => RestaurantReviewDoc(id, m);

  static String idFor(String restaurantId, String uid) => '${restaurantId}_$uid';

  String get uid => asStr(raw['uid']);
  String get restaurantId => asStr(raw['restaurantId']);
  String get sessionId => asStr(raw['sessionId']);
  int get stars => asInt(raw['stars']);
  String get comment => asStr(raw['comment']);
  int? get createdAtMs => flexMillis(raw['createdAt']);
}

/// openGames/{id}: public games anyone can join. {hostId, title, date, time, duration, courtId, courtName, city, slots,
/// players[], waitlist[], gameType, mode, levelMin, levelMax, price, currency, dinner, note, status open|full|cancelled,
/// log{uid:...}, closesAt, createdAt, photo, seriesId, fullAt}
class OpenGameDoc extends GsDoc {
  OpenGameDoc(super.id, super.raw);
  factory OpenGameDoc.fromMap(String id, Map<String, dynamic> m) => OpenGameDoc(id, m);

  String get hostId => asStr(raw['hostId']);
  String get title => asStr(raw['title']);
  String get date => asStr(raw['date']);
  String get time => asStr(raw['time']);
  double get duration => asDouble(raw['duration'], 2);
  String get courtId => asStr(raw['courtId']);
  String get courtName => asStr(raw['courtName']);
  String get city => City.norm(asStrOrNull(raw['city']));

  /// Max players
  int get slots => asInt(raw['slots']);
  List<String> get players => asStrList(raw['players']);
  List<String> get waitlist => asStrList(raw['waitlist']);
  GameType get gameType => GameType.parse(raw['gameType']);
  GameMode get mode => GameMode.parse(raw['mode']);
  Level? get levelMin => Level.parse(raw['levelMin']);
  Level? get levelMax => Level.parse(raw['levelMax']);
  double get price => asDouble(raw['price']);
  Currency get currency => Currency.parse(raw['currency']);
  bool get dinner => raw['dinner'] == true;
  String get note => asStr(raw['note']);

  /// open | full | cancelled (the rules also let the host set others on update)
  String get status => asStr(raw['status'], 'open');

  /// uid -> log line (join / leave history; a member writes only their own key)
  Map<String, dynamic> get log => asMap(raw['log']);
  int? get closesAtMs => flexMillis(raw['closesAt']);
  int? get createdAtMs => flexMillis(raw['createdAt']);
  String? get photo => asStrOrNull(raw['photo']);
  String? get seriesId => asStrOrNull(raw['seriesId']);
  int? get fullAtMs => flexMillis(raw['fullAt']);
  bool get isFull => players.length >= slots;
}

/// invites/{id}: play-buddy invites between two people. {from, to, status pending|accepted|ignored|withdrawn?,
/// message (max 120), createdAt, gameId, date, time, courtId, courtName, repeatWeeks, respondedAt}.
/// The rules accept only 'accepted' or 'ignored' as the receiver's answer.
class InviteDoc extends GsDoc {
  InviteDoc(super.id, super.raw);
  factory InviteDoc.fromMap(String id, Map<String, dynamic> m) => InviteDoc(id, m);

  String get from => asStr(raw['from']);
  String get to => asStr(raw['to']);
  String get status => asStr(raw['status'], 'pending');
  String get message => asStr(raw['message']);
  int? get createdAtMs => flexMillis(raw['createdAt']);
  String? get gameId => asStrOrNull(raw['gameId']);
  String get date => asStr(raw['date']);
  String get time => asStr(raw['time']);
  String? get courtId => asStrOrNull(raw['courtId']);
  String get courtName => asStr(raw['courtName']);

  /// Weekly repeat count (null = one time)
  int? get repeatWeeks => asIntOrNull(raw['repeatWeeks']);
  int? get respondedAtMs => flexMillis(raw['respondedAt']);
}

/// reports/{id}: {from, about, reason rude|harassment|fake|noshow|other, details (max 300), zone group|public, groupId?, createdAt, status?}
class ReportDoc extends GsDoc {
  ReportDoc(super.id, super.raw);
  factory ReportDoc.fromMap(String id, Map<String, dynamic> m) => ReportDoc(id, m);

  String get from => asStr(raw['from']);
  String get about => asStr(raw['about']);
  String get reason => asStr(raw['reason'], 'other');
  String get details => asStr(raw['details']);
  String get zone => asStr(raw['zone'], 'group');
  String get groupId => asStr(raw['groupId']);
  int? get createdAtMs => flexMillis(raw['createdAt']);
  String get status => asStr(raw['status']);
}
