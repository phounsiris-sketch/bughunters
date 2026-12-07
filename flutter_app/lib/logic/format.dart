const List<String> _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const List<String> _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "Mon 7 Dec 2026" from "2026-12-07"; the raw text when it cannot be read.
String longDate(String iso) {
  final d = _parse(iso);
  if (d == null) return iso.isEmpty ? '-' : iso;
  return '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]} ${d.year}';
}

/// Three-letter month of "2026-12-07" ("Dec"), "" when unreadable.
String monthShort(String iso) {
  final d = _parse(iso);
  return d == null ? '' : _months[d.month - 1];
}

/// Day of month of "2026-12-07" ("7"), "" when unreadable.
String dayOfMonth(String iso) {
  final d = _parse(iso);
  return d == null ? '' : '${d.day}';
}

DateTime? _parse(String iso) {
  if (iso.length < 10) return null;
  return DateTime.tryParse(iso.substring(0, 10));
}

/// "2 h", "1.5 h"
String hoursText(double h) {
  final whole = h == h.roundToDouble();
  return '${whole ? h.round().toString() : h.toString()} h';
}
