#!/usr/bin/env node
/* Golden fixtures for the P6 health engine: runs the web's js/health.js (pure functions) on fixed inputs and writes
 * fixtures/health.json. The Dart port (lib/features/places_social/logic/health_engine.dart) must match.
 * Run from the repo root:  node flutter_app/test/features/places_social/make_fixtures.js
 * GS_WEB_ROOT overrides where js/health.js is read from. Deterministic: no clock, no random. */
var fs = require("fs"), vm = require("vm"), path = require("path");
var ROOT = process.env.GS_WEB_ROOT || path.resolve(__dirname, "..", "..", "..", "..");
var src = fs.readFileSync(path.join(ROOT, "js", "health.js"), "utf8");
var ctx = { t: function (k) { return k; } }; vm.createContext(ctx); vm.runInContext(src, ctx);
var T0 = Date.UTC(2026, 9, 23, 11, 0, 0), mn = 60000;
var mk = function (sid, i, minutes, sa, sb, side) { return { sessionId: sid, minutes: minutes, startAt: T0 + i * 20 * mn, endAt: T0 + (i * 20 + minutes) * mn, createdAt: T0 + i, date: "2026-10-22", teamA: side === "A" ? ["me", "x"] : ["y", "z"], teamB: side === "A" ? ["y", "z"] : ["me", "x"], games: [{ a: sa, b: sb }] }; };
var ms = [mk("s1", 0, 14, 21, 15, "A"), mk("s1", 1, 19, 21, 19, "B"), mk("s1", 2, 25, 21, 7, "A"),
  { sessionId: "s1", minutes: null, teamA: ["me"], teamB: ["q"], games: [{ a: 21, b: 5 }] }, { sessionId: "s1", minutes: 12, teamA: ["a"], teamB: ["b"], games: [{ a: 21, b: 9 }] },
  mk("s2", 0, 16, 21, 18, "B"), mk("s2", 1, 22, 19, 21, "A"),
  { sessionId: "s3", minutes: 18, createdAt: 5, date: "2026-09-30", teamA: ["me", "k"], teamB: ["l", "m"], games: [{ a: 21, b: 12 }, { a: 18, b: 21 }] }];
var sessions = [{ id: "s1", date: "2026-10-22", time: "18:00", duration: 3 }, { id: "s2", date: "2026-10-12", time: "19:00", duration: 2 }];
var profiles = { full: { weightKg: 70, restHr: 62 }, maxOnly: { maxHr: 190, weightKg: 82.5 }, bare: {} };
var out = { zones: [], max: [], kcal: [], sessions: {}, workouts: {}, ranges: {}, monthWeeks: null, trend: null };
[[{ restHr: 62 }, 35], [{ restHr: 74 }, 52], [{}, 35], [{}, null], [{ maxHr: 190 }, 35], [{ restHr: 60, maxHr: 201 }, 28]].forEach(function (c) { out.zones.push({ h: c[0], age: c[1], zones: ctx.healthZones(c[0], c[1]), max: ctx.healthMaxHr(c[0], c[1]) }); });
[[70, 145, 180], [82.5, 33, 61], [55, 0, 10], [95, 300, 420]].forEach(function (c) { out.kcal.push({ args: c, r: ctx.healthKcal(c[0], c[1], c[2]) }); });
Object.keys(profiles).forEach(function (k) {
  var d = ctx.healthForSession(profiles[k], k === "bare" ? null : 35, "me", ms.filter(function (m) { return m.sessionId === "s1"; }), sessions[0]);
  var slim = d && { onCourt: d.onCourt, totalMin: d.totalMin, playMin: d.playMin, close: d.close, kcal: d.kcal, max: d.max, zones: d.zones, restAssumed: d.restAssumed, avg: d.avg, peak: d.peak, zoneMin: d.zoneMin,
    segs: d.segs.map(function (g) { return { s: g.s, e: g.e, len: g.len, margin: g.margin, close: g.close, mine: g.mine, their: g.their, won: g.won, avg: g.avg == null ? null : g.avg }; }),
    npts: d.pts && d.pts.length, pts: d.pts && d.pts.filter(function (p, i) { return i % 10 === 0; }) };
  out.sessions[k] = slim;
  var ws = ctx.healthWorkouts(profiles[k], k === "bare" ? null : 35, "me", ms, sessions);
  out.workouts[k] = ws.map(function (w) { return { sid: w.sid, date: w.date, time: w.time, totalMin: w.totalMin, timeMin: w.timeMin, onCourt: w.onCourt, games: w.games, kcal: w.kcal, avg: w.avg, peak: w.peak, zoneMin: w.zoneMin }; });
});
var ws = ctx.healthWorkouts(profiles.full, 35, "me", ms, sessions);
var today = new Date(2026, 9, 23);
[["week", 0], ["week", -1], ["week", 3], ["month", 0], ["month", -1], ["year", 0]].forEach(function (c) {
  var r = ctx.healthRangeBounds(c[0], c[1], today), s = ctx.healthRangeSummary(ws, r);
  out.ranges[c[0] + "_" + c[1]] = { from: r.from, to: r.to, nb: r.buckets.length, keys: r.buckets.map(function (b) { return b.key; }).slice(0, 3),
    sessions: s.sessions, totalMin: s.totalMin, onCourt: s.onCourt, games: s.games, kcal: s.kcal, hasKcal: s.hasKcal, avg: s.avg, zoneMin: s.zoneMin, hasZones: s.hasZones, avgBucket: s.avgBucket, bucketMin: s.buckets.map(function (b) { return b.min; }) };
});
out.monthWeeks = [today, new Date(2026, 1, 10), new Date(2026, 9, 3)].map(function (d) { return ctx.healthMonthWeeks([{ date: "2026-10-02", totalMin: 100 }, { date: "2026-10-09", totalMin: 60 }, { date: "2026-10-12", totalMin: 30 }, { date: "2026-10-30", totalMin: 45 }, { date: "2026-09-30", totalMin: 999 }, { date: "2026-02-03", totalMin: 20 }], d).map(function (w) { return { n: w.n, from: w.from, to: w.to, min: w.min, sessions: w.sessions, now: w.now }; }); });
out.trend = ctx.healthTrendPoints(ws, ctx.healthRangeBounds("month", 0, today));
out.totals = [["", "2026-10-01"]].concat([["", ""]]).map(function (c) { return null; });
out.hmm = [0, 59, 60, 61, 125.5, 3599].map(function (m) { return { m: m, r: ctx._hmm(m) }; });
var file = path.join(__dirname, "fixtures", "health.json");
fs.mkdirSync(path.dirname(file), { recursive: true });
fs.writeFileSync(file, JSON.stringify(out, null, 1) + "\n");
console.log("wrote", file);
