/* Golden fixtures for the Flutter live package (P3).
   Runs the REAL pure functions of the web app (js/livescore.js, js/stats.js) and writes their answers to live_golden.json.
   Run from the web checkout root (origin/main files):
     node flutter_app/test/features/live/fixtures/gen_live_fixtures.js <livescore.js> <stats.js> <out.json>
   The Dart tests (test/features/live/live_rules_golden_test.dart) must return the same answers. */
var fs = require("fs"), vm = require("vm");
var lsSrc = fs.readFileSync(process.argv[2], "utf8"), stSrc = fs.readFileSync(process.argv[3], "utf8");
var out = process.argv[4];

/* ---- a context with just enough of the browser for livescore.js to load ---- */
var NAMES = { a: "Ann", b: "bob", c: "Cat", d: "dan", e: "Eve", f: "Fay", g: "Gus", h: "hal", i: "Ivy", j: "Jon" };
var cap = 31;
var ctx = {
  console: console, Math: Math, JSON: JSON, Date: Date, isFinite: isFinite, Object: Object, Array: Array, String: String, Number: Number, parseInt: parseInt, RegExp: RegExp,
  localStorage: { getItem: function () { return null; }, setItem: function () {}, removeItem: function () {} },
  window: { addEventListener: function () {} }, document: { addEventListener: function () {}, getElementById: function () { return null; }, body: { classList: { add: function () {}, remove: function () {}, contains: function () { return false; } } } },
  navigator: {}, t: function (k) { return k; }, getUserName: function (u) { return NAMES[u] || u; }, jsq: String,
  maxPoints: function () { return cap; }
};
vm.createContext(ctx);
vm.runInContext(lsSrc, ctx);
/* scoreProblem lives in stats.js: take just it (and maxPoints is the stub above) */
var sp = stSrc.match(/function scoreProblem[\s\S]*?\n\}\n/)[0];
vm.runInContext(sp, ctx);
vm.runInContext(stSrc.match(/function byNameAZ[\s\S]*?\n\}\n/)[0], ctx);
var J = function (x) { return JSON.parse(JSON.stringify(x)); };
var run = function (code) { return vm.runInContext(code, ctx); };

/* seeded random so the fixture never changes by itself */
var seed = 20261207;
function rnd() { seed = (seed * 1664525 + 1013904223) % 4294967296; return seed / 4294967296; }
function ri(n) { return Math.floor(rnd() * n); }

var G = {};

/* ---- lsOver / lsGamePoint / scoreProblem over a grid ---- */
G.over = []; G.problem = [];
[30, 31].forEach(function (c) {
  cap = c;
  for (var a = 0; a <= 33; a++) for (var b = 0; b <= 33; b++) {
    var o = ctx.lsOver(a, b, c), gp = ctx.lsGamePoint(a, b, c);
    G.over.push([c, a, b, o.done, o.winner, gp]);
  }
  for (var a2 = 0; a2 <= 40; a2++) for (var b2 = 0; b2 <= 40; b2++) {
    G.problem.push([c, a2, b2, ctx.scoreProblem(a2, b2)]);
  }
});

/* ---- lsApply / lsUndoLast: random scripts ---- */
G.scripts = [];
[30, 31].forEach(function (c) {
  cap = c;
  for (var n = 0; n < 40; n++) {
    var st = { sid: "s", type: "md", a: ["a", "b"], b: ["c", "d"], sa: 0, sb: 0, serve: "A", hist: [], over: null, startedAt: 1, saved: 0, bo: 1, sw: { A: 0, B: 0 }, gl: [], gid: "g" };
    var ops = [], steps = [];
    var bias = rnd() < 0.5 ? 0.5 : 0.8;   /* 0.8: one team runs away, 0.5: close games that reach the cap */
    for (var k = 0; k < 70; k++) {
      var r = rnd(), op;
      if (r < 0.06) op = ["u"];
      else if (r < 0.16) op = [rnd() < 0.5 ? "A" : "B", -1];
      else op = [rnd() < bias ? "A" : "B", 1];
      ops.push(op);
      st = op[0] === "u" ? ctx.lsUndoLast(st) : ctx.lsApply(st, op[0], op[1], c);
      steps.push([st.sa, st.sb, st.serve, st.over, st.hist.length]);
    }
    G.scripts.push({ cap: c, ops: ops, steps: steps, finalHist: J(st.hist) });
  }
});

/* ---- series ---- */
G.series = [];
[1, 2, 3, 5].forEach(function (bo) {
  for (var wa = 0; wa <= 3; wa++) for (var wb = 0; wb <= 3; wb++) ["A", "B"].forEach(function (w) {
    var st = { bo: bo, sw: { A: wa, B: wb }, over: w, sa: 21, sb: 15, gl: [{ a: 1, b: 2 }] };
    ctx.__st = st; ctx.__w = w;
    var after = J(run("lsSeriesAfter(__st, __w)"));
    G.series.push({ bo: bo, wa: wa, wb: wb, w: w, need: run("lsNeed(__st)"), after: after, decided: run("lsMatchDecided(__st, __w)"), end: run("_lsEnd(__st)"), shown: J(run("_lsShown(__st)")) });
  });
});

/* ---- "Change ends?" question ---- */
G.ends = [];
[1, 2, 3].forEach(function (bo) { for (var wa = 0; wa <= 2; wa++) for (var wb = 0; wb <= 2; wb++) [[0, 0], [5, 3], [11, 4], [3, 11], [10, 10], [20, 18]].forEach(function (sc) {
  [null, "A"].forEach(function (over) {
    var st = { bo: bo, sw: { A: wa, B: wb }, sa: sc[0], sb: sc[1], over: over };
    ctx.__st = st; G.ends.push({ st: st, code: run("_lsEndsCode(__st)") });
  });
}); });

/* ---- game window ---- */
G.window = [];
[[1000000, null, 1000000 + 30000], [1000000, 1000000 + 600000, 1000000 + 1500000], [1000000, null, 1000000 + 400 * 60000], [5000, 9000, 9000 + 89 * 60000 + 31000], [0, 0, 1000]].forEach(function (c) {
  ctx.__st = { startedAt: c[0] || undefined, firstAt: c[1] || undefined }; ctx.__now = c[2];
  G.window.push({ startedAt: c[0], firstAt: c[1], now: c[2], res: J(run("lsGameWindow(__st, __now)")) });
});

/* ---- suggest a fair pair ---- */
G.suggest = [];
var ALL = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j"];
for (var n2 = 0; n2 < 160; n2++) {
  var np = 3 + ri(8), players = ALL.slice(0, np).sort(function () { return rnd() - 0.5; });
  var type = rnd() < 0.25 ? "singles" : "md", size = type === "singles" ? 1 : 2, games = [], ng = ri(14);
  for (var gi = 0; gi < ng; gi++) {
    var pool = players.slice().sort(function () { return rnd() - 0.5; });
    if (pool.length < size * 2) break;
    games.push({ a: pool.slice(0, size), b: pool.slice(size, size * 2) });
  }
  ctx.__p = players; ctx.__g = games; ctx.__t = type;
  G.suggest.push({ players: players, games: games, type: type, res: J(run("lsSuggestPair(__p, __g, __t)")) });
}

/* ---- change-player ranking and add-player lists ---- */
G.rank = [];
for (var n3 = 0; n3 < 30; n3++) {
  var pool2 = ALL.slice(0, 3 + ri(7)), taken = pool2.filter(function () { return rnd() < 0.3; }), counts = {};
  pool2.forEach(function (u) { if (rnd() < 0.8) counts[u] = ri(6); });
  ctx.__pool = pool2; ctx.__taken = taken; ctx.__counts = counts;
  G.rank.push({ pool: pool2, taken: taken, counts: counts, res: J(run("lsChangeRank(__pool, __taken, __counts, function (u) { return getUserName(u); })")) });
}
G.addLists = [];
ctx.plainUserNameSafe = function (u) { return NAMES[u] || u; };
for (var n4 = 0; n4 < 30; n4++) {
  var inS = ALL.slice(0, 2 + ri(6)), takenL = inS.filter(function () { return rnd() < 0.3; });
  var roster = ALL.filter(function () { return rnd() < 0.6; }).map(function (u) { return { id: u }; });
  var q = ["", "a", "AN", "e", "zz"][ri(5)];
  ctx.__s = { players: inS }; ctx.__tk = takenL; ctx.__ro = roster; ctx.__q = q;
  G.addLists.push({ players: inS, taken: takenL, roster: roster.map(function (r) { return r.id; }), q: q, res: J(run("lsAddLists(__s, __tk, __ro, __q)")) });
}

/* ---- board active, follow kind, view swap, clean ---- */
G.active = [];
var NOW = 1700000000000;
[
  { a: ["a"], b: ["b"], hbMs: NOW - 1000 }, { a: ["a"], b: ["b"], hbMs: NOW - 89999 }, { a: ["a"], b: ["b"], hbMs: NOW - 90000 }, { a: ["a"], b: ["b"], hbMs: NOW - 200000 },
  { a: [], b: ["b"], hbMs: NOW }, { a: ["a"], b: [], hbMs: NOW }, { a: ["a"], b: ["b"], phase: "setup", hbMs: NOW }, { a: ["a"], b: ["b"], phase: "count", hbMs: NOW },
  { a: ["a"], b: ["b"], hb: NOW - 5000 }, { a: ["a"], b: ["b"], updatedAt: NOW - 95000 }, { a: ["a"], b: ["b"], hbAt: NOW - 3000 }, { a: ["a"], b: ["b"] }, null
].forEach(function (g) { ctx.__g = g; G.active.push({ g: g, res: run("liveBoardActive(__g, " + NOW + ")") }); });

G.follow = [];
[[{ sid: "x", over: "A" }, { sid: "x", over: null }], [{ sid: "x", over: "A" }, { sid: "x", over: "A" }], [{ sid: "x", over: null }, { sid: "x", over: null }],
 [{ sid: "x", over: null }, { sid: "y", over: null }], [{ sid: "x", over: "B" }, { sid: "y", over: null }], [null, { sid: "x" }], [{ sid: "x" }, null]].forEach(function (p) {
  ctx.__p = p[0]; ctx.__n = p[1]; G.follow.push({ prev: p[0], next: p[1], res: run("lsFollowKind(__p, __n)") });
});

G.viewSwap = [];
[[false, false], [true, false], [false, true], [true, true]].forEach(function (p) { G.viewSwap.push({ remote: p[0], mirror: p[1], res: run("_lsViewSwapped(" + p[0] + "," + p[1] + ")") }); });

G.clean = [];
[
  { sa: 5, sb: "7", bo: 9, a: ["a", "b", "c", "d", "e"], b: ["x"], sw: { A: 9, B: 2 }, gl: [{ a: 21, b: 3 }, null, { a: -2, b: 400 }], serve: "Z", over: "Q", theme: 200, tc: ["#aabbcc", "#112233", "#445566", "#778899"], swap: true, scorer: { uid: "u1", dev: "abcdefghijklmnopqrstuvwxyz", name: "N" }, hbAt: 1234 },
  { sa: -3, sb: 1.9, bo: 0, a: "no", b: null, sw: null, gl: "x", tc: ["#abc", "x", "y", "z"], swap: "yes", scorer: "bad", hb: 77, phase: "setup" },
  { sa: 100, sb: 0, bo: 3, a: ["a"], b: ["b"], gl: new Array(12).fill({ a: 1, b: 2 }), serve: "B", over: "B", phase: "wat", updatedAt: 55, test: 1 }
].forEach(function (x) {
  ctx.__x = J(x); var r = J(run("_lsClean(__x)")); G.clean.push({ input: J(x), res: r });
});

fs.writeFileSync(out, JSON.stringify(G));
console.log("wrote", out, fs.statSync(out).size, "bytes;", Object.keys(G).map(function (k) { return k + ":" + G[k].length; }).join(" "));
