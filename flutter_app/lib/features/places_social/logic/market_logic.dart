import '../../../core/core.dart';

/// Port of js/social.js market (tests/market-sort.test.js).
const int maxListings = 3;
const int maxGearItems = 10;

class MarketFilter {
  const MarketFilter({this.q = '', this.kind = '', this.min = '', this.max = '', this.sort = ''});
  final String q;
  final String kind;
  final String min;
  final String max;

  /// '' (as listed) | priceAsc | priceDesc | az
  final String sort;

  bool get active => q.isNotEmpty || kind.isNotEmpty || min.isNotEmpty || max.isNotEmpty || sort.isNotEmpty;

  MarketFilter copyWith({String? q, String? kind, String? min, String? max, String? sort}) =>
      MarketFilter(q: q ?? this.q, kind: kind ?? this.kind, min: min ?? this.min, max: max ?? this.max, sort: sort ?? this.sort);
}

/// js parseMoney: digits only
double parseMoney(String v) => double.tryParse(v.replaceAll(RegExp(r'\D'), '')) ?? 0;

/// js localeCompare with sensitivity base (case insensitive, plain code units fallback)
int _byName(GearDoc a, GearDoc b) {
  final c = a.name.toLowerCase().compareTo(b.name.toLowerCase());
  return c;
}

/// js _marketItems
List<GearDoc> marketItems(
  List<GearDoc> market, {
  required String city,
  MarketFilter f = const MarketFilter(),
  bool Function(String uid)? isBlocked,
}) {
  final q = f.q.trim().toLowerCase();
  final min = parseMoney(f.min), max = parseMoney(f.max);
  var list = market.where((g) {
    final saleCity = City.norm(g.raw['saleCity'] as String?);
    if (!(g.saleScope == 'public' && !g.sold && !(isBlocked?.call(g.uid) ?? false) && (city == 'all' || saleCity.isEmpty || saleCity == city))) {
      return false;
    }
    if (f.kind.isNotEmpty && g.kind != f.kind) return false;
    if (q.isNotEmpty && !'${g.name} ${g.brand} ${g.note}'.toLowerCase().contains(q)) return false;
    final price = g.salePrice ?? 0;
    if (min > 0 && !(price >= min)) return false;
    if (max > 0 && !(price > 0 && price <= max)) return false;
    return true;
  }).toList();
  if (f.sort == 'az') {
    list.sort(_byName);
  } else if (f.sort == 'priceAsc' || f.sort == 'priceDesc') {
    final dir = f.sort == 'priceAsc' ? 1 : -1;
    list.sort((a, b) {
      final pa = a.salePrice ?? 0, pb = b.salePrice ?? 0;
      if (pa == 0 && pb == 0) return _byName(a, b);
      if (pa == 0) return 1;
      if (pb == 0) return -1;
      final c = (pa - pb) * dir;
      return c != 0 ? (c > 0 ? 1 : -1) : _byName(a, b);
    });
  }
  return list;
}

/// Newest listing first (js loadMarket sort by listedAt)
List<GearDoc> byListedDesc(List<GearDoc> l) {
  final c = [...l];
  c.sort((a, b) => ((b.raw['listedAt'] as num?) ?? 0).compareTo((a.raw['listedAt'] as num?) ?? 0));
  return c;
}

/// js loadGear order: rackets, shoes, other; the main one first; then by name
List<GearDoc> sortGear(List<GearDoc> l) {
  const order = {'racket': 0, 'shoes': 1, 'other': 2};
  final c = [...l];
  c.sort((a, b) {
    final k = (order[a.kind] ?? 3).compareTo(order[b.kind] ?? 3);
    if (k != 0) return k;
    final m = (b.main ? 1 : 0).compareTo(a.main ? 1 : 0);
    if (m != 0) return m;
    return a.name.compareTo(b.name);
  });
  return c;
}

/// Can I list one more item for sale? (js: at most 3 at a time, not counting the one being edited)
bool canListMore(List<GearDoc> mine, {String? editingId, bool wasForSale = false}) {
  if (wasForSale) return true;
  return mine.where((x) => x.forSale && x.id != editingId).length < maxListings;
}

/// Gear doc data the web writes (js showGearModal save). Every key the web sets.
Map<String, dynamic> gearData({
  required String uid,
  required String kind,
  required String name,
  required bool main,
  String? brand,
  String? note,
  String? weight,
  String? string,
  int? tension,
  int? shoeSize,
  required bool forSale,
  double? salePrice,
  required String saleScope,
  String? saleCity,
  required String saleCurrency,
  String? sellerName,
  String? photo,
  int? listedAt,
  required int nowMs,
  bool wasForSale = false,
}) {
  final d = <String, dynamic>{
    'uid': uid,
    'kind': kind,
    'name': name,
    'main': main,
    'brand': (brand ?? '').isEmpty ? null : brand,
    'note': (note ?? '').isEmpty ? null : note,
    'weight': kind == 'racket' && (weight ?? '').isNotEmpty ? weight : null,
    'string': kind == 'racket' && (string ?? '').isNotEmpty ? string : null,
    'tension': kind == 'racket' ? tension : null,
    'shoeSize': kind == 'shoes' ? shoeSize : null,
    'forSale': forSale,
    'salePrice': (salePrice ?? 0) > 0 ? salePrice : null,
    'saleScope': forSale && saleScope == 'public' ? 'public' : 'groups',
    'saleCity': saleCity,
    'saleCurrency': saleCurrency,
    'sellerName': sellerName,
    'photo': photo,
  };
  if (forSale) {
    d['sold'] = false;
    d['listedAt'] = wasForSale && listedAt != null ? listedAt : nowMs;
  }
  return d;
}
