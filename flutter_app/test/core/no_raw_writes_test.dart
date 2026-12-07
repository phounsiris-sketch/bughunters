import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Replaces the old blanket "no write calls in lib/" test.
///
/// Writes ARE allowed now, but only through GuardedWriter (which checks WriteGuard: env=test, or the
/// GS_ALLOW_LIVE_WRITES define). This test keeps that true:
///  1. only lib/core/data/firebase_write_backend.dart (the backend behind the guard) may use FieldValue,
///     WriteBatch, SetOptions, runTransaction or a Firestore batch;
///  2. any other file that imports cloud_firestore may not call set / update / delete / add on a reference.
/// Feature code does not import cloud_firestore: it uses the repositories (`patch`, `put`, `remove`, `create`).
void main() {
  const backend = 'lib/core/data/firebase_write_backend.dart';
  final dartFiles = [
    for (final f in Directory('lib').listSync(recursive: true))
      if (f is File && f.path.endsWith('.dart')) f,
  ];

  String norm(String p) => p.replaceAll('\\', '/');

  test('the guard backend exists and is the only user of Firestore write primitives', () {
    expect(File(backend).existsSync(), isTrue);
    final primitive = RegExp(r'\bFieldValue\b|\bWriteBatch\b|\bSetOptions\b|\brunTransaction\b|\.batch\s*\(');
    final hits = <String>[];
    for (final f in dartFiles) {
      if (norm(f.path) == backend) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.trimLeft().startsWith('//')) continue;
        if (primitive.hasMatch(line)) hits.add('${norm(f.path)}:${i + 1}: ${line.trim()}');
      }
    }
    expect(hits, isEmpty, reason: 'Firestore write primitives outside the guard backend:\n${hits.join('\n')}');
  });

  test('files that read Firestore never call a write method', () {
    final write = RegExp(r'\.(set|update|delete)\s*\(|\bcollection\([^)]*\)\.add\s*\(|\bdoc\([^)]*\)\.(set|update|delete)\s*\(');
    final hits = <String>[];
    for (final f in dartFiles) {
      if (norm(f.path) == backend) continue;
      final text = f.readAsStringSync();
      if (!text.contains('package:cloud_firestore/')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.trimLeft().startsWith('//')) continue;
        if (write.hasMatch(line)) hits.add('${norm(f.path)}:${i + 1}: ${line.trim()}');
      }
    }
    expect(hits, isEmpty, reason: 'write calls in a file that imports cloud_firestore:\n${hits.join('\n')}');
  });

  test('only the guard layer and its callers import the backend', () {
    final importers = <String>[];
    for (final f in dartFiles) {
      if (f.readAsStringSync().contains('firebase_write_backend.dart')) importers.add(norm(f.path));
    }
    // providers.dart builds it, core.dart is not exporting it; nothing else may reach the raw backend
    expect(importers.where((p) => p != 'lib/core/state/providers.dart'), isEmpty, reason: importers.join('\n'));
  });
}
