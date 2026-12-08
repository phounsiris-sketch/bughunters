import '../../core/core.dart';

/// Flutter-only strings of this package (prefix `fl_p6_`). They live here, not in assets/i18n, because this package may
/// write only inside lib/features/places_social. P0 can merge them into assets/i18n/fl_en.json later (English only for
/// now; a missing Lao text falls back to English like every other key).
const Map<String, String> p6Strings = {
  'fl_liveReadOnly': 'This build is read only on the live data. Use the test build to save changes.',
  'fl_p6_noGroupCourts': 'No courts yet',
  'fl_p6_mapTilesCredit': '© OpenStreetMap',
  'fl_p6_pushNeedsSetup': 'Notifications are not set up on this phone yet',
  'fl_p6_pushDenied': 'Notifications are blocked in the phone settings',
  'fl_p6_copySummary': 'Copy summary',
  'fl_p6_copied': 'Copied',
  'fl_p6_photoFailed': 'Could not use this photo',
  'fl_p6_storyShown': 'Who can see your story',
  'fl_p6_healthPrivateNote': 'Only you can see this. It is never sent anywhere else.',
  'fl_p6_noPlayers': 'Nobody yet',
  'fl_p6_openInMaps': 'Open in Maps',
  'fl_p6_loadError': 'Could not load',
  'fl_p6_tryAgain': 'Try again',
  'fl_p6_noGpsPermission': 'Location permission is off',
  'fl_p6_pinThisPlace': 'Pin here',
};

/// Look up a key: the shared translations first (web keys), then this package's own English strings.
String tx(String key, [Map<String, Object?>? args]) {
  if (I18n.instance.has(key)) return t(key, args);
  var s = p6Strings[key] ?? key;
  args?.forEach((k, v) => s = s.replaceAll('{$k}', '${v ?? ''}'));
  return s;
}
