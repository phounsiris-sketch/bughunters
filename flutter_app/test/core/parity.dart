import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Loads a fixture made by tool/make_fixtures.js from the web code.
/// Run `node flutter_app/tool/make_fixtures.js` from the repo root to regenerate (CI does it before `flutter test`).
Map<String, dynamic> loadFixture(String name) {
  final f = File('test/fixtures/$name');
  if (!f.existsSync()) {
    fail('Missing test/fixtures/$name. Run: node flutter_app/tool/make_fixtures.js (from the repo root)');
  }
  return jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
}

/// How many doubles matched the web bit for bit, and how many only within [tol].
class ParityCount {
  int exact = 0;
  int near = 0;
}

/// Exact equality for numbers (the JSON ints and doubles compare by value: 104000 == 104000.0).
/// Pass [tol] > 0 only where the web used Math.pow (the Elo expectation), whose last bit can differ between the JS engine
/// and the C library; the count of non-exact values is reported so a drift is visible.
void expectSameNum(Object? actual, Object? expected, String where, {double tol = 0, ParityCount? count}) {
  expect(actual, isA<num>(), reason: where);
  expect(expected, isA<num>(), reason: where);
  final a = actual! as num, e = expected! as num;
  if (a == e) {
    count?.exact++;
    return;
  }
  if (tol > 0 && (a - e).abs() <= tol * (e.abs() > 1 ? e.abs() : 1)) {
    count?.near++;
    return;
  }
  fail('$where: Dart gave $a, the web gave $e');
}
