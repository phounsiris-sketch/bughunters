/// js app.js phone helpers: Lao mobile, fixed prefix "+856 20" and 8 local digits.
library;

const String phonePrefix = '+856 20';

/// The 8 local digits of a stored number ("+8562055551234", "020 5555 1234" -> "55551234")
String phoneDigits(String? v) {
  var d = (v ?? '').replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('856')) d = d.substring(3);
  if (d.startsWith('0')) d = d.substring(1);
  if (d.startsWith('20') && d.length > 8) d = d.substring(2);
  return d.length > 8 ? d.substring(d.length - 8) : d;
}

/// "+856 20 5555 1234" for display, '' when empty
String fmtPhone(String? v) {
  final d = phoneDigits(v);
  return d.isEmpty ? '' : '$phonePrefix ${d.substring(0, d.length < 4 ? d.length : 4)} ${d.length > 4 ? d.substring(4) : ''}';
}

/// js readPhone: ok=false when the digits are not exactly 8; value is "+85620xxxxxxxx" or null when empty
({bool ok, String? value}) readPhone(String input) {
  final d = input.replaceAll(RegExp(r'\D'), '');
  if (d.isEmpty) return (ok: true, value: null);
  if (d.length != 8) return (ok: false, value: null);
  return (ok: true, value: '+85620$d');
}

/// js timeRangeOk
bool timeRangeOk(String? from, String? to) => from == null || from.isEmpty || to == null || to.isEmpty || to.compareTo(from) > 0;
