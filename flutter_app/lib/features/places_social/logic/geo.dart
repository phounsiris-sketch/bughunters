import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

/// Port of js/maps.js pure parts: pins, distance, Google Maps links, place search (Photon then Nominatim).

class LatLngPoint {
  const LatLngPoint(this.lat, this.lng);
  final double lat;
  final double lng;
}

/// js MAP_DEFAULT (Vientiane)
const LatLngPoint mapDefault = LatLngPoint(17.9757, 102.6331);

bool hasPin(double? lat, double? lng) => lat != null && lng != null && lat.isFinite && lng.isFinite;

String mapsUrl(double lat, double lng) =>
    'https://www.google.com/maps/search/?api=1&query=${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';

String mapsDirUrl(double lat, double lng) =>
    'https://www.google.com/maps/dir/?api=1&destination=${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';

final List<RegExp> _latLngPatterns = [
  RegExp(r'!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)'),
  RegExp(r'@(-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)'),
  RegExp(r'[?&](?:q|query|ll|destination|center)=(-?\d+(?:\.\d+)?),\s*(-?\d+(?:\.\d+)?)'),
  RegExp(r'^\s*(-?\d+(?:\.\d+)?)\s*[, ]\s*(-?\d+(?:\.\d+)?)\s*$'),
];

/// js parseLatLng: coordinates out of a pasted Google Maps link or "17.97, 102.63". Null when none.
LatLngPoint? parseLatLng(String? text) {
  if (text == null || text.isEmpty) return null;
  var s = text;
  try {
    s = Uri.decodeFull(s);
  } catch (_) {}
  for (final p in _latLngPatterns) {
    final m = p.firstMatch(s);
    if (m != null) {
      final lat = double.parse(m.group(1)!), lng = double.parse(m.group(2)!);
      if (lat.abs() <= 90 && lng.abs() <= 180) return LatLngPoint(lat, lng);
    }
  }
  return null;
}

/// js distanceKm (haversine)
double distanceKm(LatLngPoint a, LatLngPoint b) {
  const r = 6371.0, rad = math.pi / 180;
  final dLat = (b.lat - a.lat) * rad, dLng = (b.lng - a.lng) * rad;
  final h = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(a.lat * rad) * math.cos(b.lat * rad) * math.sin(dLng / 2) * math.sin(dLng / 2);
  return 2 * r * math.asin(math.sqrt(h));
}

/// js fmtKm
String fmtKm(double km) {
  if (km < 1) return '${(km * 1000).round()} m';
  return '${km < 10 ? km.toStringAsFixed(1) : km.round().toString()} km';
}

/// A search hit: js {name, addr, lat, lng, km?}
class GeoHit {
  GeoHit({required this.name, required this.addr, required this.lat, required this.lng, this.km, this.raw = false});
  final String name;
  final String addr;
  final double lat;
  final double lng;
  double? km;

  /// true = pasted coordinates (do not fill name / address)
  final bool raw;
}

/// Photon features -> hits (js ph()): drops entries without a geometry or a name.
List<GeoHit> parsePhoton(Map<String, dynamic> json) {
  final out = <GeoHit>[];
  for (final f in (json['features'] as List? ?? const [])) {
    if (f is! Map) continue;
    final p = (f['properties'] as Map?)?.cast<String, dynamic>() ?? const <String, dynamic>{};
    final g = (f['geometry'] as Map?)?['coordinates'];
    if (g is! List || g.length < 2) continue;
    final street = [p['street'], p['housenumber']].where((e) => e != null && '$e'.isNotEmpty).join(' ');
    final parts = <String>[];
    for (final x in [street, p['district'] ?? p['suburb'], p['city'] ?? p['county'], p['state'], p['country']]) {
      final s = x?.toString() ?? '';
      if (s.isNotEmpty && !parts.contains(s)) parts.add(s);
    }
    final addr = parts.join(', ');
    final name = (p['name']?.toString().isNotEmpty ?? false) ? p['name'].toString() : (street.isNotEmpty ? street : addr);
    if (name.isEmpty) continue;
    out.add(GeoHit(name: name, addr: addr, lat: (g[1] as num).toDouble(), lng: (g[0] as num).toDouble()));
  }
  return out;
}

List<GeoHit> parseNominatim(List<dynamic> json) {
  return [
    for (final x in json)
      if (x is Map)
        () {
          final parts = (x['display_name']?.toString() ?? '').split(', ');
          final nm = x['name']?.toString() ?? '';
          return GeoHit(
            name: nm.isNotEmpty ? nm : parts.first,
            addr: parts.skip(1).join(', '),
            lat: double.parse('${x['lat']}'),
            lng: double.parse('${x['lon']}'),
          );
        }(),
  ];
}

/// js geoSearch: nearest first when [near] is given, Photon first (around [near] when known), Nominatim as fallback; max 8.
Future<List<GeoHit>> geoSearch(String q, LatLngPoint? near, {http.Client? client}) async {
  final c = client ?? http.Client();
  final bias = near ?? mapDefault;
  final enc = Uri.encodeComponent(q);
  final photon =
      'https://photon.komoot.io/api/?limit=15&q=$enc&lat=${bias.lat.toStringAsFixed(4)}&lon=${bias.lng.toStringAsFixed(4)}&location_bias_scale=0.6';
  final view = near != null
      ? '&viewbox=${(near.lng - 0.6).toStringAsFixed(3)},${(near.lat + 0.6).toStringAsFixed(3)},${(near.lng + 0.6).toStringAsFixed(3)},${(near.lat - 0.6).toStringAsFixed(3)}'
      : '';
  final nomi = 'https://nominatim.openstreetmap.org/search?format=jsonv2&addressdetails=1&limit=15&q=$enc$view';
  final box = near != null
      ? '&bbox=${(near.lng - 0.5).toStringAsFixed(3)},${(near.lat - 0.5).toStringAsFixed(3)},${(near.lng + 0.5).toStringAsFixed(3)},${(near.lat + 0.5).toStringAsFixed(3)}'
      : '';
  Future<List<GeoHit>> ph(String url) async {
    final r = await c.get(Uri.parse(url));
    if (r.statusCode != 200) throw Exception('photon');
    return parsePhoton(jsonDecode(r.body) as Map<String, dynamic>);
  }

  List<GeoHit> out;
  try {
    var o = box.isNotEmpty ? await ph(photon + box) : <GeoHit>[];
    if (o.isEmpty) o = await ph(photon);
    if (o.isEmpty) throw Exception('empty');
    out = o;
  } catch (_) {
    final r = await c.get(Uri.parse(nomi), headers: {'User-Agent': 'godsmash-app'});
    out = parseNominatim(jsonDecode(r.body) as List);
  }
  if (near != null) {
    for (final r in out) {
      r.km = distanceKm(near, LatLngPoint(r.lat, r.lng));
    }
    out.sort((a, b) => a.km!.compareTo(b.km!));
  }
  return out.take(8).toList();
}
