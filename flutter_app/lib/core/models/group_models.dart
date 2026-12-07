import 'enums.dart';
import 'field_utils.dart';
import 'gs_doc.dart';

/// groups/{gid}. Readable by every signed-in user (names are not secret; the invite code is in [GroupSecretDoc]).
class GroupDoc extends GsDoc {
  GroupDoc(super.id, super.raw);
  factory GroupDoc.fromMap(String id, Map<String, dynamic> m) => GroupDoc(id, m);

  String get name => asStr(raw['name'], id);

  /// private | public
  String get type => asStr(raw['type'], 'private');
  bool get isPublic => type == 'public';

  /// invite | ask | open (public groups)
  String get joinMode => asStr(raw['joinMode'], 'invite');
  String get city => City.norm(asStrOrNull(raw['city']));
  Currency get currency => Currency.parse(raw['currency']);

  /// Suggested language of the group (a suggestion only)
  String get lang => asStr(raw['lang']);
  int get minPlayers => asInt(raw['minPlayers'], 4);

  /// 30 or 31 (js livescore: cap)
  int get maxPoints => asInt(raw['maxPoints'], 30);
  String get description => asStr(raw['description']);
  List<String> get usualDays => asStrList(raw['usualDays']);
  String get usualTime => asStr(raw['usualTime']);
  String get usualTimeTo => asStr(raw['usualTimeTo']);

  /// courtId -> price per hour set by this group
  Map<String, dynamic> get courtPrices => asMap(raw['courtPrices']);
  String get defaultCourtPayer => asStr(raw['defaultCourtPayer']);
  String get defaultShuttlePayer => asStr(raw['defaultShuttlePayer']);
  String get ownerId => asStr(raw['ownerId']);
  int? get createdAtMs => flexMillis(raw['createdAt']);

  /// "img:{id}" of the group logo
  String? get logo => asStrOrNull(raw['logo']);

  /// true = only admins may share the invite code (rules groupSecrets read)
  bool get adminOnlyInvite => raw['adminOnlyInvite'] == true;
}

/// groupSecrets/{gid}: {inviteCode}. Admins (and members unless adminOnlyInvite) read it.
class GroupSecretDoc extends GsDoc {
  GroupSecretDoc(super.id, super.raw);
  factory GroupSecretDoc.fromMap(String id, Map<String, dynamic> m) => GroupSecretDoc(id, m);

  String get inviteCode => asStr(raw['inviteCode']);
}

/// members/{gid}_{uid}: {gid, uid, role, perms{createPoll, editSession, editBill, editConfig}, status, joinedAt, nick, level, message, lastSeen, code}
class MemberDoc extends GsDoc {
  MemberDoc(super.id, super.raw);
  factory MemberDoc.fromMap(String id, Map<String, dynamic> m) => MemberDoc(id, m);

  /// The document id the rules require
  static String idFor(String gid, String uid) => '${gid}_$uid';

  String get gid => asStr(raw['gid']);
  String get uid => asStr(raw['uid']);
  Role get role => Role.parse(raw['role']);

  /// active | pending
  String get status => asStr(raw['status']);
  bool get isActive => status == 'active';
  Map<String, dynamic> get perms => asMap(raw['perms']);
  int? get joinedAtMs => flexMillis(raw['joinedAt']);
  String get nick => asStr(raw['nick']);

  /// Group level set by an admin or chosen by the member; null when none (normLevel)
  Level? get level => Level.parse(raw['level']);
  String get message => asStr(raw['message']);
  int? get lastSeenMs => flexMillis(raw['lastSeen']);

  /// js/perms.js can(key): owner and admin can do everything, a member only what perms grants.
  bool can(String perm) => role.isAdmin || perms[perm] == true;
}

/// groups/{gid}/hallOfFame/{sid}: the winners of a finished tournament. The rules `hasOnly` the keys in
/// PrivateKeys.hof, so this model never writes anything else.
class HofDoc extends GsDoc {
  HofDoc(super.id, super.raw);
  factory HofDoc.fromMap(String id, Map<String, dynamic> m) => HofDoc(id, m);

  int get v => asInt(raw['v'], 1);
  String get sid => asStr(raw['sid'], id);
  String get gid => asStr(raw['gid']);

  /// yyyy-mm-dd
  String get date => asStr(raw['date']);

  /// Players in the tournament (4 to 20)
  int get n => asInt(raw['n']);

  /// {uids[], names[]} (max 2 each); null when there is none
  Map<String, dynamic>? get champion => asMapOrNull(raw['champion']);
  Map<String, dynamic>? get runnerUp => asMapOrNull(raw['runnerUp']);
  Map<String, dynamic>? get third => asMapOrNull(raw['third']);

  /// "2-1" style text (max 8 chars)
  String get finalScore => asStr(raw['finalScore']);
  List<Map<String, dynamic>> get finalGames => asMapList(raw['finalGames']);

  /// Players who were out (max 4)
  List<Map<String, dynamic>> get outs => asMapList(raw['outs']);
  String get createdBy => asStr(raw['createdBy']);
  int? get createdAtMs => flexMillis(raw['createdAt']);

  static List<String> uidsOf(Map<String, dynamic>? team) => asStrList(team?['uids']);
  static List<String> namesOf(Map<String, dynamic>? team) => asStrList(team?['names']);
}
