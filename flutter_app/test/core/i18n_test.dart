import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/i18n/i18n.dart';
import 'package:godsmash/core/state/prefs.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, String> readJson(String name) {
  final raw = jsonDecode(File('assets/i18n/$name.json').readAsStringSync()) as Map<String, dynamic>;
  return raw.map((k, v) => MapEntry(k, v as String));
}

void main() {
  final en = {...readJson('en'), ...readJson('fl_en')};
  final la = {...readJson('la'), ...readJson('fl_la')};

  test('extracted web strings: about 2,050 keys in both languages, same keys', () {
    expect(readJson('en').length, greaterThan(2000));
    expect(readJson('la').length, readJson('en').length);
    expect(readJson('la').keys.toSet(), readJson('en').keys.toSet());
    // keys keep their web names
    for (final k in ['loginTitle', 'tabPlayers', 'lsSingleGame', 'navHome', 'repeatTimes', 'gameType_md', 'palNavy', 'spHalloween']) {
      expect(en.containsKey(k), isTrue, reason: k);
      expect(la.containsKey(k), isTrue, reason: k);
    }
    // Flutter-only keys use the fl_ prefix and do not clash with a web key
    for (final k in [...readJson('fl_en').keys, ...readJson('fl_la').keys]) {
      expect(k.startsWith('fl_'), isTrue, reason: k);
      expect(readJson('en').containsKey(k), isFalse, reason: 'fl_ key clashes with a web key: $k');
    }
    expect(readJson('fl_en').keys.toSet(), readJson('fl_la').keys.toSet());
  });

  test('lookup, default language Lao, interpolation', () {
    final i = I18n(en: en, la: la)..install();
    expect(I18n.defaultLang, 'la');
    expect(i.lang, 'la');
    expect(t('loginTitle'), la['loginTitle']);
    expect(t('repeatTimes', {'n': 3}), la['repeatTimes']!.replaceAll('{n}', '3'));
    expect(tr('repeatTimes', {'n': 3}), t('repeatTimes', {'n': 3}));
    expect(t('fl_comingIn', {'pkg': 'P2'}), contains('P2'));
  });

  test('switching language changes the answer and tells listeners; unknown key falls back to the key', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final i = I18n(en: en, la: la, prefs: prefs)..install();
    var notified = 0;
    i.addListener(() => notified++);
    expect(t('navHome'), la['navHome']);
    await i.setLang('en');
    expect(t('navHome'), 'Home');
    expect(notified, 1);
    expect(prefs.getString(PrefKeys.lang), 'en');
    await i.setLang('en');
    expect(notified, 1, reason: 'same language: nothing happens');
    await i.toggle();
    expect(i.lang, 'la');
    expect(prefs.getString(PrefKeys.lang), 'la');
    expect(t('thisKeyDoesNotExist'), 'thisKeyDoesNotExist');
    await i.setLang('xx');
    expect(i.lang, 'la', reason: 'only en and la exist; anything else is Lao');
  });

  test('a Lao key that is missing falls back to English', () {
    final i = I18n(en: const {'a': 'Hello {name}'}, la: const {}, lang: 'la')..install();
    expect(t('a', {'name': 'Bob'}), 'Hello Bob');
    expect(i.has('a', 'la'), isFalse);
    expect(i.has('a', 'en'), isTrue);
  });

  test('placeholders: every {name} in a web string can be filled; extra args are ignored; a null arg is empty', () {
    final i = I18n(en: const {'x': '{a} and {b}'}, la: const {'x': '{b} ແລະ {a}'}, lang: 'en')..install();
    expect(i.t('x', {'a': 1, 'b': 'two'}), '1 and two');
    expect(i.t('x', {'a': 1, 'b': 'two', 'zzz': 9}), '1 and two');
    expect(i.t('x', {'a': null, 'b': 'two'}), ' and two');
    expect(i.t('x'), '{a} and {b}');
  });

  test('load() reads the asset files and the saved language', () async {
    SharedPreferences.setMockInitialValues({PrefKeys.lang: 'en'});
    final prefs = await SharedPreferences.getInstance();
    final bundle = _DiskBundle();
    final i = await I18n.load(prefs: prefs, bundle: bundle);
    expect(i.lang, 'en');
    expect(i.count('en'), en.length);
    expect(i.count('la'), la.length);
    expect(I18n.instance, same(i));
    expect(t('navHome'), 'Home');
    SharedPreferences.setMockInitialValues({});
    final fresh = await I18n.load(prefs: await SharedPreferences.getInstance(), bundle: bundle);
    expect(fresh.lang, 'la', reason: 'first run is Lao');
  });

  testWidgets('context.t rebuilds the widget when the language changes', (tester) async {
    final i = I18n(en: const {'k': 'English'}, la: const {'k': 'ລາວ'}, lang: 'en')..install();
    await tester.pumpWidget(
      I18nScope(
        i18n: i,
        child: MaterialApp(home: Builder(builder: (context) => Text(context.t('k')))),
      ),
    );
    expect(find.text('English'), findsOneWidget);
    await i.setLang('la');
    await tester.pump();
    expect(find.text('ລາວ'), findsOneWidget);
  });
}

class _DiskBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    final bytes = File(key).readAsBytesSync();
    return ByteData.sublistView(bytes);
  }
}
