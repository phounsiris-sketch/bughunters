import 'dart:math' as math;

import '../../../core/core.dart';

/// Port of js/health.js (pure functions). Wellness ESTIMATES only. Health data never leaves the phone except to the
/// owner's own userPrivate/{uid}.health doc: nothing here logs or sends anything.

const int healthWarmupMin = 10;
const int healthRestGapMin = 4;
const Map<String, double> healthMet = {'play': 5.5, 'warm': 4, 'rest': 2};
const List<List<Object>> healthZoneDefs = [
  ['Z1', .5, .6],
  ['Z2', .6, .7],
  ['Z3', .7, .8],
  ['Z4', .8, .9],
  ['Z5', .9, 1.0],
];

/// js HEALTH_ZONE_COLORS (ARGB ints): Z1 blue, Z2 green, Z3 yellow, Z4 orange, Z5 red
const List<int> healthZoneColors = [0xFF38bdf8, 0xFF4ade80, 0xFFfacc15, 0xFFfb923c, 0xFFef4444];
const int healthBelowColor = 0xFF9ca3af;

/// The private health details (rules: only these keys)
class HealthProfile {
  const HealthProfile({this.weightKg, this.heightCm, this.sex = '', this.restHr, this.maxHr, this.notes = '', this.weeklyGoal});
  final double? weightKg;
  final double? heightCm;
  final String sex;
  final double? restHr;
  final double? maxHr;
  final String notes;
  final double? weeklyGoal;

  static const empty = HealthProfile();

  factory HealthProfile.fromMap(Map<String, dynamic> m) => HealthProfile(
        weightKg: (m['weightKg'] as num?)?.toDouble(),
        heightCm: (m['heightCm'] as num?)?.toDouble(),
        sex: m['sex'] is String ? m['sex'] as String : '',
        restHr: (m['restHr'] as num?)?.toDouble(),
        maxHr: (m['maxHr'] as num?)?.toDouble(),
        notes: m['notes'] is String ? m['notes'] as String : '',
        weeklyGoal: (m['weeklyGoal'] as num?)?.toDouble(),
      );

  /// Exactly the keys `PrivateKeys.health` allows
  Map<String, dynamic> toMap() => {
        'weightKg': weightKg,
        'heightCm': heightCm,
        'sex': sex,
        'restHr': restHr,
        'maxHr': maxHr,
        'weeklyGoal': weeklyGoal,
        'notes': notes.length > 300 ? notes.substring(0, 300) : notes,
      };
}

class HGame {
  const HGame(this.a, this.b);
  final num? a;
  final num? b;
}

/// A match as the engine needs it
class HMatch {
  const HMatch({
    required this.sessionId,
    required this.minutes,
    required this.teamA,
    required this.teamB,
    required this.games,
    this.startAt,
    this.endAt,
    this.createdAt = 0,
    this.date = '',
  });
  final String sessionId;
  final num minutes;
  final List<String> teamA;
  final List<String> teamB;
  final List<HGame> games;
  final int? startAt;
  final int? endAt;
  final int createdAt;
  final String date;

  factory HMatch.fromDoc(MatchDoc m) => HMatch(
        sessionId: m.sessionId,
        minutes: m.minutes,
        teamA: m.teamA,
        teamB: m.teamB,
        games: [for (final g in m.games) HGame(g.a, g.b)],
        startAt: m.startAtMs,
        endAt: m.endAtMs,
        createdAt: m.createdAtMs,
        date: m.date,
      );
}

class HSession {
  const HSession({required this.id, this.date = '', this.time = ''});
  final String id;
  final String date;
  final String time;
}

class HZone {
  const HZone(this.id, this.lo, this.hi);
  final String id;
  final int lo;
  final int hi;
  @override
  String toString() => '$id $lo-$hi';
}

class HSeg {
  HSeg({required this.s, required this.e, required this.len, required this.m});
  final double s;
  final double e;
  final num len;
  final HMatch m;
  int? margin;
  bool close = false;
  num mine = 0;
  num their = 0;
  bool won = false;
  int? avg;
}

class HSegments {
  const HSegments(this.segs, this.onCourt, this.totalMin, this.playMin);
  final List<HSeg> segs;
  final num onCourt;
  final int totalMin;
  final int playMin;
}

class HKcal {
  const HKcal(this.total, this.active);
  final int total;
  final int active;
}

/// js Math.round: halves go up (also for negatives toward +inf)
int jsRound(num x) => (x + 0.5).floor();

/// js healthMaxHr
int? healthMaxHr(HealthProfile? h, int? age) {
  if (h != null && (h.maxHr ?? 0) > 0) return jsRound(h.maxHr!);
  return age != null && age > 0 ? jsRound(208 - 0.7 * age) : null;
}

/// js healthZones (Karvonen with resting rate, share of max without)
List<HZone>? healthZones(HealthProfile? h, int? age) {
  final max = healthMaxHr(h, age);
  if (max == null) return null;
  final rest = h != null && (h.restHr ?? 0) > 0 ? jsRound(h.restHr!) : 0;
  return [
    for (final z in healthZoneDefs)
      HZone(
        z[0] as String,
        jsRound(rest != 0 ? rest + (z[1] as double) * (max - rest) : (z[1] as double) * max),
        jsRound(rest != 0 ? rest + (z[2] as double) * (max - rest) : (z[2] as double) * max),
      ),
  ];
}

/// js healthMatchMargin
int? healthMatchMargin(HMatch m) {
  final gs = m.games.where((g) => g.a != null && g.b != null).toList();
  if (gs.isEmpty) return null;
  final sum = gs.fold<num>(0, (s, g) => s + (g.a! - g.b!).abs());
  return jsRound(sum / gs.length);
}

/// js healthSegments
HSegments healthSegments(String uid, List<HMatch> matches, HSession? session) {
  final mine = matches.where((m) => m.minutes > 0 && (m.teamA.contains(uid) || m.teamB.contains(uid))).toList()
    ..sort((a, b) => ((a.startAt ?? a.createdAt)).compareTo(b.startAt ?? b.createdAt));
  if (mine.isEmpty) return const HSegments([], 0, 0, 0);
  final sumMin = mine.fold<num>(0, (s, m) => s + m.minutes);
  final segs = <HSeg>[];
  double t = healthWarmupMin.toDouble();
  for (var i = 0; i < mine.length; i++) {
    final m = mine[i];
    if (i > 0) {
      final prev = mine[i - 1];
      final real = (m.startAt != null && prev.endAt != null && m.startAt != 0 && prev.endAt != 0) ? (m.startAt! - prev.endAt!) / 60000 : 0;
      t += math.max(healthRestGapMin, real);
    }
    segs.add(HSeg(s: t, e: t + m.minutes, len: m.minutes, m: m));
    t += m.minutes;
  }
  final playMin = jsRound(segs.last.e - segs.first.s);
  final totalMin = jsRound(segs.last.e) + 3;
  for (final g in segs) {
    final mm = g.m;
    final onA = mm.teamA.contains(uid);
    final a = mm.games.fold<num>(0, (s, x) => s + (x.a ?? 0));
    final b = mm.games.fold<num>(0, (s, x) => s + (x.b ?? 0));
    g.margin = healthMatchMargin(mm);
    g.close = g.margin != null && g.margin! <= 2;
    g.mine = onA ? a : b;
    g.their = onA ? b : a;
    g.won = g.mine > g.their;
  }
  return HSegments(segs, sumMin, totalMin, playMin);
}

/// js healthKcal
HKcal healthKcal(double kg, num onCourt, num totalMin) {
  final rest = math.max<num>(0, totalMin - healthWarmupMin - onCourt);
  final total = healthMet['play']! * kg * onCourt / 60 + healthMet['warm']! * kg * healthWarmupMin / 60 + healthMet['rest']! * kg * rest / 60;
  return HKcal(jsRound(total), jsRound(total - kg * totalMin / 60));
}

double _noise(double i) {
  final x = math.sin(i * 12.9898) * 43758.5453;
  return x - x.floorToDouble();
}

/// js healthSeries: [minute, bpm] every 30 s. Segment inputs may be partial (s, e, len, margin, close).
List<List<double>> healthSeries(double rest, double max, List<HSeg> segs, int totalMin) {
  final hrr = max - rest;
  final pts = <List<double>>[];
  var f = .22;
  final endPlay = segs.isNotEmpty ? segs.last.e : healthWarmupMin.toDouble();
  for (double m = 0; m <= totalMin; m += 0.5) {
    HSeg? seg;
    for (final g in segs) {
      if (m >= g.s && m < g.e) {
        seg = g;
        break;
      }
    }
    double target;
    if (m < healthWarmupMin && (segs.isEmpty || m < segs.first.s)) {
      target = .22 + math.min(1.0, m / math.max(1.0, segs.isNotEmpty ? segs.first.s : healthWarmupMin.toDouble())) * .34;
    } else if (seg != null) {
      final into = (m - seg.s) / seg.len;
      final margin = seg.margin ?? 5;
      final c = math.max(0.0, 1 - margin / 10);
      target = .60 + .10 * c - (margin > 8 ? .03 : 0) + (seg.close ? .07 * math.pow(into, 3) : 0) + math.sin(m * 2.3) * .03 + (_noise(m * 2) - .5) * .05;
      target = math.min(target, f + .06 * (into < .2 ? 2 : 1) + .05);
    } else if (m >= endPlay) {
      target = .12 + .18 * math.exp(-(m - endPlay) / 8);
    } else {
      target = .30 + math.sin(m) * .015;
    }
    f += (target - f) * (seg != null ? .35 : .22);
    pts.add([m, rest + f * hrr]);
  }
  return pts;
}

/// js healthForSession result
class HSessionResult {
  HSessionResult({required this.segs, required this.onCourt, required this.totalMin, required this.playMin, required this.close});
  final List<HSeg> segs;
  final num onCourt;
  final int totalMin;
  final int playMin;
  final int close;
  HKcal? kcal;
  int? max;
  List<HZone>? zones;
  List<List<double>>? pts;
  bool restAssumed = false;
  int? avg;
  int? peak;
  List<int>? zoneMin;
}

/// js healthForSession: null when this player has no timed games in the session
HSessionResult? healthForSession(HealthProfile? h, int? age, String uid, List<HMatch> matches, HSession? session) {
  final sg = healthSegments(uid, matches, session);
  if (sg.segs.isEmpty) return null;
  final out = HSessionResult(
    segs: sg.segs,
    onCourt: sg.onCourt,
    totalMin: sg.totalMin,
    playMin: sg.playMin,
    close: sg.segs.where((g) => g.close).length,
  );
  out.kcal = h != null && (h.weightKg ?? 0) > 0 ? healthKcal(h.weightKg!, sg.onCourt, sg.totalMin) : null;
  final max = healthMaxHr(h, age), zones = healthZones(h, age);
  out.max = max;
  out.zones = zones;
  if (max != null) {
    final rest = h != null && (h.restHr ?? 0) > 0 ? h.restHr! : 65.0;
    out.restAssumed = !(h != null && (h.restHr ?? 0) > 0);
    final pts = healthSeries(rest, max.toDouble(), sg.segs, sg.totalMin);
    out.pts = pts;
    out.avg = jsRound(pts.fold<double>(0, (s, p) => s + p[1]) / pts.length);
    out.peak = jsRound(pts.map((p) => p[1]).reduce(math.max));
    out.zoneMin = [
      for (var k = 0; k < zones!.length; k++)
        jsRound(pts.where((p) => p[1] >= zones[k].lo && (k == 4 || p[1] < zones[k].hi)).length / 2),
    ];
    for (final g in sg.segs) {
      final inside = pts.where((p) => p[0] >= g.s && p[0] < g.e).map((p) => p[1]).toList();
      g.avg = inside.isNotEmpty ? jsRound(inside.fold<double>(0, (s, v) => s + v) / inside.length) : null;
    }
  }
  return out;
}

/// js healthWorkouts row
class Workout {
  Workout({
    required this.sid,
    required this.date,
    required this.time,
    required this.totalMin,
    required this.timeMin,
    required this.onCourt,
    required this.games,
    required this.kcal,
    required this.avg,
    required this.peak,
    required this.zoneMin,
    required this.d,
  });
  final String sid;
  final String date;
  final String time;
  final int totalMin;
  final int timeMin;
  final num onCourt;
  final int games;
  final int? kcal;
  final int? avg;
  final int? peak;
  final List<int>? zoneMin;
  final HSessionResult d;
}

String _two(int n) => n.toString().padLeft(2, '0');

/// js healthWorkouts: one row per session with timed games, newest first
List<Workout> healthWorkouts(HealthProfile? h, int? age, String uid, List<HMatch> matches, List<HSession> sessions) {
  final by = <String, List<HMatch>>{};
  for (final m in matches) {
    if (m.minutes > 0 && m.sessionId.isNotEmpty) (by[m.sessionId] ??= []).add(m);
  }
  final out = <Workout>[];
  by.forEach((sid, ms) {
    HSession? ses;
    for (final x in sessions) {
      if (x.id == sid) {
        ses = x;
        break;
      }
    }
    final d = healthForSession(h, age, uid, ms, ses);
    if (d == null) return;
    final first = d.segs.first.m;
    final date = (ses != null && ses.date.isNotEmpty) ? ses.date : first.date;
    String time = '';
    if (ses != null && ses.time.isNotEmpty) {
      time = ses.time;
    } else if (first.startAt != null && first.startAt != 0) {
      final t0 = DateTime.fromMillisecondsSinceEpoch(first.startAt! - healthWarmupMin * 60000);
      time = '${_two(t0.hour)}:${_two(t0.minute)}';
    }
    out.add(Workout(
      sid: sid,
      date: date,
      time: time,
      totalMin: d.playMin,
      timeMin: d.totalMin,
      onCourt: d.onCourt,
      games: d.segs.length,
      kcal: d.kcal?.active,
      avg: d.avg,
      peak: d.peak,
      zoneMin: d.zoneMin,
      d: d,
    ));
  });
  out.sort((a, b) {
    final c = b.date.compareTo(a.date);
    return c != 0 ? c : b.time.compareTo(a.time);
  });
  return out;
}

String isoLocal(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// "1:05" for minutes (js _hmm)
String hmm(num min) => '${(min / 60).floor()}:${_two(jsRound(min % 60))}';

class HBucket {
  HBucket(this.key, this.date);
  final String key;
  final DateTime date;
  num min = 0;
}

class HRange {
  HRange(this.kind, this.fromDate, this.toDate, this.buckets);
  final String kind;
  final DateTime fromDate;
  final DateTime toDate;
  final List<HBucket> buckets;
  String get from => isoLocal(fromDate);
  String get to => isoLocal(toDate);
}

/// js healthRangeBounds (kind week Mon-Sun | month | year, moved by [offset])
HRange healthRangeBounds(String kind, int offset, DateTime today) {
  final t0 = DateTime(today.year, today.month, today.day);
  late DateTime from, to;
  final buckets = <HBucket>[];
  if (kind == 'week') {
    final dow = (t0.weekday % 7 + 6) % 7; // js getDay(): Sunday 0
    from = DateTime(t0.year, t0.month, t0.day - dow + offset * 7);
    to = DateTime(from.year, from.month, from.day + 6);
    for (var i = 0; i < 7; i++) {
      final dd = DateTime(from.year, from.month, from.day + i);
      buckets.add(HBucket(isoLocal(dd), dd));
    }
  } else if (kind == 'month') {
    from = DateTime(t0.year, t0.month + offset, 1);
    to = DateTime(from.year, from.month + 1, 0);
    for (var i = 0; i < to.day; i++) {
      final d2 = DateTime(from.year, from.month, i + 1);
      buckets.add(HBucket(isoLocal(d2), d2));
    }
  } else {
    from = DateTime(t0.year + offset, 1, 1);
    to = DateTime(from.year, 12, 31);
    for (var i = 0; i < 12; i++) {
      buckets.add(HBucket('${from.year}-${_two(i + 1)}', DateTime(from.year, i + 1, 1)));
    }
  }
  return HRange(kind, from, to, buckets);
}

class HWeekBlock {
  HWeekBlock(this.n, this.from, this.to);
  final int n;
  final int from;
  final int to;
  num min = 0;
  int sessions = 0;
  bool now = false;
}

/// js healthMonthWeeks: this month in blocks of 7 days
List<HWeekBlock> healthMonthWeeks(List<({String date, num totalMin})> workouts, DateTime today) {
  final y = today.year, m = today.month;
  final days = DateTime(y, m + 1, 0).day;
  final n = (days / 7).ceil();
  final out = [for (var i = 0; i < n; i++) HWeekBlock(i + 1, i * 7 + 1, math.min(days, (i + 1) * 7))];
  final prefix = '$y-${_two(m)}-';
  for (final w in workouts) {
    if (w.date.isEmpty || !w.date.startsWith(prefix)) continue;
    final k = math.min(n - 1, ((int.parse(w.date.substring(8, 10)) - 1) / 7).floor());
    out[k].min += w.totalMin;
    out[k].sessions++;
  }
  out[math.min(n - 1, ((today.day - 1) / 7).floor())].now = true;
  return out;
}

class TrendPoint {
  const TrendPoint(this.x, this.date, this.avg, this.peak, this.sid);
  final double x;
  final String date;
  final int avg;
  final int peak;
  final String sid;
}

/// js healthTrendPoints
List<TrendPoint> healthTrendPoints(List<Workout> items, HRange range) {
  final a = DateTime.parse('${range.from}T00:00:00').millisecondsSinceEpoch;
  final b = DateTime.parse('${range.to}T23:59:59').millisecondsSinceEpoch;
  final span = math.max(1, b - a);
  final pts = [
    for (final w in items)
      if ((w.avg ?? 0) > 0 && (w.peak ?? 0) > 0)
        TrendPoint(
          ((DateTime.parse('${w.date}T12:00:00').millisecondsSinceEpoch - a) / span).clamp(0.0, 1.0),
          w.date,
          w.avg!,
          w.peak!,
          w.sid,
        ),
  ];
  pts.sort((p, q) {
    final c = p.x.compareTo(q.x);
    return c != 0 ? c : p.date.compareTo(q.date);
  });
  return pts;
}

class RangeSummary {
  RangeSummary(this.items, this.buckets);
  final List<Workout> items;
  final List<HBucket> buckets;
  int get sessions => items.length;
  int totalMin = 0;
  num onCourt = 0;
  int games = 0;
  int kcal = 0;
  bool hasKcal = false;
  int? avg;
  List<int> zoneMin = [0, 0, 0, 0, 0];
  bool hasZones = false;
  int avgBucket = 0;
}

/// js healthRangeSummary
RangeSummary healthRangeSummary(List<Workout> workouts, HRange range) {
  final items = workouts.where((w) => w.date.compareTo(range.from) >= 0 && w.date.compareTo(range.to) <= 0).toList();
  final out = RangeSummary(items, [for (final b in range.buckets) HBucket(b.key, b.date)]);
  double hrSum = 0, hrMin = 0;
  for (final w in items) {
    out.totalMin += w.totalMin;
    out.onCourt += w.onCourt;
    out.games += w.games;
    if (w.kcal != null) {
      out.kcal += w.kcal!;
      out.hasKcal = true;
    }
    if ((w.avg ?? 0) > 0) {
      hrSum += w.avg! * w.totalMin;
      hrMin += w.totalMin;
    }
    if (w.zoneMin != null) {
      out.hasZones = true;
      for (var k = 0; k < w.zoneMin!.length; k++) {
        out.zoneMin[k] += w.zoneMin![k];
      }
    }
    final key = range.kind == 'year' ? w.date.substring(0, 7) : w.date;
    for (final b in out.buckets) {
      if (b.key == key) b.min += w.totalMin;
    }
  }
  out.avg = hrMin > 0 ? jsRound(hrSum / hrMin) : null;
  final days = out.buckets.where((b) => b.min > 0).toList();
  out.avgBucket = days.isNotEmpty ? jsRound(days.fold<num>(0, (s, b) => s + b.min) / days.length) : 0;
  return out;
}

/// js healthTotals for the profile card (scope start date as ISO, '' = all)
({int sessions, int games, num minutes, int kcal, bool hasKcal}) healthTotals(
  HealthProfile? h,
  String uid,
  List<HMatch> matches,
  List<HSession> sessions,
  String fromIso,
) {
  final bySes = <String, List<HMatch>>{};
  for (final m in matches) {
    if (m.minutes > 0 && m.sessionId.isNotEmpty) (bySes[m.sessionId] ??= []).add(m);
  }
  final hasKcal = h != null && (h.weightKg ?? 0) > 0;
  var ses = 0, games = 0, kcal = 0;
  num minutes = 0;
  bySes.forEach((sid, ms) {
    HSession? s;
    for (final x in sessions) {
      if (x.id == sid) s = x;
    }
    final sg = healthSegments(uid, ms, s);
    if (sg.segs.isEmpty) return;
    final date = (s?.date.isNotEmpty ?? false) ? s!.date : sg.segs.first.m.date;
    if (fromIso.isNotEmpty && date.compareTo(fromIso) < 0) return;
    ses++;
    games += sg.segs.length;
    minutes += sg.onCourt;
    if (hasKcal) kcal += healthKcal(h.weightKg!, sg.onCourt, sg.totalMin).active;
  });
  return (sessions: ses, games: games, minutes: minutes, kcal: kcal, hasKcal: hasKcal);
}

/// js saveHealth validation. Returns the profile, or null when a value is out of range (toast healthRange).
HealthProfile? validateHealthInput({
  required String weight,
  required String height,
  required String rest,
  required String max,
  required String goal,
  required String sex,
  required String notes,
}) {
  double? n(String raw, double lo, double hi) {
    final s = raw.trim().replaceAll(',', '.');
    if (s.isEmpty) return null;
    final v = double.tryParse(s);
    if (v == null || v < lo || v > hi) return double.nan;
    return v;
  }

  final w = n(weight, 20, 300), ht = n(height, 80, 250), r = n(rest, 30, 120), mx = n(max, 120, 230), g = n(goal, 0, 14);
  if ([w, ht, r, mx, g].any((v) => v != null && v.isNaN)) return null;
  if (r != null && mx != null && r != 0 && mx != 0 && mx <= r + 20) return null;
  return HealthProfile(weightKg: w, heightCm: ht, sex: sex, restHr: r, maxHr: mx, weeklyGoal: g, notes: notes.trim().length > 300 ? notes.trim().substring(0, 300) : notes.trim());
}
