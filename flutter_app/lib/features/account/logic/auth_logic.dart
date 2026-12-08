/// js/auth.js pure logic: error keys, mail cooldown, register validation.
library;

/// Firebase error code -> i18n key (js authErrorMessage). null = show the raw message.
String? authErrorKey(String? code) => const {
      'invalid-email': 'errInvalidEmail',
      'missing-password': 'errPasswordShort',
      'weak-password': 'errPasswordShort',
      'email-already-in-use': 'errEmailInUse',
      'invalid-credential': 'errWrongLogin',
      'invalid-login-credentials': 'errWrongLogin',
      'wrong-password': 'errWrongLogin',
      'user-not-found': 'errWrongLogin',
      'too-many-requests': 'errTooMany',
      'network-request-failed': 'errNetwork',
      'operation-not-allowed': 'errPasswordDisabled',
    }[(code ?? '').replaceFirst('auth/', '')];

/// One e-mail request per minute (js MAIL_COOLDOWN_S)
const int mailCooldownS = 60;

/// Seconds left before [kind] may send again; [lastMarkMs] = the saved mark, 0 = never
int mailWait(int lastMarkMs, DateTime now) {
  final left = ((lastMarkMs + mailCooldownS * 1000 - now.millisecondsSinceEpoch) / 1000).ceil();
  return left < 0 ? 0 : left;
}

/// Result of checking the sign-in / register form: an i18n key for the toast, or null when fine
String? validateAuth({
  required bool register,
  required String email,
  required String password,
  String name = '',
  String phoneInput = '',
  String password2 = '',
}) {
  if (email.trim().isEmpty) return 'enterEmail';
  if (password.length < 6) return 'errPasswordShort';
  if (!register) return null;
  final d = phoneInput.replaceAll(RegExp(r'\D'), '');
  if (d.isNotEmpty && d.length != 8) return 'phoneInvalid';
  if (name.trim().isEmpty) return 'displayName';
  if (password != password2) return 'errPasswordMismatch';
  return null;
}

/// The name remembered until the profile document is written (localStorage "pendingProfile")
class PendingProfile {
  const PendingProfile({required this.email, required this.name, this.phone});
  final String email;
  final String name;
  final String? phone;

  Map<String, dynamic> toJson() => {'email': email.toLowerCase(), 'name': name, 'phone': phone};

  static PendingProfile? fromJson(Object? j) {
    if (j is! Map) return null;
    final n = j['name'], e = j['email'];
    if (n is! String || n.isEmpty || e is! String) return null;
    final p = j['phone'];
    return PendingProfile(email: e, name: n, phone: p is String && p.isNotEmpty ? p : null);
  }

  /// Does this pending profile belong to the signed-in e-mail?
  bool matches(String? userEmail) => userEmail != null && email == userEmail.toLowerCase();
}

/// What the user doc of a new account holds (js _createProfileFromPending). createdAt is a server timestamp
/// marker added by the writer, not here.
Map<String, dynamic> newProfileFields({required String email, required String name, String? phone}) =>
    {'email': email, 'displayName': name, 'phone': phone, 'avatarUrl': null};

/// Subscription mock step (js subscription.js): plans and keys
const List<({String id, int price, String perKey, bool best})> subPlans = [
  (id: 'month', price: 30000, perKey: 'subPerMonth', best: false),
  (id: 'year', price: 300000, perKey: 'subPerYear', best: true),
];
