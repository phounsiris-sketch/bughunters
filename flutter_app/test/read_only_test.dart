import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The prototype must never write to the live Firestore. Fails if any write
/// call shows up under lib/.
void main() {
  test('lib/ contains no Firestore write calls', () {
    final bad = RegExp(r'\.(set|update|delete|runTransaction|writeBatch|batch)\s*\(|FieldValue');
    final hits = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is File && f.path.endsWith('.dart')) {
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (bad.hasMatch(lines[i])) hits.add('${f.path}:${i + 1}: ${lines[i].trim()}');
        }
      }
    }
    expect(hits, isEmpty, reason: hits.join('\n'));
  });
}
