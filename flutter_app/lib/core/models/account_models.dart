import 'enums.dart';
import 'field_utils.dart';
import 'gs_doc.dart';

/// Collection names, one place (the web strings).
class Col {
  Col._();
  static const users = 'users';
  static const userPrivate = 'userPrivate';
  static const pushLog = 'pushLog';
  static const groups = 'groups';
  static const groupSecrets = 'groupSecrets';
  static const members = 'members';
  static const hallOfFame = 'hallOfFame';
  static const polls = 'polls';
  static const sessions = 'sessions';
  static const matches = 'matches';
  static const liveGames = 'liveGames';
  static const courts = 'courts';
  static const groupCourts = 'groupCourts';
  static const shuttlecocks = 'shuttlecocks';
  static const restaurants = 'restaurants';
  static const restaurantReviews = 'restaurantReviews';
  static const openGames = 'openGames';
  static const invites = 'invites';
  static const reports = 'reports';
  static const gear = 'gear';
  static const trash = 'trash';
  static const images = 'images';
  static const qrcodes = 'qrcodes';
  static const pushTokens = 'pushTokens';
  static const settings = 'settings';
}

/// users/{uid}. Real accounts (doc id = auth uid) and manual players (friends without an account:
/// `manual: true`, auto id, `groupId`). Readable by every signed-in user, so nothing private lives here
/// (private fields go to [UserPrivateDoc]).
class UserDoc extends GsDoc {
  UserDoc(super.id, super.raw);
  factory UserDoc.fromMap(String id, Map<String, dynamic> m) => UserDoc(id, m);

  String get displayName => asStr(raw['displayName']);
  String get email => asStr(raw['email']);
  String get phone => asStr(raw['phone']);
  String get firstName => asStr(raw['firstName']);
  String get lastName => asStr(raw['lastName']);

  /// "img:{id}", an https address or a data URL (rules photoOk); null when none
  String? get avatarUrl {
    final v = raw['avatarUrl'];
    return v is String && v.isNotEmpty ? v : null;
  }

  /// Photo frame word: gold | court | neon | dash (rules frameOk)
  String? get frame => asStrOrNull(raw['frame']);

  /// true = a friend added by hand (no account)
  bool get manual => raw['manual'] == true;

  /// Set on manual players only (their group)
  String get groupId => asStr(raw['groupId']);
  String get createdBy => asStr(raw['createdBy']);
  int? get createdAtMs => flexMillis(raw['createdAt']);

  /// Legacy per-user permissions {createPoll, editSession, editBill, editConfig}. The rules forbid writing it from the app.
  Map<String, dynamic> get perms => asMap(raw['perms']);

  /// users.about: {gender, selfLevel, hand, position, homeCourtId, daysFree[], timeFrom, timeTo, birthYear, relationship}
  Map<String, dynamic> get about => asMap(raw['about']);
  String get selfLevelRaw => asStr(raw['selfLevel'], asStr(about['selfLevel']));

  /// Own level choice (js/stats.js playerLevel fallback)
  Level? get selfLevel => Level.parse(selfLevelRaw);
  String get gender => asStr(about['gender']);
  String get hand => asStr(about['hand']);
  String get position => asStr(about['position']);
  String get homeCourtId => asStr(about['homeCourtId']);
  List<String> get daysFree => about['daysFree'] is List ? (about['daysFree'] as List).map((e) => e.toString()).toList() : <String>[];
  String get timeFrom => asStr(about['timeFrom']);
  String get timeTo => asStr(about['timeTo']);

  /// users.vis: {fieldKey: everyone|groups|me} who sees each profile field (js/profile.js VIS_DEFAULT)
  Map<String, dynamic> get vis => asMap(raw['vis']);

  /// users.buddy {on, lookingFor[], city, times, ...} (play-buddy finder, opt in)
  Map<String, dynamic> get buddy => asMap(raw['buddy']);
  bool get buddyOn => buddy['on'] == true;

  /// Blocked user ids
  List<String> get blocked => asStrList(raw['blocked']);

  /// Same as the web getUserName: display name, else the part of the email before the @.
  String get name {
    final n = displayName.trim();
    if (n.isNotEmpty) return n;
    final e = email;
    return e.contains('@') ? e.split('@').first : '';
  }
}

/// userPrivate/{uid}: only the owner reads or writes it.
/// The rules limit `health` and `mine` to fixed key lists (see [PrivateKeys]).
class UserPrivateDoc extends GsDoc {
  UserPrivateDoc(super.id, super.raw);
  factory UserPrivateDoc.fromMap(String id, Map<String, dynamic> m) => UserPrivateDoc(id, m);

  /// Date of birth text as the profile form saved it
  String get dob => asStr(raw['dob']);
  String get relationship => asStr(raw['relationship']);

  /// Fields kept "only me": {phone, firstName, lastName, about{gender,hand,position,homeCourtId,daysFree,timeFrom,timeTo}}
  Map<String, dynamic> get mine => asMap(raw['mine']);

  /// {weightKg, heightCm, sex ''|m|f, restHr, maxHr, notes, weeklyGoal}: nothing else is allowed by the rules
  Map<String, dynamic> get health => asMap(raw['health']);
  double? get weightKg => asNumOrNull(health['weightKg'])?.toDouble();
  double? get heightCm => asNumOrNull(health['heightCm'])?.toDouble();
  String get sex => asStr(health['sex']);
  int? get restHr => asIntOrNull(health['restHr']);
  int? get maxHr => asIntOrNull(health['maxHr']);
  String get notes => asStr(health['notes']);
  int? get weeklyGoal => asIntOrNull(health['weeklyGoal']);
}

/// userPrivate/{uid}/pushLog/{logId}: pushes sent to me (written by the push sender, read only here)
class PushLogDoc extends GsDoc {
  PushLogDoc(super.id, super.raw);
  factory PushLogDoc.fromMap(String id, Map<String, dynamic> m) => PushLogDoc(id, m);

  int? get atMs => flexMillis(raw['at']);
  String get title => asStr(raw['title']);
  String get body => asStr(raw['body']);
  String get kind => asStr(raw['kind']);
  String get url => asStr(raw['url']);
}

/// pushTokens/{uid}: {lang, updatedAt, tokens: {token: {at, ua}}}. Owner only.
class PushTokenDoc extends GsDoc {
  PushTokenDoc(super.id, super.raw);
  factory PushTokenDoc.fromMap(String id, Map<String, dynamic> m) => PushTokenDoc(id, m);

  String get lang => asStr(raw['lang']);
  int? get updatedAtMs => flexMillis(raw['updatedAt']);

  /// token -> {at, ua, platform?}
  Map<String, dynamic> get tokens => asMap(raw['tokens']);
}

/// images/{id}: {data: "data:image/jpeg;base64,...", kind, createdBy, createdAt}. Referenced as "img:{id}".
class ImageDoc extends GsDoc {
  ImageDoc(super.id, super.raw);
  factory ImageDoc.fromMap(String id, Map<String, dynamic> m) => ImageDoc(id, m);

  /// The data URL
  String get data => asStr(raw['data']);
  String get kind => asStr(raw['kind'], 'image');
  String get createdBy => asStr(raw['createdBy']);
  int? get createdAtMs => flexMillis(raw['createdAt']);

  /// "img:{id}" reference of this image
  String get ref => 'img:$id';

  /// js/storage.js isImgRef
  static bool isRef(Object? v) => v is String && v.startsWith('img:');

  /// The id inside an "img:{id}" reference, null when [v] is not one
  static String? idOf(Object? v) => isRef(v) ? (v as String).substring(4) : null;
}

/// qrcodes/{uid}: payment QR images by type: {main?, {type}: "img:{id}"|dataURL, ...}. Everyone signed in reads it.
class QrDoc extends GsDoc {
  QrDoc(super.id, super.raw);
  factory QrDoc.fromMap(String id, Map<String, dynamic> m) => QrDoc(id, m);

  /// Image reference of a type (key as in js QR_TYPES), null when empty
  String? image(String type) {
    final v = raw[type];
    return v is String && v.isNotEmpty ? v : null;
  }

  /// Types that have an image
  List<String> get types => [for (final e in raw.entries) if (e.value is String && (e.value as String).isNotEmpty) e.key];
}

/// settings/app (legacy group settings from before groups) and settings/qrCodes.
class AppSettingsDoc extends GsDoc {
  AppSettingsDoc(super.id, super.raw);
  factory AppSettingsDoc.fromMap(String id, Map<String, dynamic> m) => AppSettingsDoc(id, m);

  int? get maxPoints => asIntOrNull(raw['maxPoints']);
  int? get minPlayers => asIntOrNull(raw['minPlayers']);
  Map<String, dynamic> get courtPrices => asMap(raw['courtPrices']);
}

/// trash/{id}: a deleted item for 30 days. {kind, collection, docId, label, groupId, deletedBy, deletedAt, data} or,
/// for a single field, {field, value} instead of data.
class TrashDoc extends GsDoc {
  TrashDoc(super.id, super.raw);
  factory TrashDoc.fromMap(String id, Map<String, dynamic> m) => TrashDoc(id, m);

  String get kind => asStr(raw['kind']);
  String get collection => asStr(raw['collection']);
  String get docId => asStr(raw['docId']);
  String get label => asStr(raw['label']);
  String get groupId => asStr(raw['groupId']);
  String get deletedBy => asStr(raw['deletedBy']);
  int? get deletedAtMs => flexMillis(raw['deletedAt']);

  /// The whole deleted document (null for a field entry)
  Map<String, dynamic>? get data => asMapOrNull(raw['data']);
  String? get field => asStrOrNull(raw['field']);
  Object? get value => raw['value'];

  /// Days left before the sender purges it (js/trash.js TRASH_DAYS = 30)
  int daysLeft(DateTime now, {int trashDays = 30}) {
    final at = deletedAtMs;
    if (at == null) return 0;
    final left = ((at + trashDays * 86400000 - now.millisecondsSinceEpoch) / 86400000).ceil();
    return left < 0 ? 0 : left;
  }
}

/// gear/{id}: rackets and shoes. {uid, kind racket|shoes|other, name, brand, photo, main, weight, string, tension,
/// shoeSize, note, forSale, salePrice, saleCurrency, saleScope, sold}
class GearDoc extends GsDoc {
  GearDoc(super.id, super.raw);
  factory GearDoc.fromMap(String id, Map<String, dynamic> m) => GearDoc(id, m);

  String get uid => asStr(raw['uid']);

  /// racket | shoes | other (rules)
  String get kind => asStr(raw['kind'], 'other');
  String get name => asStr(raw['name']);
  String get brand => asStr(raw['brand']);
  String? get photo => asStrOrNull(raw['photo']);
  bool get main => raw['main'] == true;
  String get weight => asStr(raw['weight']);
  String get string => asStr(raw['string']);
  String get tension => asStr(raw['tension']);
  String get shoeSize => asStr(raw['shoeSize']);
  String get note => asStr(raw['note']);
  bool get forSale => raw['forSale'] == true;
  double? get salePrice => asNumOrNull(raw['salePrice'])?.toDouble();
  String get saleCurrency => asStr(raw['saleCurrency']);

  /// Who sees the sale: group | public (js/social.js)
  String get saleScope => asStr(raw['saleScope']);
  bool get sold => raw['sold'] == true;
}

/// The key lists firestore.rules enforces with hasOnly. Never write a key outside these.
class PrivateKeys {
  PrivateKeys._();
  static const health = ['weightKg', 'heightCm', 'sex', 'restHr', 'maxHr', 'notes', 'weeklyGoal'];
  static const mine = ['phone', 'firstName', 'lastName', 'about'];
  static const mineAbout = ['gender', 'hand', 'position', 'homeCourtId', 'daysFree', 'timeFrom', 'timeTo'];
  static const scorer = ['uid', 'dev', 'name'];
  static const hof = [
    'v', 'sid', 'gid', 'date', 'n', 'champion', 'runnerUp', 'third', 'finalScore', 'finalGames', 'outs', 'createdBy', 'createdAt'
  ];
  static const hofTeam = ['uids', 'names'];

  /// members: a normal member may change only these (rules members update)
  static const memberSelf = ['nick', 'level', 'message', 'lastSeen', 'code'];

  /// groups: editConfig holders may change only these
  static const groupConfig = ['courtPrices', 'minPlayers', 'defaultCourtPayer', 'defaultShuttlePayer'];
}
