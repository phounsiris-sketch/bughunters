import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/places_social/strings.dart';

/// Every static `t('key')` / `tx('key')` used by this package exists in the English strings (web keys from
/// assets/i18n/en.json, or this package's own p6Strings). A typo would show the raw key on screen.
void main() {
  test('all translation keys used in lib/features/places_social exist', () {
    final en = (jsonDecode(File('assets/i18n/en.json').readAsStringSync()) as Map).keys.toSet();
    final fl = (jsonDecode(File('assets/i18n/fl_en.json').readAsStringSync()) as Map).keys.toSet();
    final re = RegExp(r'''\bt[xr]?\(\s*'([A-Za-z0-9_]+)'(?!\s*\+)''');
    final missing = <String>[];
    var total = 0;
    for (final f in Directory('lib/features/places_social').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      for (final m in re.allMatches(f.readAsStringSync())) {
        final k = m.group(1)!;
        total++;
        if (!en.contains(k) && !fl.contains(k) && !p6Strings.containsKey(k)) missing.add('$k  (${f.path})');
      }
    }
    expect(total, greaterThan(150));
    expect(missing, isEmpty);
  });

  test('dynamic key families exist for every value', () {
    final en = (jsonDecode(File('assets/i18n/en.json').readAsStringSync()) as Map).keys.toSet();
    final fam = <String, List<String>>{
      'gameType_': ['md', 'wd', 'xd', 'singles', 'any'],
      'mode_': ['fun', 'exercise', 'competition'],
      'modeHint_': ['fun', 'exercise', 'competition'],
      'gearKind_': ['racket', 'shoes', 'other'],
      'reason_': ['rude', 'harassment', 'fake', 'noshow', 'other'],
      'look_': ['doubles', 'mixed', 'singles', 'dinner'],
      'invitePolicy_': ['groups', 'played', 'anyone'],
      'vis_': ['everyone', 'groups', 'me'],
      'lvName_': ['BG', 'N', 'S', 'P', 'CL', 'BA'],
      'healthZone': ['1', '2', '3', '4', '5'],
      'saleScope_': ['groups', 'public'],
    };
    final missing = [for (final e in fam.entries) for (final v in e.value) if (!en.contains('${e.key}$v')) '${e.key}$v'];
    expect(missing, isEmpty);
    for (final c in ['Vientiane', 'LuangPrabang', 'Champasak', 'Other']) {
      expect(en.contains('city_$c'), isTrue, reason: 'city_$c');
    }
  });
}
