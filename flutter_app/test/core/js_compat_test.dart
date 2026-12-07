import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/logic/js_compat.dart';

void main() {
  test('jsRound is JavaScript Math.round: halves go up, also below zero', () {
    expect(jsRound(2.5), 3);
    expect(jsRound(-2.5), -2, reason: 'Dart round() would give -3');
    expect(jsRound(0.49), 0);
    expect(jsRound(1234.5), 1235);
    expect(jsRound(-0.4).abs(), 0);
    expect(jsRound(103666.66666666667), 103667);
  });

  test('stableSorted keeps the order of equal items (Dart List.sort does not)', () {
    final items = [for (var i = 0; i < 200; i++) (i % 3, i)];
    final sorted = stableSorted<(int, int)>(items, (a, b) => a.$1.compareTo(b.$1));
    for (var i = 1; i < sorted.length; i++) {
      final p = sorted[i - 1], q = sorted[i];
      expect(p.$1 <= q.$1, isTrue);
      if (p.$1 == q.$1) expect(p.$2 < q.$2, isTrue, reason: 'equal keys keep their input order');
    }
    expect(items.first, (0, 0), reason: 'the input is not changed');
  });

  test('localeCompare orders like ICU for ids and names', () {
    expect(localeCompare('az', 'Bz'), lessThan(0), reason: 'letters ignore case first');
    expect(localeCompare('Bz', 'az'), greaterThan(0));
    expect(localeCompare('a', 'A'), lessThan(0), reason: 'lower before upper when otherwise equal');
    expect(localeCompare('A', 'a'), greaterThan(0));
    expect(localeCompare('abc', 'abc'), 0);
    expect(localeCompare('ab', 'abc'), lessThan(0));
    expect(localeCompare('u2', 'u10'), greaterThan(0), reason: 'plain character order, not numeric: "2" > "1"');
    expect(localeCompare('1', 'a'), lessThan(0), reason: 'digits before letters');
    expect(localeCompare('_', '-'), lessThan(0));
    expect(localeCompare('u_e5', 'ua2'), lessThan(0), reason: 'punctuation before letters');
    expect(localeCompare('ud4', 'Uc3'), greaterThan(0));
  });

  test('groupThousands is toLocaleString("en-US")', () {
    expect(groupThousands(0), '0');
    expect(groupThousands(999), '999');
    expect(groupThousands(1000), '1,000');
    expect(groupThousands(103666.66666666667), '103,667');
    expect(groupThousands(-1234567), '-1,234,567');
    expect(groupThousands(-0.4), '0');
    expect(groupThousands(1000000000), '1,000,000,000');
  });
}
