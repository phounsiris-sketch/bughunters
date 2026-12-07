import 'routes.dart';

/// The router's redirect rules as a pure function (unit tested). Rules ported from js/router.js:
///  - while the sign-in state is unknown show /splash
///  - signed out: everything goes to /auth (the wanted place is kept in `?from=`)
///  - signed in: /auth and /splash go to the wanted place or /home
///  - GROUP_PAGES with no current group go to /groups
///  - the join deep link works only signed in (kept in `?from=` through sign-in)
///
/// Returns null to stay where you are.
String? gsRedirect({
  required String location,
  required bool authKnown,
  required bool signedIn,
  required bool groupsKnown,
  required String? currentGroupId,
}) {
  final path = location.split('?').first;
  if (!authKnown) return path == '/splash' ? null : '/splash';
  if (!signedIn) {
    if (path == '/auth') return null;
    return '/auth?from=${Uri.encodeComponent(location)}';
  }
  if (path == '/auth' || path == '/splash') {
    final from = Uri.tryParse(location)?.queryParameters['from'];
    return from != null && from.startsWith('/') && !from.startsWith('/auth') && !from.startsWith('/splash') ? from : '/home';
  }
  final spec = specForLocation(path);
  if (spec != null && spec.groupPage && groupsKnown && currentGroupId == null) return '/groups';
  return null;
}
