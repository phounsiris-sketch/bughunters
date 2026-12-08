import '../../../core/core.dart';

/// Court helpers: price bands (js _readBands), court numbering (js courtNumbers), group price (js courtPrice).

int hm(String t) {
  final p = t.split(':');
  return (int.tryParse(p[0]) ?? 0) * 60 + (p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0);
}

class PriceBand {
  PriceBand({this.from = '', this.to = '', this.price = 0});
  String from;
  String to;
  double price;
  Map<String, dynamic> toMap() => {'from': from, 'to': to, 'price': price.round()};
}

/// js _readBands: empty rows are ignored; null when a row is wrong (empty time, end before start) or two overlap.
List<Map<String, dynamic>>? readBands(List<PriceBand> rows) {
  final out = <PriceBand>[];
  for (final b in rows) {
    if (b.from.isEmpty && b.to.isEmpty && !(b.price > 0)) continue;
    if (b.from.isEmpty || b.to.isEmpty || !(b.price > 0) || hm(b.to) <= hm(b.from)) return null;
    out.add(b);
  }
  out.sort((a, b) => hm(a.from).compareTo(hm(b.from)));
  for (var j = 1; j < out.length; j++) {
    if (hm(out[j].from) < hm(out[j - 1].to)) return null;
  }
  return [for (final b in out) b.toMap()];
}

/// Price per hour at a clock time inside bands, else the base price
double priceAt(double base, List<Map<String, dynamic>> bands, String time) {
  final t = hm(time);
  for (final b in bands) {
    if (t >= hm(b['from'] as String) && t < hm(b['to'] as String)) return (b['price'] as num).toDouble();
  }
  return base;
}

/// js courtNumbers: "1, 2, 3" or "A, B, C" (max 30)
List<String> courtNumbers(int? count, String labels) {
  final n = (count ?? 0).clamp(0, 30);
  return [for (var i = 0; i < n; i++) labels == 'letter' ? String.fromCharCode(65 + i) : '${i + 1}'];
}

/// Labels mode of a court doc: the web stores the word "number" | "letter" (older docs may hold a list)
String courtLabelsMode(CourtDoc c) {
  final v = c.raw['courtLabels'];
  return v is String && v == 'letter' ? 'letter' : 'number';
}

/// Opening hours: the web stores "18:00 – 21:00" text
({String open, String close}) parseHours(CourtDoc c) {
  final v = c.raw['hours'];
  if (v is! String) return (open: '', close: '');
  final p = v.split(RegExp(r'\s*[\u2013-]\s*'));
  final re = RegExp(r'^\d\d:\d\d$');
  return (open: p.isNotEmpty && re.hasMatch(p[0]) ? p[0] : '', close: p.length > 1 && re.hasMatch(p[1]) ? p[1] : '');
}

String? fmtTimeRange(String from, String to) => from.isEmpty ? null : (to.isEmpty ? from : '$from \u2013 $to');

bool timeRangeOk(String from, String to) => from.isEmpty || to.isEmpty || hm(to) > hm(from);

/// Courts the group has not copied yet (js showCourtDirectoryPicker)
List<CourtDoc> notCopiedCourts(List<CourtDoc> directory, List<CourtDoc> groupCourts) {
  final mine = <String>{for (final c in groupCourts) c.sourceId ?? c.id};
  return directory.where((c) => !mine.contains(c.id)).toList();
}

/// Doc id of a directory court copied into a group (`{gid}_{cid}`)
String groupCourtId(String gid, String courtId) => '${gid}_$courtId';

/// Data of the group copy / own court (js showCourtModal). Directory court = no price.
Map<String, dynamic> courtFields({
  required String name,
  String location = '',
  double? lat,
  double? lng,
  String? phone,
  int? courtsCount,
  String labels = 'number',
  String? hours,
  bool aircon = false,
  List<Map<String, dynamic>>? bands,
}) =>
    {
      'name': name.trim(),
      'location': location.trim(),
      'lat': lat,
      'lng': lng,
      'phone': (phone ?? '').isEmpty ? null : phone,
      'courtsCount': courtsCount,
      'courtLabels': labels,
      'hours': hours,
      'aircon': aircon,
      'priceBands': ?bands,
    };

/// Shuttlecock brand: the web stores {name, pricePerTube, cocksPerTube, groupId, createdAt}
({String name, double tube, int cocks}) shuttleOf(ShuttlecockDoc b) {
  final cocks = b.raw['cocksPerTube'] is num ? (b.raw['cocksPerTube'] as num).toInt() : 12;
  return (
    name: (b.raw['name'] as String?)?.isNotEmpty == true ? b.raw['name'] as String : b.brand,
    tube: (b.raw['pricePerTube'] as num?)?.toDouble() ?? 0,
    cocks: cocks > 0 ? cocks : 12,
  );
}
