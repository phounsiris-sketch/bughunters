import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/rank_home/logic/stats_core.dart';
import 'package:godsmash/features/rank_home/logic/stats_helpers.dart';

/// Every i18n key this package asks for must exist in the web key set (assets/i18n/en.json and la.json) or be a
/// Flutter-only fl_ key. A missing key would show the key name on screen.
void main() {
  Set<String> keys(String f) => (jsonDecode(File('assets/i18n/$f').readAsStringSync()) as Map<String, dynamic>).keys.toSet();
  final en = {...keys('en.json'), ...keys('fl_en.json')};
  final la = {...keys('la.json'), ...keys('fl_la.json')};

  final used = <String, Set<String>>{};
  for (final f in Directory('lib/features/rank_home').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
    final src = f.readAsStringSync();
    for (final m in RegExp(r"""(?:\bt|\btr|\.t)\(\s*'([A-Za-z][A-Za-z0-9_]*)'""").allMatches(src)) {
      used.putIfAbsent(m.group(1)!, () => {}).add(f.path.split('/').last);
    }
    // keys held in tuples and specs: ('home', 'navDashboard', ...), labelKey: '...', statsScopes
    for (final m in RegExp(r"""(?:labelKey:\s*|NavItemSpec\(NavTab\.\w+,\s*)'([A-Za-z][A-Za-z0-9_]*)'""").allMatches(src)) {
      used.putIfAbsent(m.group(1)!, () => {}).add(f.path.split('/').last);
    }
  }

  test('keys used in code exist in English', () {
    final missing = [for (final e in used.entries) if (!en.contains(e.key)) '${e.key} (${e.value.join(', ')})'];
    expect(missing, isEmpty, reason: 'add these to the web key set or use an fl_ key');
    expect(used.length, greaterThan(150));
  });

  test('keys used in code exist in Lao (a missing Lao key falls back to English, but should not happen)', () {
    final missing = [for (final e in used.keys) if (!la.contains(e)) e];
    expect(missing, isEmpty);
  });

  test('dynamic keys exist: scopes, badges, tips, push states, roles, game types', () {
    final dyn = <String>[
      for (final s in statsScopes) s.$2,
      for (final b in badgeDefs) ...['badge_${b.key}', 'badgeDesc_${b.key}'],
      for (final e in tipCount.entries) for (var i = 1; i <= e.value; i++) 'tip_${e.key}_$i',
      for (final s in ['on', 'off', 'blocked', 'unsupported']) ...['pbSt_$s', 'pbText_$s'],
      'role_owner', 'role_admin', 'role_member', 'gameType_singles',
      for (final k in ['insLineStart', 'insLineStreak', 'insLineTough', 'insLineBest', 'insLineUp', 'insLineDown', 'insLineSteady']) k,
      for (final s in ['spHalloween', 'spCny', 'spOrbs', 'spPirate', 'spReaper', 'spDoraemon', 'spValentine', 'spJujutsu']) ...['${s}Title', '${s}Sub'],
    ];
    expect([for (final k in dyn) if (!en.contains(k)) k], isEmpty);
  });
}
