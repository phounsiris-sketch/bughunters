import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../state/prefs.dart';

/// Translations. The key names are the web app's (js/i18n.js, about 2,050 keys per language), extracted
/// once by tool/extract_i18n.py into assets/i18n/en.json and la.json, so QA docs and owner review map 1:1.
///
/// NOTE: the Lao strings have never been reviewed by a native speaker (owner review comes later and never
/// blocks). A missing Lao key falls back to English and is logged in debug builds.
///
/// Usage:
///   t('loginTitle')                          global helper (non-widget code, tests)
///   context.t('repeatTimes', {'n': 3})       in a build method: rebuilds the widget when the language changes
///   tr(...) is an alias of t(...)
/// New Flutter-only strings use the prefix `fl_` (see assets/i18n/*.json) so they are easy to review.
class I18n extends ChangeNotifier {
  I18n({required Map<String, String> en, required Map<String, String> la, String lang = defaultLang, SharedPreferences? prefs})
      : _en = en,
        _la = la,
        _lang = _norm(lang),
        _prefs = prefs;

  /// First run: Lao (the group's main language), like the web app.
  static const String defaultLang = 'la';

  /// The current instance used by the global [t]. Set by [I18n.load] / [I18n.install].
  static I18n instance = I18n(en: const {}, la: const {});

  final Map<String, String> _en;
  final Map<String, String> _la;
  final SharedPreferences? _prefs;
  String _lang;
  final Set<String> _warned = <String>{};

  static String _norm(String l) => l == 'en' ? 'en' : 'la';

  /// Reads assets/i18n/en.json and la.json and the saved language.
  static Future<I18n> load({SharedPreferences? prefs, AssetBundle? bundle}) async {
    final b = bundle ?? rootBundle;
    Future<Map<String, String>> read(String name) async {
      final raw = jsonDecode(await b.loadString('assets/i18n/$name.json')) as Map<String, dynamic>;
      return raw.map((k, v) => MapEntry(k, v.toString()));
    }

    // fl_* strings (Flutter only) are merged over the extracted web strings
    final en = {...await read('en'), ...await read('fl_en')};
    final la = {...await read('la'), ...await read('fl_la')};
    final i = I18n(en: en, la: la, lang: prefs?.getString(PrefKeys.lang) ?? defaultLang, prefs: prefs);
    I18n.instance = i;
    return i;
  }

  /// Makes this the instance behind the global [t] (tests).
  void install() => I18n.instance = this;

  String get lang => _lang;
  bool get isLao => _lang == 'la';

  /// Language of the web `<html lang>`: "lo" for Lao
  String get localeCode => isLao ? 'lo' : 'en';

  /// Switch language ('en' or 'la') and save it.
  Future<void> setLang(String lang) async {
    final l = _norm(lang);
    if (l == _lang) return;
    _lang = l;
    notifyListeners();
    await _prefs?.setString(PrefKeys.lang, l);
  }

  Future<void> toggle() => setLang(_lang == 'la' ? 'en' : 'la');

  /// Number of keys in a language (tests and the extract check)
  int count(String lang) => (lang == 'en' ? _en : _la).length;

  bool has(String key, [String? lang]) => ((lang ?? _lang) == 'en' ? _en : _la).containsKey(key);

  /// Look up [key] in the current language (Lao falls back to English, then to the key itself), then replace
  /// `{name}` placeholders with [args].
  String t(String key, [Map<String, Object?>? args]) {
    String? s = _lang == 'en' ? _en[key] : _la[key];
    if (s == null) {
      if (_lang != 'en') _warnMissing(key);
      s = _en[key] ?? key;
    }
    if (args == null || args.isEmpty) return s;
    var out = s;
    args.forEach((k, v) => out = out.replaceAll('{$k}', '${v ?? ''}'));
    return out;
  }

  void _warnMissing(String key) {
    if (kDebugMode && _warned.add(key)) debugPrint('i18n: no Lao text for "$key", using English');
  }
}

/// Global lookup in the current language. See [I18n].
String t(String key, [Map<String, Object?>? args]) => I18n.instance.t(key, args);

/// Alias of [t] with the same arguments (the web uses `t(key).replace("{n}", n)`).
String tr(String key, [Map<String, Object?>? args]) => I18n.instance.t(key, args);

/// Provides the [I18n] to the widget tree so `context.t` rebuilds on a language switch.
class I18nScope extends InheritedNotifier<I18n> {
  const I18nScope({super.key, required I18n i18n, required super.child}) : super(notifier: i18n);

  static I18n of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<I18nScope>();
    return scope?.notifier ?? I18n.instance;
  }
}

extension I18nContext on BuildContext {
  /// Translate in a build method; the widget rebuilds when the language changes.
  String t(String key, [Map<String, Object?>? args]) => I18nScope.of(this).t(key, args);

  /// Current language code: 'la' or 'en'
  String get lang => I18nScope.of(this).lang;
}

/// The loaded [I18n]. Overridden in main() with the instance loaded from assets. To switch language call
/// `ref.read(i18nProvider).setLang('en')` or `.toggle()`; widgets using `context.t` rebuild by themselves.
final i18nProvider = Provider<I18n>((ref) => I18n.instance);
