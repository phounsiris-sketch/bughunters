/// Enums of the web app. Each has the exact wire string Firestore holds.
library;

/// matches.type, sessions.gameType, polls.gameType (rules: md|wd|xd|singles|any)
enum GameType {
  md('md'),
  wd('wd'),
  xd('xd'),
  singles('singles'),
  any('any');

  const GameType(this.wire);
  final String wire;

  /// Unknown or missing -> [any] (the rules default is 'any').
  static GameType parse(Object? v) {
    for (final g in values) {
      if (g.wire == v) return g;
    }
    return GameType.any;
  }
}

/// sessions.mode, polls.mode, openGames.mode, matches.mode (rules: fun|exercise|competition)
enum GameMode {
  fun('fun'),
  exercise('exercise'),
  competition('competition');

  const GameMode(this.wire);
  final String wire;

  /// Unknown or missing -> [fun] (the rules default is 'fun').
  static GameMode parse(Object? v) {
    for (final g in values) {
      if (g.wire == v) return g;
    }
    return GameMode.fun;
  }
}

/// members.role
enum Role {
  owner('owner'),
  admin('admin'),
  member('member');

  const Role(this.wire);
  final String wire;

  static Role parse(Object? v) {
    for (final r in values) {
      if (r.wire == v) return r;
    }
    return Role.member;
  }

  /// owner and admin can do everything in the group (firestore.rules isGroupAdmin)
  bool get isAdmin => this != Role.member;
}

/// js/groups.js LEVELS. The wire value is the code; see [Level.short] for the label the web shows.
enum Level {
  bg('BG'),
  n('N'),
  s('S'),
  p('P'),
  cl('CL'),
  ba('BA');

  const Level(this.wire);
  final String wire;

  /// js/groups.js LEVEL_LEGACY
  static const Map<String, String> legacy = {'A': 'P', 'B': 'S', 'C': 'N', 'D': 'BG'};

  /// js/groups.js normLevel: unknown -> null (the web returns "").
  static Level? parse(Object? v) {
    final w = v is String ? (legacy[v] ?? v) : null;
    for (final l in values) {
      if (l.wire == w) return l;
    }
    return null;
  }

  /// js/groups.js levelShort
  String get short => this == Level.ba ? 'B&A' : this == Level.cl ? 'C' : wire;
}

/// js/groups.js CITIES (19 values, in the web order)
class City {
  City._();

  static const List<String> all = [
    'Vientiane',
    'Vientiane Province',
    'Luang Prabang',
    'Phongsaly',
    'Luang Namtha',
    'Udomxai',
    'Bokeo',
    'Houaphanh',
    'Xayaboury',
    'Xiengkhouang',
    'Xaisomboun',
    'Bolikhamxay',
    'Khammouane',
    'Savannakhet',
    'Salavan',
    'Sekong',
    'Champasak',
    'Attapeu',
    'Other',
  ];

  /// js/groups.js CITY_ALIASES
  static const Map<String, String> aliases = {'Pakse': 'Champasak', 'Thakhek': 'Khammouane'};

  /// js/groups.js normCity
  static String norm(String? c) => aliases[c] ?? c ?? '';

  /// i18n key of the city name: "city_" + name without spaces (js/groups.js cityLabel)
  static String i18nKey(String? c) {
    final n = norm(c);
    return n.isEmpty ? '' : 'city_${n.replaceAll(RegExp(r'\s'), '')}';
  }
}

/// js/groups.js CURRENCIES
enum Currency {
  lak('LAK', '₭', 1000),
  thb('THB', '฿', 1),
  usd('USD', r'$', 1);

  const Currency(this.wire, this.symbol, this.roundTo);
  final String wire;
  final String symbol;

  /// Smallest unit a payment rounds to (the web ROUND_TO per currency)
  final int roundTo;

  /// Unknown -> LAK (the web default)
  static Currency parse(Object? v) {
    for (final c in values) {
      if (c.wire == v) return c;
    }
    return Currency.lak;
  }
}
