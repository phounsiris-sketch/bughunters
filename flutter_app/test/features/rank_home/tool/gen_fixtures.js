#!/usr/bin/env node
/* Golden fixtures for P5 rank_home: runs the web's own pure functions (js/stats.js, js/stats-core.js, js/matches-all.js)
 * on fixed inputs and writes test/features/rank_home/fixtures/rank_home.json. Deterministic: no clock, no Math.random.
 * Run from the repo root:  node flutter_app/test/features/rank_home/tool/gen_fixtures.js   (GS_WEB_ROOT overrides ./js) */
var fs = require("fs"), vm = require("vm"), path = require("path");
var ROOT = process.env.GS_WEB_ROOT || path.resolve(__dirname, "..", "..", "..", "..", "..");
var OUT = path.resolve(__dirname, "..", "fixtures");
fs.mkdirSync(OUT, { recursive: true });
function read(f) { return fs.readFileSync(path.join(ROOT, f), "utf8"); }
function seeded(seed) { var s = seed >>> 0; return function () { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; }; }

var TODAY = "2026-10-18";
var names = {};
["me", "john", "ton", "mike", "al", "bo", "cy", "p0", "p1", "p2", "p3", "p4", "p5", "p6", "p7", "zed"].forEach(function (u) { names[u] = u.charAt(0).toUpperCase() + u.slice(1); });
var SESS = [
  { id: "s1", date: "2026-10-03", time: "19:00", duration: 2, courtName: "Court A", courtId: "c1", players: ["me", "ton", "al", "bo"] },
  { id: "s2", date: "2026-10-03", time: "17:30", duration: 1.5, courtName: "Court B", courtId: "c2", players: ["me", "john"] },
  { id: "s3", date: "2026-09-14", time: "", courtName: "Court A", courtId: "c1", players: ["mike", "ton"] }
];
var ctx = { console: console, GROUPS_ON: true, currentGroupId: "g", currentUser: { uid: "me" }, localStorage: { getItem: function () { return null; }, setItem: function () {} },
  t: function (k) { return k + "|{name}"; }, getUserName: function (u) { return names[u] || u; }, escapeHtml: function (x) { return String(x); }, icon: function () { return ""; },
  _todayIso: function () { return TODAY; }, avatarHtml: function () { return ""; }, personHtml: function (u) { return "[" + names[u] + "]"; },
  findUser: function () { return {}; }, memberOf: function () { return null; }, normLevel: function (x) { return x || ""; }, levelBadgeHtml: function () { return ""; },
  badgesHtml: function () { return ""; }, byNameAZ: function (a) { return a; }, fmtDate: function (d) { return d; }, plainUserName: function () { return ""; }, setBreadcrumb: function () {},
  refreshCurrentPage: function () {}, document: {}, setTimeout: setTimeout, lastSessions: SESS, jsq: String, weekdayShort: function () { return "x"; }, monthShort: function () { return "x"; }, monthYear: function () { return "x"; } };
ctx.window = ctx; vm.createContext(ctx);
["js/stats.js", "js/stats-core.js", "js/matches-all.js"].forEach(function (f) { vm.runInContext(read(f), ctx, { filename: f }); });

function G(id, a, b, wins, date, extra) { return Object.assign({ id: id, date: date, teamA: a, teamB: b, minutes: 20, createdAt: 1700000000000 + id.length, games: [wins ? { a: 21, b: 10 } : { a: 10, b: 21 }] }, extra || {}); }
function set1() {
  var M = [], i;
  for (i = 0; i < 3; i++) M.push(G("a" + i, ["me", "john"], ["al", "bo"], true, "2025-03-0" + (i + 1)));
  for (i = 0; i < 9; i++) M.push(G("b" + i, ["me", "ton"], ["al", "bo"], true, "2026-10-0" + (i + 1), i < 4 ? { sessionId: "s1" } : i === 4 ? { sessionId: "s2", tid: "t1" } : {}));
  for (i = 0; i < 3; i++) M.push(G("c" + i, ["me", "ton"], ["al", "bo"], false, "2026-10-1" + i));
  for (i = 0; i < 8; i++) M.push(G("d" + i, ["mike", "ton"], ["al", "cy"], true, "2026-09-1" + i, i === 4 ? { sessionId: "s3" } : {}));
  // a losing partnership + singles + a 3-game match + a draw + an empty game
  M.push(G("e0", ["me", "al"], ["bo", "cy"], true, "2026-10-14"), G("e1", ["me", "al"], ["bo", "cy"], false, "2026-10-15"), G("e2", ["me", "al"], ["bo", "cy"], false, "2026-10-16"),
    G("e3", ["me", "al"], ["bo", "cy"], false, "2026-10-17"), G("e4", ["me", "al"], ["bo", "cy"], true, "2026-10-17"));
  M.push(G("f0", ["me"], ["mike"], true, "2026-10-12"), G("f1", ["me"], ["mike"], true, "2026-10-13"), G("f2", ["me"], ["mike"], false, "2026-10-13"));
  M.push(Object.assign(G("g0", ["me", "cy"], ["ton", "bo"], true, "2026-10-16"), { games: [{ a: 21, b: 15 }, { a: 18, b: 21 }, { a: 21, b: 19 }] }));
  M.push(Object.assign(G("g1", ["me", "cy"], ["ton", "bo"], true, "2026-10-16"), { games: [{ a: 21, b: 21 }] }));
  M.push(Object.assign(G("g2", ["me", "cy"], ["ton", "bo"], true, "2026-10-16"), { games: [{ a: null, b: null }] }));
  return M;
}
function set2() {
  var rnd = seeded(2027), P = ["p0", "p1", "p2", "p3", "p4", "p5", "p6", "p7"], M = [];
  function pick(cnt) { var pool = P.slice(), o = []; while (o.length < cnt) o.push(pool.splice(Math.floor(rnd() * pool.length), 1)[0]); return o; }
  for (var q = 0; q < 140; q++) {
    var single = rnd() < 0.15, four = pick(single ? 2 : 4), ng = rnd() < 0.3 ? 3 : 1, gms = [];
    for (var g = 0; g < ng; g++) { var w = Math.floor(rnd() * 12), l = 21 + (rnd() < 0.2 ? Math.floor(rnd() * 5) : 0), flip = rnd() < 0.5; gms.push(flip ? { a: l, b: w } : { a: w, b: l }); }
    if (rnd() < 0.06) gms = [{ a: 21, b: 21 }];
    var month = 6 + Math.floor(q / 35), day = 1 + (q % 28);
    M.push({ id: "m" + q, date: "2026-" + (month < 10 ? "0" : "") + month + "-" + (day < 10 ? "0" : "") + day, teamA: single ? [four[0]] : four.slice(0, 2), teamB: single ? [four[1]] : four.slice(2), minutes: 10 + Math.floor(rnd() * 25), createdAt: 1700000000000 + q, games: gms, tid: rnd() < 0.1 ? "t" : "", sessionId: rnd() < 0.3 ? "s1" : "" });
  }
  return M;
}
function load(M) { ctx.lastMatches = M.slice().sort(function (a, b) { return a.date.localeCompare(b.date) || (a.createdAt - b.createdAt); }); ctx._statsCache = null; ctx._sfMemo = { ref: null, day: "", map: {} }; return ctx.lastMatches; }
function lite(x) { return x ? { uid: x.uid, n: x.n, w: x.w, l: x.l, rate: x.rate } : null; }
function dayJson(d) {
  return { date: d.date, n: d.games.length, w: d.w, l: d.l, delta: d.delta, ids: d.games.map(function (g) { return g.m.id; }),
    sessions: d.sessions.map(function (s) { return { sid: s.sid, tour: s.tour, ids: s.games.map(function (g) { return g.m.id; }), w: s.w, l: s.l, delta: s.delta }; }),
    other: d.other ? { ids: d.other.games.map(function (g) { return g.m.id; }), w: d.other.w, l: d.other.l, delta: d.other.delta } : null };
}

var cases = [];
[["set1 (stats-core test data plus extras)", set1(), ["me", "ton", "john", "mike", "al", "bo", "cy", "zed"]], ["set2 (seeded 140 matches)", set2(), ["p0", "p1", "p2", "p3", "p4", "p5", "p6", "p7", "zed"]]].forEach(function (s) {
  var M = load(s[1]), per = {};
  s[2].forEach(function (u) {
    var o = per[u] = { scopes: {} };
    ["all", "month", "3m", "6m", "1y"].forEach(function (sc) {
      var ins = ctx.insightFor(u, sc), tr = ctx.ratingTrend(u, sc), sf = ctx.statsFor(u, sc);
      o.scopes[sc] = {
        decided: sf.decided, played: sf.played, streakNow: sf.streakNow, streakBest: sf.streakBest, pts: sf.pts, winRate: sf.winRate, rank: ctx.rankOf(u, sc),
        best: lite(ctx.bestPartnerOf(u, sc)), worst: lite(ctx.worstPartnerOf(u, sc)),
        insight: { key: ins.key, n: ins.n === undefined ? null : ins.n, uid: ins.uid === undefined ? null : ins.uid, pct: ins.pct === undefined ? null : ins.pct },
        trend: tr ? { start: tr.start, end: tr.end, delta: tr.delta, peak: tr.peak, vals: tr.vals } : null,
        partnersView: ctx.partnersView(u, sc).map(function (x) { return { uid: x.uid, n: x.n, w: x.w, l: x.l, pairRating: x.pairRating }; }),
        gameIds: ctx._myGames(u, ctx.scopeFrom(sc)).map(function (g) { return g.m.id + (g.won ? "W" : "L") + g.pts; }),
        records: sc === "all" || sc === "month" ? ctx.pairRecordsFor(sc) : undefined
      };
    });
    var tp = ctx.topPairOf(u); o.topPair = tp ? { key: tp.key, rating: tp.rating, wins: tp.wins, losses: tp.losses, other: tp.other } : null;
    o.form = ctx.formStrip(u, 5).map(function (g) { return g.m.id + (g.won ? "W" : "L"); });
    o.h2h = {};
    ["month", "30d", "1y", "all"].forEach(function (p) {
      var a = ctx.h2hAggregate(u, p), row = function (g) { return { k: g.k, n: g.n, w: g.w, l: g.l, pts: g.pts }; };
      o.h2h[p] = { n: a.n, partners: a.partners.map(row), toughest: a.toughest.map(row), easiest: a.easiest.map(row), singles: a.singles.map(row) };
    });
    var games = ctx._myGames(u, ""), html = games.length ? ctx._pairInsightsHtml(u, games) : "";
    o.tips = (html.match(/<li>[^<]*<\/li>/g) || []).map(function (x) { return x.slice(4, -5); });
    o.badges = ctx.badgesFor(u).map(function (b) { return { key: b.key, earned: b.earned, value: b.value, need: b.need }; });
    o.ma = {};
    var all = ctx.maGames(u);
    o.ma.all = all.map(function (g) { return { id: g.m.id, won: g.won, pts: g.pts, d: g.d, sid: g.sid, tid: g.tid }; });
    o.ma.filters = [
      { from: ctx.maPeriodFrom("month"), result: "all", type: "all", partner: "", opp: "", oppPair: "" },
      { from: ctx.maPeriodFrom("30d"), result: "won", type: "all", partner: "", opp: "", oppPair: "" },
      { from: ctx.maPeriodFrom("1y"), result: "lost", type: "doubles", partner: "", opp: "", oppPair: "" },
      { from: "", result: "all", type: "singles", partner: "", opp: "", oppPair: "" },
      { from: "", result: "all", type: "tournament", partner: "", opp: "", oppPair: "" },
      { from: "", result: "all", type: "all", partner: "ton", opp: "", oppPair: "" },
      { from: "", result: "all", type: "all", partner: "", opp: "al", oppPair: "" },
      { from: "", result: "all", type: "all", partner: "", opp: "", oppPair: "al+bo" }
    ].map(function (f) {
      var l = ctx.maFilter(all, f), sm = ctx.maSummary(l);
      return { f: f, ids: l.map(function (g) { return g.m.id; }), summary: { n: sm.n, w: sm.w, l: sm.l, pct: sm.pct, delta: sm.delta }, days: ctx.maGroup(l, SESS).map(dayJson) };
    });
  });
  var ranked = {}; ["all", "month", "3m", "6m", "1y"].forEach(function (sc) { ranked[sc] = ctx.rankedFor(sc).map(function (p) { return p.uid; }); });
  var tpg = ctx.topPairInGroup();
  cases.push({ name: s[0], today: TODAY, matches: M, sessions: SESS, per: per, ranked: ranked, topPairInGroup: tpg ? tpg.key : null });
});

var slices = [];
for (var n = 0; n <= 25; n++) for (var me = -1; me < n; me++) slices.push({ n: n, me: me, out: ctx.rankSliceIdx(n, me) });
var periods = {};
["month", "30d", "1y", "all"].forEach(function (p) { periods[p] = ctx.maPeriodFrom(p); });
var scopes = {}; ["all", "month", "3m", "6m", "1y"].forEach(function (p) { scopes[p] = ctx.scopeFrom(p); });
var times = [["19:00", 2], ["19:00", 1.5], ["23:30", 1], ["", 2], ["9:5", 2], ["19:00", 0], ["18:15", 2.25]].map(function (x) { return { time: x[0], duration: x[1], out: ctx.maTimeRange({ time: x[0], duration: x[1] }) }; });
var pstart = {};
["2026-10-31", "2026-03-31", "2026-01-01", "2026-02-28", "2024-02-29", "2026-12-31", "2026-05-31"].forEach(function (d) {
  ctx._todayIso = function () { return d; };
  pstart[d] = { "3m": ctx.scopeFrom("3m"), "6m": ctx.scopeFrom("6m"), "1y": ctx.scopeFrom("1y"), month: ctx.scopeFrom("month"), d30: ctx.maPeriodFrom("30d") };
});
ctx._todayIso = function () { return TODAY; };
var weeks = {}; ["2026-10-18", "2026-10-19", "2026-10-17", "2026-01-01", "2026-03-01"].forEach(function (d) { weeks[d] = ctx._weekKey(d); });
var tipSeeds = [];
[["me", "x1"], ["p3", "m77"], ["zed", ""], ["ແຕ່", "q"]].forEach(function (x) { tipSeeds.push({ uid: x[0], id: x[1], n: 5, seed: ctx._tipSeed(x[0], [{ m: { id: x[1], date: "2026-01-01" } }, {}, {}, {}, { m: { id: x[1], date: "2026-01-01" } }]) }); });

fs.writeFileSync(path.join(OUT, "rank_home.json"), JSON.stringify({ source: "js/stats.js stats-core.js matches-all.js", today: TODAY, cases: cases, slices: slices, periods: periods, scopes: scopes, times: times, periodStarts: pstart, weeks: weeks, tipSeeds: tipSeeds }) + "\n");
console.log("wrote rank_home.json", cases.length, "cases");
