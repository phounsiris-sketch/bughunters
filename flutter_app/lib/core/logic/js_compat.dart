/// Small helpers that make Dart behave like the JavaScript the web app runs, so ported logic gives
/// the same answer to the last digit.
library;

/// JavaScript Math.round: halves go toward +infinity (Dart's `round()` sends -2.5 to -3, JS gives -2).
double jsRound(num x) => (x + 0.5).floorToDouble();

/// JavaScript `Array.prototype.sort` is stable; Dart's `List.sort` is not. This sorts a copy, keeping the
/// original order of items the comparator calls equal.
List<T> stableSorted<T>(Iterable<T> items, int Function(T a, T b) compare) {
  final decorated = <MapEntry<int, T>>[];
  var i = 0;
  for (final x in items) {
    decorated.add(MapEntry(i++, x));
  }
  decorated.sort((p, q) {
    final c = compare(p.value, q.value);
    return c != 0 ? c : p.key.compareTo(q.key);
  });
  return [for (final e in decorated) e.value];
}

/// Sign of a double as an int, for comparators written `b.rating - a.rating` in JS.
int signOf(num x) => x > 0 ? 1 : (x < 0 ? -1 : 0);

int _primaryClass(int c) {
  // punctuation < digits < letters < everything else (ICU root collation order, ASCII part)
  if (c >= 0x30 && c <= 0x39) return 1;
  if ((c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A)) return 2;
  if (c < 0x80) return 0;
  return 3;
}

int _primaryKey(int c) {
  switch (_primaryClass(c)) {
    case 2:
      return c >= 0x61 ? c : c + 0x20; // letters compare without case
    case 0:
      // '_' sorts before '-' in ICU; other punctuation by code point
      if (c == 0x5F) return 0x01;
      if (c == 0x2D) return 0x02;
      return c;
    default:
      return c;
  }
}

/// Approximation of JavaScript `a.localeCompare(b)` (ICU root collation) for the strings the app sorts:
/// user ids and names made of letters, digits, `_` and `-`. Letters compare without case first, then a
/// lower-case letter sorts before the same upper-case letter. Non-ASCII text falls back to code units
/// (Lao names are ordered by their own code points, which is what ICU does for Lao too).
int localeCompare(String a, String b) {
  final n = a.length < b.length ? a.length : b.length;
  for (var i = 0; i < n; i++) {
    final ca = a.codeUnitAt(i), cb = b.codeUnitAt(i);
    final ka = (_primaryClass(ca) * 0x20000) + _primaryKey(ca);
    final kb = (_primaryClass(cb) * 0x20000) + _primaryKey(cb);
    if (ka != kb) return ka < kb ? -1 : 1;
  }
  if (a.length != b.length) return a.length < b.length ? -1 : 1;
  // tertiary: lower case before upper case at the first difference
  for (var i = 0; i < n; i++) {
    final ca = a.codeUnitAt(i), cb = b.codeUnitAt(i);
    if (ca != cb) return ca > cb ? -1 : 1; // lower-case letters have the larger code unit
  }
  return 0;
}

/// JavaScript `Number.prototype.toLocaleString("en-US")` for whole numbers: 1234567 -> "1,234,567".
String groupThousands(num value) {
  final v = jsRound(value);
  final neg = v < 0;
  final digits = v.abs().toStringAsFixed(0);
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  final s = out.toString();
  return neg && s != '0' ? '-$s' : s;
}
