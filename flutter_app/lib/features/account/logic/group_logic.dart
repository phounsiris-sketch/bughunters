/// js/groups.js pure logic: invite codes and links, join rules, the group form, roles.
library;

import 'dart:math';

import '../../../core/core.dart';
import 'phone.dart';

const String _abc = 'abcdefghjkmnpqrstuvwxyz23456789';

/// js _shortId(n): lower case letters without look-alikes
String shortId(int n, {Random? rng}) {
  final r = rng ?? Random.secure();
  return List.generate(n, (_) => _abc[r.nextInt(_abc.length)]).join();
}

/// js _newInviteCode: 6 upper case characters
String newInviteCode({Random? rng}) => shortId(6, rng: rng).toUpperCase();

/// js parseInviteText: "...#join=<gid>.<code>", "/join/<gid>.<code>" or "<gid>.<code>"
({String gid, String code})? parseInviteText(String? text) {
  final s = text ?? '';
  final m = RegExp(r'join[=/]([a-z0-9]+)\.([A-Za-z0-9]+)').firstMatch(s) ?? RegExp(r'^([a-z0-9]+)\.([A-Za-z0-9]+)$').firstMatch(s.trim());
  if (m == null) return null;
  return (gid: m.group(1)!, code: m.group(2)!.toUpperCase());
}

/// The link shared from the group settings: the app deep link /join/<gid>.<code>
String inviteLink(String baseUrl, String gid, String code) => '${baseUrl.replaceAll(RegExp(r'/+$'), '')}/join/$gid.$code';

/// How a join goes (js joinGroup): invite-only without a code is refused; an open public group joins at once;
/// a public group with joinMode ask makes a pending request.
enum JoinKind { refused, withCode, open, ask }

JoinKind joinKindFor({required String type, required String joinMode, required bool hasCode}) {
  final public = type == 'public';
  if (hasCode) return JoinKind.withCode;
  if (public && joinMode == 'ask') return JoinKind.ask;
  if (public && joinMode == 'open') return JoinKind.open;
  return JoinKind.refused;
}

/// The members/{gid}_{uid} doc of a join (field set exactly as the web writes it; the rules check them)
Map<String, dynamic> joinMemberDoc({
  required String gid,
  required String uid,
  required JoinKind kind,
  required int nowMs,
  String? code,
  String? message,
  String? level,
}) =>
    {
      'gid': gid,
      'uid': uid,
      'role': 'member',
      'perms': <String, dynamic>{},
      'status': kind == JoinKind.ask ? 'pending' : 'active',
      'joinedAt': nowMs,
      'level': level != null && level.isNotEmpty ? level : null,
      if (code != null && code.isNotEmpty) 'code': code,
      if (message != null && message.isNotEmpty) 'message': message,
    };

/// The form of a new / edited group (js newGroupForm / groupEditForm)
class GroupForm {
  GroupForm({
    this.name = '',
    this.type = 'private',
    this.joinMode = 'invite',
    this.city = 'Vientiane',
    this.currency = 'LAK',
    this.lang = 'la',
    this.minPlayers = 4,
    this.maxPoints = '31',
    this.description = '',
    List<int>? usualDays,
    this.usualTime = '',
    this.usualTimeTo = '',
  }) : usualDays = usualDays ?? <int>[];

  String name, type, joinMode, city, currency, lang, maxPoints, description, usualTime, usualTimeTo;
  int minPlayers;
  List<int> usualDays;

  factory GroupForm.from(GroupDoc g) => GroupForm(
        name: g.name,
        type: g.type,
        joinMode: g.joinMode,
        city: g.city.isEmpty ? 'Vientiane' : g.city,
        currency: g.currency.wire,
        lang: g.lang.isEmpty ? 'la' : g.lang,
        minPlayers: g.minPlayers,
        maxPoints: g.maxPoints == 30 ? '30' : '31',
        description: g.description,
        usualDays: [...g.usualDays.map(int.tryParse).whereType<int>()],
        usualTime: g.usualTime,
        usualTimeTo: g.usualTimeTo,
      );

  /// js groupFormSet: type switches the join mode
  void setType(String v) {
    type = v;
    joinMode = v == 'public' ? 'ask' : 'invite';
  }

  /// js renderGroupForm normalisation: private is always invite, public never invite
  void normalise() {
    if (type == 'public' && joinMode == 'invite') joinMode = 'ask';
    if (type == 'private') joinMode = 'invite';
  }

  /// js _groupDataFrom
  Map<String, dynamic> toData() {
    normalise();
    return {
      'name': name.trim(),
      'type': type,
      'joinMode': joinMode,
      'city': city,
      'currency': currency,
      'lang': lang,
      'minPlayers': minPlayers <= 0 ? 4 : minPlayers,
      'maxPoints': maxPoints == '30' ? 30 : 31,
      'description': description.trim(),
      'usualDays': usualDays,
      'usualTime': usualTime,
      'usualTimeTo': usualTimeTo,
    };
  }

  /// i18n key of the first problem, null when fine (js submitNewGroup / saveGroupSettings)
  String? validate() {
    if (name.trim().length < 3) return 'groupNameTooShort';
    if (!timeRangeOk(usualTime, usualTimeTo)) return 'timeRangeInvalid';
    return null;
  }
}

/// Docs of a brand new group, written in one batch (js submitNewGroup): the group, its secret, my owner membership
Map<String, Map<String, dynamic>> newGroupDocs({
  required String gid,
  required String uid,
  required GroupForm form,
  required String inviteCode,
  required int nowMs,
}) =>
    {
      'groups/$gid': {...form.toData(), 'ownerId': uid, 'createdAt': nowMs, 'courtPrices': <String, dynamic>{}},
      'groupSecrets/$gid': {'inviteCode': inviteCode},
      'members/${MemberDoc.idFor(gid, uid)}': {
        'gid': gid,
        'uid': uid,
        'role': 'owner',
        'perms': <String, dynamic>{},
        'status': 'active',
        'joinedAt': nowMs,
      },
    };

/// js PERMISSIONS keys
const List<String> permissionKeys = ['createPoll', 'editSession', 'editBill', 'editConfig'];

/// Member edit (js showMemberModal): role, level and the four rights
Map<String, dynamic> memberEditFields({required String role, required Map<String, bool> perms, String? level}) => {
      'role': role == 'admin' ? 'admin' : 'member',
      'perms': {for (final k in permissionKeys) k: perms[k] == true},
      'level': level != null && level.isNotEmpty ? level : null,
    };

/// Sort of the member list: owner, admin, member, then by name
int memberRank(String role) => const {'owner': 0, 'admin': 1, 'member': 2}[role] ?? 2;

/// Can I delete the group? owner or app owner
bool canDeleteGroup({required GroupDoc g, required String? uid, required bool superAdmin}) => superAdmin || g.ownerId == uid;

/// Collections wiped when a group is deleted, in order (data first while still owner, then members, then group)
const List<String> groupDeleteCollections = ['polls', 'sessions', 'matches', 'shuttlecocks', 'groupCourts'];

/// Split a list in parts of at most [n] (js chunks of 400 writes)
List<List<T>> chunk<T>(List<T> list, int n) => [for (var i = 0; i < list.length; i += n) list.sublist(i, i + n > list.length ? list.length : i + n)];
