import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/places_social/logic/health_engine.dart';

// Same inputs as make_fixtures.js
final int t0 = DateTime.utc(2026, 10, 23, 11).millisecondsSinceEpoch;
const mn = 60000;

HMatch mk(String sid, int i, int minutes, int sa, int sb, String side) => HMatch(
      sessionId: sid,
      minutes: minutes,
      startAt: t0 + i * 20 * mn,
      endAt: t0 + (i * 20 + minutes) * mn,
      createdAt: t0 + i,
      date: '2026-10-22',
      teamA: side == 'A' ? ['me', 'x'] : ['y', 'z'],
      teamB: side == 'A' ? ['y', 'z'] : ['me', 'x'],
      games: [HGame(sa, sb)],
    );

final matches = <HMatch>[
  mk('s1', 0, 14, 21, 15, 'A'),
  mk('s1', 1, 19, 21, 19, 'B'),
  mk('s1', 2, 25, 21, 7, 'A'),
  const HMatch(sessionId: 's1', minutes: 0, teamA: ['me'], teamB: ['q'], games: [HGame(21, 5)]),
  const HMatch(sessionId: 's1', minutes: 12, teamA: ['a'], teamB: ['b'], games: [HGame(21, 9)]),
  mk('s2', 0, 16, 21, 18, 'B'),
  mk('s2', 1, 22, 19, 21, 'A'),
  const HMatch(sessionId: 's3', minutes: 18, createdAt: 5, date: '2026-09-30', teamA: ['me', 'k'], teamB: ['l', 'm'], games: [HGame(21, 12), HGame(18, 21)]),
];
const sessions = [HSession(id: 's1', date: '2026-10-22', time: '18:00'), HSession(id: 's2', date: '2026-10-12', time: '19:00')];
const profiles = <String, HealthProfile>{
  'full': HealthProfile(weightKg: 70, restHr: 62),
  'maxOnly': HealthProfile(maxHr: 190, weightKg: 82.5),
  'bare': HealthProfile(),
};

void near(Object? actual, Object? expected, String where) {
  if (expected is num) {
    expect(actual, isA<num>(), reason: where);
    expect((actual! as num).toDouble(), closeTo(expected.toDouble(), 1e-6), reason: where);
  } else {
    expect(actual, expected, reason: where);
  }
}

void main() {
  final fx = jsonDecode(File('test/features/places_social/fixtures/health.json').readAsStringSync()) as Map<String, dynamic>;

  group('zones and max (tests/health.test.js)', () {
    test('personal zones: the two golden bodies', () {
      final a = healthZones(const HealthProfile(restHr: 62), 35)!, b = healthZones(const HealthProfile(restHr: 74), 52)!;
      expect('${a[2]}', 'Z3 147-160');
      expect('${b[2]}', 'Z3 143-152');
      expect(a[4].hi, isNot(b[4].hi));
    });
    test('max: entered wins, Tanaka, none', () {
      expect(healthMaxHr(const HealthProfile(), 35), 184);
      expect(healthMaxHr(const HealthProfile(maxHr: 190), 35), 190);
      expect(healthMaxHr(const HealthProfile(), null), isNull);
      expect(healthZones(const HealthProfile(), null), isNull);
      expect(healthZones(const HealthProfile(), 35)![0].lo, (.5 * 184).round());
    });
    test('fixture parity (6 cases)', () {
      for (final c in fx['zones'] as List) {
        final h = HealthProfile.fromMap((c['h'] as Map).cast<String, dynamic>());
        final age = c['age'] as int?;
        expect(healthMaxHr(h, age), c['max']);
        final z = healthZones(h, age);
        final ez = c['zones'] as List?;
        if (ez == null) {
          expect(z, isNull);
        } else {
          expect([for (final x in z!) '${x.id}:${x.lo}:${x.hi}'], [for (final x in ez) '${x['id']}:${x['lo']}:${x['hi']}']);
        }
      }
    });
  });

  group('kcal', () {
    test('145 min play, 10 warm-up, 25 rest at 70 kg = 1035 / 825', () {
      final r = healthKcal(70, 145, 180);
      expect(r.total, 1035);
      expect(r.active, 825);
    });
    test('fixture parity', () {
      for (final c in fx['kcal'] as List) {
        final a = c['args'] as List;
        final r = healthKcal((a[0] as num).toDouble(), a[1] as num, a[2] as num);
        expect(r.total, c['r']['total']);
        expect(r.active, c['r']['active']);
      }
    });
  });

  group('session engine', () {
    test('untimed and others matches are left out, margins, close, won', () {
      final d = healthForSession(const HealthProfile(weightKg: 70, restHr: 62), 35, 'me', matches.where((m) => m.sessionId == 's1').toList(), sessions[0])!;
      expect(d.segs.length, 3);
      expect(d.onCourt, 58);
      expect(d.segs[1].margin, 2);
      expect(d.segs[1].close, isTrue);
      expect(d.segs[0].close, isFalse);
      expect(d.segs[1].mine, 19);
      expect(d.segs[1].won, isFalse);
      expect(d.kcal!.total, greaterThan(d.kcal!.active));
    });
    test('no weight: no kcal; no max: no curve', () {
      final s1 = matches.where((m) => m.sessionId == 's1').toList();
      expect(healthForSession(const HealthProfile(), 35, 'me', s1, null)!.kcal, isNull);
      expect(healthForSession(const HealthProfile(), null, 'me', s1, null)!.pts, isNull);
    });
    test('a close game raises heart rate above a blowout; max is respected', () {
      HSeg seg(int margin, bool close) => HSeg(s: 10, e: 25, len: 15, m: matches.first)
        ..margin = margin
        ..close = close;
      final close = healthSeries(62, 184, [seg(1, true)], 40), easy = healthSeries(62, 184, [seg(11, false)], 40);
      double avg(List<List<double>> p) {
        final q = p.where((x) => x[0] >= 10 && x[0] < 25).toList();
        return q.fold<double>(0, (s, x) => s + x[1]) / q.length;
      }

      expect(avg(close), greaterThan(avg(easy) + 5));
      final other = healthSeries(74, 172, [seg(1, true)], 40);
      expect(other.map((x) => x[1]).reduce((a, b) => a > b ? a : b), lessThanOrEqualTo(172));
      expect(avg(other), lessThan(avg(close)));
    });
    test('total duration: exact minutes + real or estimated rest', () {
      HMatch gm(int minutes, [int? start, int? end]) =>
          HMatch(sessionId: 's', minutes: minutes, teamA: const ['me', 'x'], teamB: const ['y', 'z'], startAt: start, endAt: end, games: const [HGame(21, 15)]);
      final est = healthSegments('me', [gm(20), gm(20), gm(20)], null);
      expect(est.onCourt, 60);
      expect(est.playMin, 60 + 2 * healthRestGapMin);
      const base = 1760000000000;
      final real = healthSegments('me', [gm(20, base, base + 20 * mn), gm(20, base + 35 * mn, base + 55 * mn), gm(20, base + 70 * mn, base + 90 * mn)], null);
      expect(real.playMin, 90);
      final tight = healthSegments('me', [gm(13, base, base + 13 * mn), gm(13, base + 13 * mn, base + 26 * mn), gm(13, base + 26 * mn, base + 39 * mn)], null);
      expect(tight.playMin, 39 + 2 * healthRestGapMin);
    });
    test('fixture parity: session result (curve, avg, peak, zone minutes, segments)', () {
      final s1 = matches.where((m) => m.sessionId == 's1').toList();
      for (final k in profiles.keys) {
        final e = fx['sessions'][k] as Map<String, dynamic>;
        final d = healthForSession(profiles[k], k == 'bare' ? null : 35, 'me', s1, sessions[0])!;
        near(d.onCourt, e['onCourt'], '$k onCourt');
        near(d.totalMin, e['totalMin'], '$k totalMin');
        near(d.playMin, e['playMin'], '$k playMin');
        near(d.close, e['close'], '$k close');
        near(d.kcal?.total, e['kcal']?['total'], '$k kcal total');
        near(d.kcal?.active, e['kcal']?['active'], '$k kcal active');
        near(d.max, e['max'], '$k max');
        if (e['restAssumed'] != null) near(d.restAssumed, e['restAssumed'], '$k restAssumed');
        near(d.avg, e['avg'], '$k avg');
        near(d.peak, e['peak'], '$k peak');
        expect(d.zoneMin, (e['zoneMin'] as List?)?.cast<int>(), reason: '$k zoneMin');
        final es = e['segs'] as List;
        for (var i = 0; i < es.length; i++) {
          final g = d.segs[i];
          near(g.s, es[i]['s'], '$k seg$i s');
          near(g.e, es[i]['e'], '$k seg$i e');
          near(g.margin, es[i]['margin'], '$k seg$i margin');
          near(g.close, es[i]['close'], '$k seg$i close');
          near(g.mine, es[i]['mine'], '$k seg$i mine');
          near(g.their, es[i]['their'], '$k seg$i their');
          near(g.won, es[i]['won'], '$k seg$i won');
          near(g.avg, es[i]['avg'], '$k seg$i avg');
        }
        if (e['pts'] != null) {
          expect(d.pts!.length, e['npts']);
          final ep = e['pts'] as List;
          for (var i = 0; i < ep.length; i++) {
            final p = d.pts![i * 10];
            near(p[0], ep[i][0], '$k pt$i min');
            near(p[1], ep[i][1], '$k pt$i bpm');
          }
          for (final p in d.pts!) {
            expect(p[1], inInclusiveRange(d.restAssumed ? 65 : (profiles[k]!.restHr ?? 65), d.max!));
          }
        } else {
          expect(d.pts, isNull);
        }
      }
    });
  });

  group('workouts and ranges', () {
    test('fixture parity: workouts per profile, newest first', () {
      for (final k in profiles.keys) {
        final ws = healthWorkouts(profiles[k], k == 'bare' ? null : 35, 'me', matches, sessions);
        final e = fx['workouts'][k] as List;
        expect(ws.length, e.length, reason: k);
        for (var i = 0; i < e.length; i++) {
          expect(ws[i].sid, e[i]['sid']);
          expect(ws[i].date, e[i]['date']);
          expect(ws[i].time, e[i]['time']);
          near(ws[i].totalMin, e[i]['totalMin'], '$k w$i total');
          near(ws[i].timeMin, e[i]['timeMin'], '$k w$i timeMin');
          near(ws[i].games, e[i]['games'], '$k w$i games');
          near(ws[i].kcal, e[i]['kcal'], '$k w$i kcal');
          near(ws[i].avg, e[i]['avg'], '$k w$i avg');
          near(ws[i].peak, e[i]['peak'], '$k w$i peak');
        }
      }
    });
    test('fixture parity: week / month / year ranges and summaries', () {
      final ws = healthWorkouts(profiles['full'], 35, 'me', matches, sessions);
      final today = DateTime(2026, 10, 23);
      for (final entry in (fx['ranges'] as Map<String, dynamic>).entries) {
        final p = entry.key.split('_');
        final r = healthRangeBounds(p[0], int.parse(p[1]), today);
        final s = healthRangeSummary(ws, r);
        final e = entry.value as Map<String, dynamic>;
        expect(r.from, e['from'], reason: entry.key);
        expect(r.to, e['to'], reason: entry.key);
        expect(r.buckets.length, e['nb'], reason: entry.key);
        expect([for (final b in r.buckets.take(3)) b.key], (e['keys'] as List).cast<String>(), reason: entry.key);
        near(s.sessions, e['sessions'], '${entry.key} sessions');
        near(s.totalMin, e['totalMin'], '${entry.key} totalMin');
        near(s.onCourt, e['onCourt'], '${entry.key} onCourt');
        near(s.games, e['games'], '${entry.key} games');
        near(s.kcal, e['kcal'], '${entry.key} kcal');
        near(s.hasKcal, e['hasKcal'], '${entry.key} hasKcal');
        near(s.avg, e['avg'], '${entry.key} avg');
        expect(s.zoneMin, (e['zoneMin'] as List).cast<int>(), reason: entry.key);
        near(s.avgBucket, e['avgBucket'], '${entry.key} avgBucket');
        expect([for (final b in s.buckets) b.min], (e['bucketMin'] as List).cast<num>(), reason: entry.key);
      }
    });
    test('week of Fri 23 Oct 2026 runs Mon 19 to Sun 25', () {
      final r = healthRangeBounds('week', 0, DateTime(2026, 10, 23));
      expect([r.from, r.to], ['2026-10-19', '2026-10-25']);
    });
    test('month blocks of 7 days (fixture)', () {
      final w = [
        (date: '2026-10-02', totalMin: 100),
        (date: '2026-10-09', totalMin: 60),
        (date: '2026-10-12', totalMin: 30),
        (date: '2026-10-30', totalMin: 45),
        (date: '2026-09-30', totalMin: 999),
        (date: '2026-02-03', totalMin: 20),
      ];
      final days = [DateTime(2026, 10, 23), DateTime(2026, 2, 10), DateTime(2026, 10, 3)];
      final e = fx['monthWeeks'] as List;
      for (var i = 0; i < days.length; i++) {
        final got = healthMonthWeeks(w, days[i]);
        expect(got.length, (e[i] as List).length);
        for (var k = 0; k < got.length; k++) {
          final x = e[i][k];
          expect([got[k].n, got[k].from, got[k].to, got[k].min, got[k].sessions, got[k].now], [x['n'], x['from'], x['to'], x['min'], x['sessions'], x['now']], reason: 'day $i block $k');
        }
      }
    });
    test('trend points: oldest first, inside range, avg below peak (fixture)', () {
      final ws = healthWorkouts(profiles['full'], 35, 'me', matches, sessions);
      final pts = healthTrendPoints(ws, healthRangeBounds('month', 0, DateTime(2026, 10, 23)));
      final e = fx['trend'] as List;
      expect(pts.length, e.length);
      for (var i = 0; i < e.length; i++) {
        expect(pts[i].date, e[i]['date']);
        expect(pts[i].x, closeTo((e[i]['x'] as num).toDouble(), 1e-9));
        expect([pts[i].avg, pts[i].peak], [e[i]['avg'], e[i]['peak']]);
      }
      expect(healthTrendPoints([], healthRangeBounds('month', 0, DateTime(2026, 10, 23))), isEmpty);
    });
    test('hmm', () {
      for (final c in fx['hmm'] as List) {
        expect(hmm(c['m'] as num), c['r']);
      }
    });
  });

  group('health input (rules bounds)', () {
    HealthProfile? v({String w = '', String h = '', String r = '', String m = '', String g = ''}) =>
        validateHealthInput(weight: w, height: h, rest: r, max: m, goal: g, sex: '', notes: '');
    test('empty is fine, out of range refused', () {
      expect(v(), isNotNull);
      expect(v(w: '70,5')!.weightKg, 70.5);
      expect(v(w: '19'), isNull);
      expect(v(h: '251'), isNull);
      expect(v(r: '29'), isNull);
      expect(v(m: '231'), isNull);
      expect(v(g: '15'), isNull);
      expect(v(w: 'abc'), isNull);
      expect(v(r: '100', m: '119'), isNull);
      expect(v(r: '60', m: '180'), isNotNull);
    });
    test('toMap has exactly the rule keys and trims notes to 300', () {
      final m = HealthProfile(weightKg: 70, notes: 'x' * 400).toMap();
      expect(m.keys.toSet(), {'weightKg', 'heightCm', 'sex', 'restHr', 'maxHr', 'weeklyGoal', 'notes'});
      expect((m['notes'] as String).length, 300);
    });
  });
}
