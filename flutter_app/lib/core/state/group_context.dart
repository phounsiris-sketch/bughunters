import '../constants.dart';
import '../models/group_models.dart';

/// Which group is on screen. Same rule as js/groups.js: the group saved on the phone if I am an active member,
/// else `main` if I am in it, else the first active membership (members come in doc id order = group id order).
String? pickCurrentGroupId({required Iterable<MemberDoc> memberships, String? saved}) {
  final active = [for (final m in memberships) if (m.isActive) m.gid]..sort();
  if (saved != null && active.contains(saved)) return saved;
  if (active.contains('main')) return 'main';
  return active.isEmpty ? null : active.first;
}

/// js perms.js isSuperAdmin: the app owner's verified email
bool isSuperAdminEmail(String? email) => email != null && email.toLowerCase() == superAdminEmail;

/// js perms.js can(key) for the current member: owner / admin can do everything, a member what perms grants.
/// The app owner can do everything in every group (firestore.rules isSuper).
bool memberCan(MemberDoc? member, String perm, {bool superAdmin = false}) => superAdmin || (member?.can(perm) ?? false);
