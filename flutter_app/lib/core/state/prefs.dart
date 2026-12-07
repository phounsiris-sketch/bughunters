import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences, loaded once in main() before runApp and handed in with an override:
/// `sharedPrefsProvider.overrideWithValue(await SharedPreferences.getInstance())`.
/// Tests use `SharedPreferences.setMockInitialValues({...})` first.
final sharedPrefsProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPrefsProvider must be overridden in main() / in the test ProviderScope'),
);

/// SharedPreferences keys kept from the web app's localStorage (same names), plus the new iconStyle.
class PrefKeys {
  PrefKeys._();
  static const lang = 'lang';
  static const theme = 'theme';
  static const palette = 'palette';
  static const paletteLight = 'paletteLight';
  static const special = 'special';
  static const iconStyle = 'iconStyle';

  /// js localStorage "group": the group on screen
  static const group = 'group';
}
