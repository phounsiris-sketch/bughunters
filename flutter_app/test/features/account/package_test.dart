import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/account/routes.dart' as account;

void main() {
  final root = Directory('lib/features/account');
  final files = [for (final f in root.listSync(recursive: true)) if (f is File && f.path.endsWith('.dart')) f];

  test('every route of package P1 has a screen', () {
    final built = account.routes().keys.toSet();
    final mine = routeSpecs.where((s) => s.package == 'P1').map((s) => s.name).toSet();
    expect(built, mine);
    for (final k in built) {
      expect(specByName(k), isNotNull, reason: k);
    }
  });

  test('every i18n key used by the package exists (EN and LA)', () {
    Map<String, dynamic> read(String n) => jsonDecode(File('assets/i18n/$n.json').readAsStringSync()) as Map<String, dynamic>;
    final en = {...read('en'), ...read('fl_en')};
    final la = {...read('la'), ...read('fl_la')};
    final call = RegExp(r'''(?<![A-Za-z0-9_])t\(\s*['"]([A-Za-z0-9_]+)['"]''');
    // keys the package ships itself through xt() (TEMP until P0 adds them): reported in the handover
    const xtKeys = {'permissionDenied', 'fl_liveReadOnly'};
    final missing = <String>[];
    for (final f in files) {
      for (final m in call.allMatches(f.readAsStringSync())) {
        final k = m.group(1)!;
        if (xtKeys.contains(k)) continue;
        if (!en.containsKey(k)) missing.add('${f.path}: $k (en)');
        if (!la.containsKey(k)) missing.add('${f.path}: $k (la)');
      }
    }
    expect(missing, isEmpty, reason: missing.join('\n'));
  });

  test('dynamic i18n keys exist for every value', () {
    Map<String, dynamic> read(String n) => jsonDecode(File('assets/i18n/$n.json').readAsStringSync()) as Map<String, dynamic>;
    final en = read('en');
    final need = <String>[
      for (final id in [...AppPalettes.darkIds, ...AppPalettes.lightIds]) 'pal${id[0].toUpperCase()}${id.substring(1)}',
      for (final s in Specials.all) s.nameKey,
      for (final l in Level.values) ...['lvName_${l.wire}', 'lvDesc_${l.wire}'],
      for (final r in ['owner', 'admin', 'member']) 'role_$r',
      for (final p in ['createPoll', 'editSession', 'editBill', 'editConfig']) ...['perm_$p', 'permDesc_$p'],
      for (final k in ['session', 'poll', 'court', 'shuttle', 'player', 'qr', 'backup', 'matches', 'hof']) 'trashKind_$k',
      for (final v in ['everyone', 'groups', 'me']) 'vis_$v',
      for (final c in City.all) City.i18nKey(c),
      for (final k in ['classic', '3d', 'clay', 'sticker', 'glass']) 'iconLook_$k',
      for (final g in ['male', 'female', 'na']) 'gender_$g',
      for (final g in ['single', 'relationship', 'married', 'na']) 'rel_$g',
      for (final g in ['right', 'left']) 'hand_$g',
      for (final g in ['front', 'back', 'both']) 'pos_$g',
      for (final g in ['None', 'Gold', 'Court', 'Dash', 'Neon']) 'frame$g',
    ];
    expect([for (final k in need) if (!en.containsKey(k)) k], isEmpty);
  });

  test('no raw Firestore writes or direct repo writes outside the service', () {
    final write = RegExp(r'\.(putMap|patch|createIfFree|commitBatch|setDoc|updateDoc|deleteDoc|addDoc)\s*\(|[rR]epos\)?\.\w+\.(remove|create|put)\s*\(|\.writer\b|\.trashDoc\(');
    final hits = <String>[];
    for (final f in files) {
      final p = f.path.replaceAll('\\', '/');
      if (p.endsWith('data/account_service.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].trimLeft().startsWith('//')) continue;
        if (write.hasMatch(lines[i])) hits.add('$p:${i + 1}: ${lines[i].trim()}');
        if (lines[i].contains('cloud_firestore')) hits.add('$p:${i + 1}: imports cloud_firestore');
      }
    }
    expect(hits, isEmpty, reason: hits.join('\n'));
  });

  test('the package never reads or sends health data', () {
    // health (userPrivate.health) belongs to P6; nothing in P1 may touch it
    for (final f in files) {
      final s = f.readAsStringSync();
      expect(RegExp(r"\['health'\]|\.health\b|'health\.").hasMatch(s), isFalse, reason: f.path);
    }
  });
}
