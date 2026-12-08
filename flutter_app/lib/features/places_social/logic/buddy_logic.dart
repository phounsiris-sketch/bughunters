import '../../../core/core.dart';
import 'public_rules.dart';

/// Port of js/social.js buddy matching (tests/buddy-calendar.test.js) and invite helpers.

const int maxOpenInvites = 5;

/// js _buddyDays: weekdays (0 = Sunday) a buddy is free: the ones set for buddies, else profile days when I may see them.
List<int> buddyDays(UserDoc u, {bool canSeeDaysFree = true}) {
  final days = u.buddy['days'];
  if (days is List && days.isNotEmpty) return days.whereType<num>().map((e) => e.toInt()).toList();
  final a = u.about['daysFree'];
  if (a is List && canSeeDaysFree) return a.whereType<num>().map((e) => e.toInt()).toList();
  return const [];
}

/// Weekday of an ISO date in js numbering (0 = Sunday)
int jsWeekday(String iso) {
  final p = iso.split('-').map(int.parse).toList();
  return DateTime.utc(p[0], p[1], p[2]).weekday % 7;
}

bool buddyFreeOn(UserDoc u, String iso, {bool canSeeDaysFree = true}) =>
    buddyDays(u, canSeeDaysFree: canSeeDaysFree).contains(jsWeekday(iso));

class BuddyFilter {
  const BuddyFilter({this.looking = '', this.level = ''});
  final String looking;
  final String level;
}

/// js _buddyMatches. [pickedDay] null = ignore the calendar.
List<UserDoc> buddyMatches(
  List<UserDoc> buddies, {
  required String me,
  required String city,
  BuddyFilter filter = const BuddyFilter(),
  String? pickedDay,
  bool Function(UserDoc u)? isBlockedPair,
  bool Function(UserDoc u)? canSeeDaysFree,
}) {
  return buddies.where((u) {
    final bb = u.buddy;
    if (u.id == me) return false;
    if (isBlockedPair != null && isBlockedPair(u)) return false;
    final bcity = City.norm(bb['city'] as String?);
    if (!(city == 'all' || bcity.isEmpty || bcity == city)) return false;
    if (filter.looking.isNotEmpty && !((bb['lookingFor'] as List?) ?? const []).contains(filter.looking)) return false;
    if (filter.level.isNotEmpty && u.selfLevel?.wire != filter.level) return false;
    if (pickedDay != null && pickedDay.isNotEmpty) {
      if (!buddyFreeOn(u, pickedDay, canSeeDaysFree: canSeeDaysFree?.call(u) ?? true)) return false;
    }
    return true;
  }).toList();
}

/// Calendar counts: how many buddies are free each of the next [days] days
Map<String, int> buddyFreeCounts(List<UserDoc> pool, String todayIso, {int days = 120}) {
  final out = <String, int>{};
  for (var k = 0; k < days; k++) {
    final d = addDays(todayIso, k);
    final free = pool.where((u) => buddyFreeOn(u, d)).length;
    if (free > 0) out[d] = free;
  }
  return out;
}

/// js inviteDates: one date, or one per week when it repeats
List<String> inviteDates(InviteDoc i) {
  if (i.date.isEmpty) return const [];
  final n = (i.repeatWeeks ?? 1).clamp(1, 12);
  return [for (var k = 0; k < n; k++) addDays(i.date, 7 * k)];
}

String nextInviteDate(InviteDoc i, String todayIso) {
  final d = inviteDates(i).where((x) => x.compareTo(todayIso) >= 0).toList();
  return d.isNotEmpty ? d.first : i.date;
}

bool inviteUpcoming(InviteDoc i, String todayIso) => i.date.isEmpty || nextInviteDate(i, todayIso).compareTo(todayIso) >= 0;

/// js canInvite: their "who may invite me" setting
bool canInvite(UserDoc u, {required bool inMyGroup, required bool playedTogether}) {
  final p = (u.buddy['whoCanInvite'] as String?) ?? 'groups';
  if (p == 'anyone') return true;
  if (p == 'groups') return inMyGroup;
  return playedTogether;
}

/// js showInviteModal message check: no links or long numbers
bool inviteMessageHasLink(String msg) => RegExp(r'https?:|www\.|\d{6,}', caseSensitive: false).hasMatch(msg);

/// The invite doc written by the sender (js showInviteModal). Status pending only (rules).
Map<String, dynamic> newInviteData({
  required String from,
  required String to,
  required String message,
  required int nowMs,
  String? gameId,
  required String date,
  required String time,
  String? courtId,
  String courtName = '',
  int weeks = 1,
}) =>
    {
      'from': from,
      'to': to,
      'status': 'pending',
      'message': message,
      'createdAt': nowMs,
      'gameId': gameId,
      'date': date,
      'time': time,
      'courtId': courtId,
      'courtName': courtName,
      if (weeks > 1) 'repeatWeeks': weeks,
    };

/// The buddy settings map written to users.buddy (js saveBuddy). Off = {on:false}
Map<String, dynamic> buddySettings({
  required bool on,
  List<String> lookingFor = const [],
  String city = '',
  String timeFrom = '',
  String timeTo = '',
  String times = '',
  String whoCanInvite = 'groups',
  String intro = '',
  List<int> days = const [],
}) {
  if (!on) return {'on': false};
  final d = [...days]..sort();
  return {
    'on': true,
    'lookingFor': lookingFor,
    'city': city,
    'timeFrom': timeFrom.isEmpty ? null : timeFrom,
    'timeTo': timeTo.isEmpty ? null : timeTo,
    'times': timeFrom.isNotEmpty ? (timeTo.isNotEmpty ? '$timeFrom - $timeTo' : timeFrom) : times.trim(),
    'whoCanInvite': whoCanInvite,
    'intro': intro.trim(),
    'days': d,
  };
}

/// Report data (js showReportModal). groupId only for a group-zone report.
Map<String, dynamic> newReportData({
  required String from,
  required String about,
  required String reason,
  required String details,
  required bool inGroup,
  String? groupId,
  required int nowMs,
}) =>
    {
      'from': from,
      'about': about,
      'reason': reason,
      'details': details.trim(),
      'zone': inGroup ? 'group' : 'public',
      'createdAt': nowMs,
      if (inGroup && groupId != null) 'groupId': groupId,
    };

const List<String> reportReasons = ['rude', 'harassment', 'fake', 'noshow', 'other'];

/// js VIS_DEFAULT (profile.js)
const Map<String, String> visDefault = {
  'gender': 'groups',
  'age': 'groups',
  'relationship': 'me',
  'selfLevel': 'everyone',
  'hand': 'everyone',
  'position': 'everyone',
  'homeCourtId': 'groups',
  'daysFree': 'groups',
  'phone': 'groups',
  'story': 'groups',
  'fullName': 'groups',
};

/// js canSeeField: may [me] see this field of [u]? [inMyGroup] = u is in my current group.
bool canSeeField(UserDoc u, String key, {required String me, required bool inMyGroup}) {
  if (u.id == me) return true;
  final v = (u.vis[key] as String?) ?? visDefault[key] ?? 'groups';
  if (v == 'everyone') return true;
  if (v == 'me') return false;
  return inMyGroup;
}

/// js ageFromDob ("yyyy-mm-dd"); null when empty or unreadable
int? ageFromDob(String? dob, DateTime now) {
  if (dob == null || dob.isEmpty) return null;
  final d = DateTime.tryParse(dob);
  if (d == null) return null;
  var a = now.year - d.year;
  if (now.month < d.month || (now.month == d.month && now.day < d.day)) a--;
  return a;
}
