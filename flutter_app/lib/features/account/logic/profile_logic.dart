/// js/profile.js pure logic: who sees which field, the public / "only me" split, ages.
library;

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

const List<String> visChoices = ['everyone', 'groups', 'me'];

/// js profileVis
String profileVis(Map<String, dynamic>? vis, String key) {
  final v = vis?[key];
  return v is String && v.isNotEmpty ? v : (visDefault[key] ?? 'groups');
}

/// js canSeeField. [isSelf] = it is my own profile. [sameGroup] = the owner is in one of my groups.
bool canSeeField({required Map<String, dynamic>? vis, required String key, required bool isSelf, required bool sameGroup}) {
  if (isSelf) return true;
  final v = profileVis(vis, key);
  if (v == 'everyone') return true;
  if (v == 'me') return false;
  return sameGroup;
}

int? ageFromYear(int? y, {DateTime? now}) => y == null || y == 0 ? null : (now ?? DateTime.now()).year - y;

/// js ageFromDob ("yyyy-mm-dd")
int? ageFromDob(String? dob, {DateTime? now}) {
  if (dob == null || dob.isEmpty) return null;
  final d = DateTime.tryParse('${dob}T00:00:00');
  if (d == null) return null;
  final n = now ?? DateTime.now();
  var a = n.year - d.year;
  if (n.month < d.month || (n.month == d.month && n.day < d.day)) a--;
  return a;
}

/// js MINE_ABOUT_VIS: which vis switch hides which about field
const Map<String, String> mineAboutVis = {
  'gender': 'gender',
  'hand': 'hand',
  'position': 'position',
  'homeCourtId': 'homeCourtId',
  'daysFree': 'daysFree',
  'timeFrom': 'daysFree',
  'timeTo': 'daysFree',
};

class ProfileSplit {
  ProfileSplit(this.pub, this.mine, this.any);

  /// what users/{uid} gets: {phone, firstName, lastName, about}
  final Map<String, dynamic> pub;

  /// what userPrivate/{uid}.mine gets: {phone?, firstName?, lastName?, about{}}
  final Map<String, dynamic> mine;
  final bool any;
}

/// js profileSplitMine: a field whose vis is "me" goes to userPrivate.mine and is cleared (null) in users/{uid}.
ProfileSplit profileSplitMine(Map<String, dynamic>? vals, Map<String, dynamic>? vis) {
  vals ??= {};
  vis ??= {};
  final pub = <String, dynamic>{
    'phone': vals['phone'],
    'firstName': vals['firstName'],
    'lastName': vals['lastName'],
    'about': Map<String, dynamic>.from((vals['about'] as Map?) ?? {}),
  };
  final mineAbout = <String, dynamic>{};
  final mine = <String, dynamic>{'about': mineAbout};
  var any = false;
  bool hide(Object? v) => v == 'me';
  bool has(Object? v) => v != null && v != '' && !(v is List && v.isEmpty);
  if (hide(vis['phone']) && has(pub['phone'])) {
    mine['phone'] = pub['phone'];
    pub['phone'] = null;
    any = true;
  }
  if (hide(vis['fullName'])) {
    if (has(pub['firstName'])) {
      mine['firstName'] = pub['firstName'];
      pub['firstName'] = null;
      any = true;
    }
    if (has(pub['lastName'])) {
      mine['lastName'] = pub['lastName'];
      pub['lastName'] = null;
      any = true;
    }
  }
  final about = pub['about'] as Map<String, dynamic>;
  for (final e in mineAboutVis.entries) {
    final v = about[e.key];
    if (hide(vis[e.value]) && v != null && !(v is List && v.isEmpty)) {
      mineAbout[e.key] = v;
      about[e.key] = null;
      any = true;
    }
  }
  return ProfileSplit(pub, mine, any);
}

/// The form of the About card, as the web aboutForm
class AboutForm {
  AboutForm({
    this.name = '',
    this.phone = '',
    this.firstName = '',
    this.lastName = '',
    this.nickname = '',
    this.gender = '',
    this.selfLevel = '',
    this.hand = '',
    this.position = '',
    this.homeCourtId = '',
    List<int>? daysFree,
    this.relationship = '',
    this.timeFrom = '',
    this.timeTo = '',
    this.dob = '',
    Map<String, String>? vis,
  })  : daysFree = daysFree ?? <int>[],
        vis = vis ?? Map<String, String>.from(visDefault);

  String name, phone, firstName, lastName, nickname, gender, selfLevel, hand, position, homeCourtId, relationship, timeFrom, timeTo, dob;
  List<int> daysFree;
  Map<String, String> vis;
}

class AboutSaveResult {
  AboutSaveResult({this.errorKey, this.userUpdate, this.privateDoc});
  final String? errorKey;

  /// fields merged into users/{uid}
  final Map<String, dynamic>? userUpdate;

  /// fields merged into userPrivate/{uid} (dob, relationship, mine)
  final Map<String, dynamic>? privateDoc;
}

/// js saveAbout: validation + the two documents to write. [today] ISO date for the future check.
AboutSaveResult buildAboutSave(AboutForm f, {required DateTime now, bool phoneOnScreen = true}) {
  final name = f.name.trim();
  if (name.isEmpty) return AboutSaveResult(errorKey: 'displayName');
  String? phone;
  if (f.phone.isNotEmpty) {
    if (f.phone.length != 8) return AboutSaveResult(errorKey: 'phoneInvalid');
    phone = '+85620${f.phone}';
  }
  final age = ageFromDob(f.dob, now: now);
  final today = '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  if (f.dob.isNotEmpty && (age == null || age < 0 || age > 100 || f.dob.compareTo(today) > 0)) {
    return AboutSaveResult(errorKey: 'dobInvalid');
  }
  if (f.timeFrom.isNotEmpty && f.timeTo.isNotEmpty && f.timeTo.compareTo(f.timeFrom) <= 0) {
    return AboutSaveResult(errorKey: 'timeRangeInvalid');
  }
  String? nn(String s) => s.isEmpty ? null : s;
  final about = <String, dynamic>{
    'gender': nn(f.gender),
    'selfLevel': nn(f.selfLevel),
    'hand': nn(f.hand),
    'position': nn(f.position),
    'homeCourtId': nn(f.homeCourtId),
    'daysFree': ([...f.daysFree]..sort()),
    'timeFrom': nn(f.timeFrom),
    'timeTo': nn(f.timeTo),
    'birthYear': f.dob.isNotEmpty && f.vis['age'] != 'me' ? int.parse(f.dob.substring(0, 4)) : null,
    'relationship': f.relationship.isNotEmpty && f.vis['relationship'] != 'me' ? f.relationship : null,
  };
  final vis = <String, dynamic>{for (final k in visDefault.keys) k: f.vis[k] ?? visDefault[k]};
  final sp = profileSplitMine({
    'phone': phone,
    'firstName': nn(f.firstName.trim()),
    'lastName': nn(f.lastName.trim()),
    'about': about,
  }, vis);
  return AboutSaveResult(
    userUpdate: {
      'displayName': name,
      'firstName': sp.pub['firstName'],
      'lastName': sp.pub['lastName'],
      'nickname': nn(f.nickname.trim()),
      'phone': sp.pub['phone'],
      'about': sp.pub['about'],
      'vis': vis,
      'selfLevel': nn(f.selfLevel),
    },
    privateDoc: {'dob': nn(f.dob), 'relationship': nn(f.relationship), 'mine': sp.mine},
  );
}
