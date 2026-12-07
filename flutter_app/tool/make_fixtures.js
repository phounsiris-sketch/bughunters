#!/usr/bin/env node
/* Golden fixtures for logic parity (P0).
 *
 * Runs the web app's PURE functions (js/sessions.js computeLedger and friends, js/stats.js computeStats (Elo),
 * js/stats-core.js, js/tournament.js engine) on fixed inputs and writes JSON to flutter_app/test/fixtures/.
 * The Dart ports must reproduce these numbers exactly (flutter_app/test/core/*_parity_test.dart).
 *
 * Run from the repo root:   node flutter_app/tool/make_fixtures.js
 * The web source is read from ./js (the same files as origin/main at the version named in fixtures/meta.json).
 * Override with GS_WEB_ROOT=/path/to/checkout. Output is deterministic: no clock, no Math.random.
 */
var fs = require("fs"), vm = require("vm"), path = require("path");

var ROOT = process.env.GS_WEB_ROOT || path.resolve(__dirname, "..", "..");
var OUT = path.resolve(__dirname, "..", "test", "fixtures");
fs.mkdirSync(OUT, { recursive: true });

function read(f) { return fs.readFileSync(path.join(ROOT, f), "utf8"); }
function write(name, obj) {
  var file = path.join(OUT, name);
  fs.writeFileSync(file, JSON.stringify(obj, null, 1) + "\n");
  console.log("wrote", path.relative(process.cwd(), file));
}
function seeded(seed) { var s = seed >>> 0; return function () { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; }; }

var appJs = read("js/app.js");
var version = (/APP_VERSION = "(v\d+)"/.exec(appJs) || [])[1] || "unknown";

/* ---------------------------------------------------------------- ledger */
(function () {
  var names = { a: "Ann", b: "Bob", c: "Cat", d: "Dan", e: "Eve", f: "Fay", ghost: "Ghost" };
  var ctx = { console: console, currentUser: { uid: "a" }, lastSessions: [], GROUPS_ON: false, localStorage: { getItem: function () { return null; }, setItem: function () {} },
    t: function (k) { return k; }, getUserName: function (u) { return names[u] || "?"; }, escapeHtml: String, icon: function () { return ""; }, avatarHtml: function () { return ""; },
    fmtDate: String, fmtHours: String, weekdayShort: function () { return "Mon"; }, findUser: function (u) { return names[u] ? { displayName: names[u] } : null; },
    document: { addEventListener: function () {} }, setTimeout: setTimeout, canEditBill: function () { return true; }, canEditSessionDetails: function () { return true; },
    courtPrice: function (c) { return c ? (c.price || 0) : 0; }, findCourt: function () { return null; } };
  ctx.window = ctx; vm.createContext(ctx);
  vm.runInContext(appJs.slice(appJs.indexOf("var CURRENCY ="), appJs.indexOf("/** \"200,000\"")), ctx);
  vm.runInContext(read("js/sessions.js"), ctx, { filename: "js/sessions.js" });
  function S(o) { return Object.assign({ id: "s", date: "2026-10-01", time: "17:00", duration: 2, calculated: true, groupId: "g", players: ["a", "b", "c", "d"], courtCost: 0, shuttleTotal: 0, otherCosts: [], dinner: null, settled: {} }, o); }
  var cases = [
    ["plain court", S({ courtCost: 200000, courtPayer: "a" })],
    ["court+shuttle+dinner, different payers", S({ courtCost: 240000, courtPayer: "a", shuttleTotal: 95000, shuttlePayer: "b", dinner: { totalBill: 311000, paidBy: "c", diners: ["a", "c", "d"] } })],
    ["15% discount, uneven", S({ courtCost: 333333, courtPayer: "a", shuttleTotal: 77777, shuttlePayer: "b", discount: { type: "percent", value: 15 } })],
    ["discount bigger than the bill", S({ courtCost: 100000, courtPayer: "a", discount: { type: "amount", value: 500000 } })],
    ["discount on zero", S({ courtCost: 0, discount: { type: "percent", value: 20 } })],
    ["payer not playing", S({ courtCost: 300000, courtPayer: "ghost" })],
    ["other cost for a non-player", S({ courtCost: 100000, courtPayer: "a", otherCosts: [{ desc: "water", amount: 40000, paidBy: "b", forUid: "f" }] })],
    ["diner not in players", S({ courtCost: 100000, courtPayer: "a", dinner: { totalBill: 200000, paidBy: "a", diners: ["a", "e"] } })],
    ["two-way netting", S({ players: ["a", "b"], courtCost: 200000, courtPayer: "a", shuttleTotal: 190000, shuttlePayer: "b" })],
    ["7 players, thirds", S({ players: ["a", "b", "c", "d", "e", "f", "ghost"], courtCost: 100001, courtPayer: "a", shuttleTotal: 99999, shuttlePayer: "b" })],
    ["drink for one, bought by that one", S({ courtCost: 100000, courtPayer: "a", otherCosts: [{ desc: "drink", amount: 25000, paidBy: "b", forUid: "b" }] })],
    ["dinner without diners is left out", S({ courtCost: 100000, courtPayer: "a", dinner: { totalBill: 200000, paidBy: "a", diners: [] } })],
    ["no players", S({ players: [], courtCost: 100000, courtPayer: "a" })],
    ["percent discount over 100 is capped", S({ courtCost: 90000, courtPayer: "a", shuttleTotal: 30000, shuttlePayer: "b", discount: { type: "percent", value: 140 } })],
    ["two other costs same label merge in the breakdown", S({ courtCost: 120000, courtPayer: "a", otherCosts: [{ desc: "water", amount: 20000, paidBy: "b", forUid: null }, { desc: "water", amount: 10000, paidBy: "b", forUid: null }, { desc: "tape", amount: 15000, paidBy: "c", forUid: "d" }] })],
    ["tied receivers sort by localeCompare (az before Bz)", S({ players: ["x", "y", "Bz", "az"], otherCosts: [{ desc: "a", amount: 40000, paidBy: "Bz", forUid: null }, { desc: "b", amount: 40000, paidBy: "az", forUid: null }] })],
    ["mixed-case ids sort like localeCompare", S({ players: ["uB1", "ua2", "Uc3", "ud4", "u_e5"], courtCost: 250000, courtPayer: "ud4", shuttleTotal: 61000, shuttlePayer: "Uc3", otherCosts: [{ desc: "x", amount: 33000, paidBy: "ua2", forUid: null }] })]
  ];
  var out = [];
  [1000, 1].forEach(function (round) {
    ctx.ROUND_TO = round;
    cases.forEach(function (c) {
      var s = c[1], L = ctx.computeLedger(s);
      out.push({ name: c[0] + " (roundTo " + round + ")", roundTo: round, session: s, ledger: L,
        rounding: ctx.ledgerRounding(s, L), grand: ctx._grandOf(s),
        breakdowns: L.transfers.map(function (tr) { return ctx.transferBreakdown(tr); }),
        open: ctx.openTransfers(Object.assign({}, s, { settled: L.transfers.length ? (function () { var o = {}; o[L.transfers[0].key] = true; return o; })() : {} })).map(function (tr) { return tr.key; }) });
    });
  });
  ctx.ROUND_TO = 1000;
  var court = [
    { court: { price: 100000, priceBands: [] }, time: "17:00", duration: 2 },
    { court: { price: 100000, priceBands: [{ from: "18:00", to: "21:00", price: 150000 }] }, time: "17:00", duration: 2 },
    { court: { price: 100000, priceBands: [{ from: "18:00", to: "21:00", price: 150000 }, { from: "21:00", to: "23:00", price: 120000 }] }, time: "17:30", duration: 3.5 },
    { court: { price: 80000, priceBands: [{ from: "22:00", to: "02:00", price: 200000 }] }, time: "21:00", duration: 3 },
    { court: { price: 80000, priceBands: [{ from: "06:00", to: "09:00", price: 50000 }] }, time: "", duration: 2 },
    { court: { price: 80000, priceBands: [{ from: "06:00", to: "09:00", price: 50000 }] }, time: "07:00", duration: 0 },
    { court: null, time: "07:00", duration: 2 }
  ].map(function (c) { return { input: c, result: ctx.courtCostFor(c.court, c.time, c.duration) }; });
  var disc = [[{ type: "amount", value: 5000 }, 20000], [{ type: "percent", value: 10 }, 99999], [{ type: "percent", value: 250 }, 1000], [null, 500], [{ type: "amount", value: -5 }, 100], [{ type: "amount", value: 1000 }, 0]]
    .map(function (x) { return { discount: x[0], gross: x[1], result: ctx.discountOf(x[0], x[1]) }; });
  write("ledger.json", { source: "js/sessions.js", version: version, cases: out, courtCost: court, discount: disc });
})();

/* ------------------------------------------------- stats (Elo) + stats-core */
(function () {
  var names = { me: "Me", john: "John", ton: "Ton", mike: "Mike", al: "Al", bo: "Bo", cy: "Cy" };
  var ctx = { console: console, GROUPS_ON: true, currentGroupId: "g", currentUser: { uid: "me" }, localStorage: { getItem: function () { return null; }, setItem: function () {} },
    t: function (k) { return { insLineBest: "You win {pct} with {name}.", insLineTough: "Only {pct} with {name}." }[k] || k; }, getUserName: function (u) { return names[u] || u; }, escapeHtml: function (x) { return String(x); }, icon: function () { return ""; },
    _todayIso: function () { return "2026-10-18"; }, avatarHtml: function () { return ""; }, personHtml: function (u) { return "[" + names[u] + "]"; },
    findUser: function () { return {}; }, memberOf: function () { return null; }, normLevel: function (x) { return x || ""; }, levelBadgeHtml: function () { return ""; },
    badgesHtml: function () { return ""; }, byNameAZ: function (a) { return a; }, fmtDate: function (d) { return d; }, plainUserName: function () { return ""; }, setBreadcrumb: function () {}, refreshCurrentPage: function () {}, document: {}, setTimeout: setTimeout, lastSessions: [] };
  ctx.window = ctx; vm.createContext(ctx);
  ["js/stats.js", "js/stats-core.js"].forEach(function (f) { vm.runInContext(read(f), ctx, { filename: f }); });

  function G(a, b, wins, date, n) { return { id: date + "_" + a.join("") + "_" + n, date: date, teamA: a, teamB: b, minutes: 20, games: [wins ? { a: 21, b: 10 } : { a: 10, b: 21 }] }; }
  // Scenario 1: the stats-core.test.js data set
  var M1 = [];
  for (var i = 0; i < 3; i++) M1.push(G(["me", "john"], ["al", "bo"], true, "2025-03-0" + (i + 1), i));
  for (var j = 0; j < 9; j++) M1.push(G(["me", "ton"], ["al", "bo"], true, "2026-10-0" + (j + 1), j));
  for (var k = 0; k < 3; k++) M1.push(G(["me", "ton"], ["al", "bo"], false, "2026-10-1" + k, k));
  for (var n = 0; n < 8; n++) M1.push(G(["mike", "ton"], ["al", "cy"], true, "2026-09-1" + n, n));
  // Scenario 2: seeded mix: singles, best of 3, draws, 4 months, 8 players
  var rnd = seeded(2027), P = ["p0", "p1", "p2", "p3", "p4", "p5", "p6", "p7"], M2 = [];
  function pick(cnt) { var pool = P.slice(), o = []; while (o.length < cnt) o.push(pool.splice(Math.floor(rnd() * pool.length), 1)[0]); return o; }
  for (var q = 0; q < 90; q++) {
    var single = rnd() < 0.15, four = pick(single ? 2 : 4), ng = rnd() < 0.3 ? 3 : 1, gms = [];
    for (var g = 0; g < ng; g++) {
      var w = Math.floor(rnd() * 12), l = 21 + (rnd() < 0.2 ? Math.floor(rnd() * 5) : 0), flip = rnd() < 0.5;
      gms.push(flip ? { a: l, b: w } : { a: w, b: l });
    }
    if (rnd() < 0.06) gms = [{ a: 21, b: 21 }];            // a draw: counts as played, no rating change
    if (rnd() < 0.04) gms = [{ a: null, b: null }];        // an empty game: ignored
    var month = 7 + Math.floor(q / 23), day = 1 + (q % 23);
    M2.push({ id: "m" + q, date: "2026-" + (month < 10 ? "0" : "") + month + "-" + (day < 10 ? "0" : "") + day, teamA: single ? [four[0]] : four.slice(0, 2), teamB: single ? [four[1]] : four.slice(2), minutes: 10 + Math.floor(rnd() * 25), games: gms });
  }
  function load(M) { ctx.lastMatches = M.slice().sort(function (a, b) { return a.date.localeCompare(b.date); }); ctx._statsCache = null; ctx._sfMemo = { ref: null, day: "", map: {} }; return ctx.lastMatches; }
  function norm(S) {
    var o = { players: {}, pairs: {}, h2h: [], ranked: S.ranked.map(function (p) { return p.uid; }), month: S.month, rankChange: S.rankChange };
    Object.keys(S.players).forEach(function (u) {
      var p = S.players[u];
      o.players[u] = { uid: u, rating: p.rating, comp: p.comp, played: p.played, wins: p.wins, losses: p.losses, minutes: p.minutes, ptsDiff: p.ptsDiff, games: p.games, streak: p.streak,
        maxStreak: p.maxStreak || 0, monthStart: p.monthStart, compAtStart: p.compAtStart === undefined ? null : p.compAtStart, monthWins: p.monthWins, monthLosses: p.monthLosses,
        monthPlayed: p.monthPlayed, monthMinutes: p.monthMinutes, partners: p.partners, opponents: p.opponents, byMonth: p.byMonth,
        history: p.history.map(function (h) { return { at: h.at, r: h.r, d: h.d, id: h.mm.id }; }) };
    });
    Object.keys(S.pairs).forEach(function (k) {
      var p = S.pairs[k];
      o.pairs[k] = { key: k, rating: p.rating, comp: p.comp, wins: p.wins, losses: p.losses, monthStart: p.monthStart, compAtStart: p.compAtStart === undefined ? null : p.compAtStart, monthWins: p.monthWins, monthLosses: p.monthLosses };
    });
    S.h2h.forEach(function (h) { o.h2h.push({ id: h.m.id, w: h.w, pts: h.pts }); });
    return o;
  }
  var sets = [["stats-core.test data", M1, ["me", "ton", "john", "mike", "al", "zed"]], ["seeded mix 90 matches", M2, P.concat(["zed"])]];
  var elo = [], core = [];
  sets.forEach(function (s) {
    var M = load(s[1]);
    elo.push({ name: s[0], today: "2026-10-18", matches: M, stats: norm(ctx.computeStats()),
      matchScores: M.map(function (m) { return { id: m.id, score: ctx.matchScore(m), winner: ctx.matchWinner(m), pairA: ctx.pairKey(m.teamA || []), pairB: ctx.pairKey(m.teamB || []) }; }) });
    var per = {};
    s[2].forEach(function (u) {
      per[u] = {};
      ["all", "month", "3m", "6m", "1y"].forEach(function (sc) {
        var sf = ctx.statsFor(u, sc), bp = ctx.bestPartnerOf(u, sc), wp = ctx.worstPartnerOf ? ctx.worstPartnerOf(u, sc) : null;
        per[u][sc] = { played: sf.played, decided: sf.decided, wins: sf.wins, losses: sf.losses, winRate: sf.winRate, streakNow: sf.streakNow, streakBest: sf.streakBest, pts: sf.pts,
          rank: ctx.rankOf(u, sc), best: bp ? { uid: bp.uid, n: bp.n, w: bp.w, l: bp.l, rate: bp.rate } : null, worst: wp ? { uid: wp.uid, n: wp.n, w: wp.w, l: wp.l, rate: wp.rate } : null,
          partners: ctx.partnerList(u, sc).map(function (x) { return { uid: x.uid, n: x.n, w: x.w, l: x.l, rate: x.rate }; }) };
      });
      var tr = ctx.ratingTrend(u, "all");
      per[u].trend = tr ? { vals: tr.vals, peak: tr.peak, end: tr.end, start: tr.start } : null;
    });
    var ranked = {};
    ["all", "month", "3m"].forEach(function (sc) { ranked[sc] = ctx.rankedFor(sc).map(function (p) { return p.uid; }); });
    core.push({ name: s[0], today: "2026-10-18", matches: M, perPlayer: per, ranked: ranked });
  });
  write("elo.json", { source: "js/stats.js computeStats", version: version, ratingStart: ctx.RATING_START, k: ctx.RATING_K, rankMin: ctx.RANK_MIN_MATCHES, cases: elo });
  write("stats_core.json", { source: "js/stats-core.js", version: version, cases: core });
})();

/* --------------------------------------------------------- tournament */
(function () {
  var ctx = { console: console, Math: Math, JSON: JSON, isFinite: isFinite };
  vm.createContext(ctx); vm.runInContext(read("js/tournament.js"), ctx, { filename: "js/tournament.js" });
  function uids(n) { var a = []; for (var i = 0; i < n; i++) a.push("u" + i); return a; }
  function clone(x) { return JSON.parse(JSON.stringify(x)); }
  var cases = [];
  [[6, 11], [8, 5], [5, 3], [4, 9], [12, 21], [7, 2]].forEach(function (c) {
    var n = c[0], seed = c[1], T = ctx.tourNew(uids(n), seeded(seed)), start = clone(T), k = 0;
    // deterministic scores: the first team wins 21-(5..19) unless k % 3 === 2
    var scores = [];
    while (!ctx.tourRotDone(T)) {
      var g = ctx.tourNext(T), r = (k % 3 === 2) ? [14 + (k % 7), 21] : [21, 5 + ((k * 7) % 15)];
      ctx.tourApply(T, g, r[0], r[1]); scores.push(r); k++;
    }
    var table = ctx.tourStats(T).map(function (r) { return { id: r.id, w: r.w, l: r.l, pf: r.pf, pa: r.pa, p: r.p }; });
    var pairs = ctx.tourPairs(T);
    var afterRot = clone(T);
    ctx.tourDraw(T, seeded(seed + 100));
    var drawn = clone(T), pscores = [], pk = 0, guard = 0;
    while (!ctx.tourComplete(T) && guard++ < 40) {
      var pg = ctx.tourNext(T); if (!pg) break;
      var pr = (pk % 2 === 0) ? [21, 12 + (pk % 6)] : [15 + (pk % 5), 21];
      ctx.tourApply(T, pg, pr[0], pr[1]); pscores.push(pr); pk++;
    }
    cases.push({ n: n, seed: seed, rngSpec: "lcg: s=(s*1664525+1013904223)>>>0; s/4294967296", rotationScores: scores, playoffScores: pscores,
      kind: ctx.tourKind(drawn), start: start, afterRotation: afterRot, table: table, pairs: pairs, drawn: drawn, final: clone(T),
      complete: ctx.tourComplete(T), phase: ctx.tourPhase(T), order: ctx.tourOrder(T), estimate: ctx.tourEstimate ? ctx.tourEstimate(n, 15, null) : null });
  });
  write("tournament.json", { source: "js/tournament.js", version: version, cases: cases });
})();

write("meta.json", { webVersion: version, note: "Generated by flutter_app/tool/make_fixtures.js. Do not edit by hand." });
