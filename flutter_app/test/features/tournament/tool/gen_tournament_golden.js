/* Golden fixtures for the Flutter tournament engine (P4).
   Usage: node test/features/tournament/tool/gen_tournament_golden.js <path to js/tournament.js of the web app> <out.json> [--dump <scenario> <op>] (hallfame.js is read from the same folder as tournament.js)
   Runs the REAL web engine through seeded random scenarios (new tournament, play, correct, draw, pair out, undo,
   stand-ins, back in, series format, remove game, swap, live apply) and records, after every step, the return value
   and an FNV-1a hash of { state, table, pairs, phase, complete, order, matches }.
   test/features/tournament/golden_test.dart replays the same steps in Dart and compares every hash.
   Source of the web file: git show origin/main:js/tournament.js (v288). */
var fs = require("fs"), vm = require("vm");
var srcPath = process.argv[2], outPath = process.argv[3];
var dumpAt = process.argv[4] === "--dump" ? [+process.argv[5], +process.argv[6]] : null;
var ctx = { console: console, Math: Math, JSON: JSON, isFinite: isFinite, Object: Object, Array: Array, String: String, Number: Number, Date: Date };
vm.createContext(ctx); vm.runInContext(fs.readFileSync(srcPath, "utf8"), ctx);
var hofPath = process.argv[7] || srcPath.replace("tournament.js", "hallfame.js");
if (fs.existsSync(hofPath)) { ctx.localStorage = { getItem: function () { return null; }, setItem: function () {} }; vm.runInContext(fs.readFileSync(hofPath, "utf8"), ctx); }

function seeded(seed) { var s = seed >>> 0; return function () { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; }; }
function uids(n) { var a = []; for (var i = 0; i < n; i++) a.push("u" + i); return a; }
function nameOf(i) { return "N" + ((i * 7 + 3) % 23); }
function canon(x) {
  if (x === null || x === undefined) return "null";
  if (Array.isArray(x)) return "[" + x.map(canon).join(",") + "]";
  if (typeof x === "object") return "{" + Object.keys(x).sort().filter(function (k) { return x[k] !== undefined; }).map(function (k) { return JSON.stringify(k) + ":" + canon(x[k]); }).join(",") + "}";
  return JSON.stringify(x);
}
function fnv(s) { var h = 0x811c9dc5; for (var i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 0x01000193) >>> 0; } return h >>> 0; }
function snapshot(T) {
  var o = { T: T, table: ctx.tourStats(T), phase: ctx.tourPhase(T), complete: ctx.tourComplete(T), order: ctx.tourOrder(T), next: ctx.tourAll(T).indexOf(ctx.tourNext(T)) };
  o.pairs = ctx.tourRotDone(T) ? ctx.tourPairs(T) : null;
  if (ctx.tourKind(T) === "rr" && ctx.tourRotDone(T) && T.drawn) o.pairTable = ctx.tourPairTable(T);
  o.matches = ctx.tourMatches({ id: "S", date: "2026-10-24", groupId: "g", createdAt: 1000, courtName: "AP", tourney: T }, "g");
  var sess = { id: "S", date: "2026-10-24", groupId: "g", createdAt: 1000, courtName: "AP", tourney: T };
  if (ctx.hofRecord) o.hof = ctx.hofRecord(sess, "g", function (u) { return "P" + u; }, "u0");
  o.totals = ctx.tourTotals(T); o.anyOrder = ctx.tourAnyOrderCount(T);
  return canon(o);
}
function clone(x) { return JSON.parse(JSON.stringify(x)); }

function score(r) {
  var w = 21 + (r() < 0.12 ? 1 + Math.floor(r() * 9) : 0), l = w > 21 ? w - 2 : Math.floor(r() * 20);
  if (w > 30) { w = 30; l = 28; }
  return r() < 0.5 ? [w, l] : [l, w];
}

/* one scenario: returns { ops, hashes, results } ; ops are concrete so Dart replays them blindly */
function scenario(idx, kind, n, seed) {
  var r = seeded(seed * 31 + idx), ops = [], hashes = [], results = [], T = null;
  function run(op) {
    var res = null;
    if (op.op === "new") { T = op.kind === "v1" ? ctx.tourNewV1(uids(op.n), seeded(op.seed)) : ctx.tourNew(uids(op.n), seeded(op.seed)); res = true; }
    else if (op.op === "playNext") { var g = ctx.tourNext(T); if (g) { var a = ctx.tourApply(T, g, op.sa, op.sb); res = a; } }
    else if (op.op === "apply") { var all = ctx.tourAll(T); var g2 = all[op.gi]; if (g2) { res = { impact: ctx.tourImpact(T, g2, op.sa, op.sb), apply: ctx.tourApply(T, g2, op.sa, op.sb) }; } }
    else if (op.op === "draw") res = ctx.tourDraw(T, seeded(op.seed));
    else if (op.op === "markOut") res = ctx.tourMarkOut(T, op.p, op.why, op.note);
    else if (op.op === "undoOut") res = { impact: ctx.tourUndoImpact(T, op.p), undo: ctx.tourUndoOut(T, op.p) };
    else if (op.op === "sub") res = ctx.tourSub(T, op.gi, op.from, op.to, op.why, op.note, op.all, nameOf);
    else if (op.op === "backIn") res = ctx.tourBackIn(T, op.i, nameOf);
    else if (op.op === "setFormat") res = { loss: ctx.tourFormatLoss(T, op.key, op.fmt), set: ctx.tourSetFormat(T, op.key, op.fmt) };
    else if (op.op === "removeGame") res = ctx.tourRemoveGame(T, op.gi);
    else if (op.op === "swap") res = ctx.tourSwap(T, op.from, op.to, op.keep, nameOf);
    else if (op.op === "liveApply") {
      var all2 = ctx.tourAll(T), gg = all2[op.gi];
      if (gg) {
        var on = ctx.tourOn(gg), id = function (p) { return ctx.tourUid(T, p, op.gi); };
        var tour = { sid: "S", gi: op.gi, lab: gg.lab, a: on.a.map(id), b: on.b.map(id), subs: op.subs || [] };
        res = ctx.tourLiveApply(T, tour, op.sa, op.sb, op.swapSides ? tour.b : tour.a, op.swapSides ? tour.a : tour.b, nameOf, op.win);
      }
    }
    return res;
  }
  function push(op) {
    var res = run(op);
    ops.push(op); results.push(res === undefined ? null : JSON.parse(canon(res)));
    hashes.push(fnv(snapshot(T) + "|" + canon(res)));
    if (dumpAt && dumpAt[0] === idx && dumpAt[1] === ops.length - 1) console.log(snapshot(T) + "\nRES " + canon(res));
  }
  push({ op: "new", kind: kind, n: n, seed: seed });
  var steps = 40 + Math.floor(r() * 30);
  for (var i = 0; i < steps; i++) {
    var all = ctx.tourAll(T), x = r(), sc = score(r), on, g;
    if (x < 0.38 || i < 3) { push({ op: "playNext", sa: sc[0], sb: sc[1] }); }
    else if (x < 0.46) { push({ op: "draw", seed: Math.floor(r() * 1000) }); }
    else if (x < 0.54) { var gi = Math.floor(r() * all.length); push({ op: "apply", gi: gi, sa: sc[0], sb: sc[1] }); }
    else if (x < 0.6) { push({ op: "markOut", p: Math.floor(r() * (ctx.tourQ(T) / 2 + 1)), why: ["injury", "left", "other", "bad<"][Math.floor(r() * 4)], note: r() < 0.5 ? "knee<b>\n" : "" }); }
    else if (x < 0.65) { push({ op: "undoOut", p: Math.floor(r() * (ctx.tourQ(T) / 2)) }); }
    else if (x < 0.77) {
      var nx = ctx.tourNext(T), gi2 = nx ? all.indexOf(nx) : 0; g = all[gi2] || all[0]; on = ctx.tourOn(g).a.concat(ctx.tourOn(g).b);
      var from = on[Math.floor(r() * on.length)], el = ctx.tourEligible(T, g, from), to = r() < 0.15 ? -1 : (el.length ? el[Math.floor(r() * el.length)] : -1);
      push({ op: "sub", gi: r() < 0.8 ? gi2 : Math.floor(r() * all.length), from: from, to: to, why: ["injury", "left", "other"][Math.floor(r() * 3)], note: r() < 0.3 ? "ankle" : "", all: r() < 0.5 });
    }
    else if (x < 0.82) { var hh = T.hurt && T.hurt.length ? T.hurt[Math.floor(r() * T.hurt.length)].i : Math.floor(r() * T.n); push({ op: "backIn", i: hh }); }
    else if (x < 0.87) { push({ op: "setFormat", key: r() < 0.5 ? "fin" : "th", fmt: 1 + Math.floor(r() * 3) }); }
    else if (x < 0.9) { push({ op: "removeGame", gi: Math.floor(r() * all.length) }); }
    else if (x < 0.94) { var cur = ctx.tourCurIds(T), fr = cur[Math.floor(r() * cur.length)]; push({ op: "swap", from: fr, to: "x" + Math.floor(r() * 6), keep: r() < 0.3 ? [Math.floor(r() * all.length)] : [] }); }
    else {
      var nx2 = ctx.tourNext(T), gi3 = nx2 ? all.indexOf(nx2) : 0, g3 = all[gi3];
      var subs = [];
      if (g3 && r() < 0.35) { var on3 = ctx.tourOn(g3), idf = function (p) { return ctx.tourUid(T, p, gi3); }, fp = on3.a[0], el3 = ctx.tourEligible(T, g3, fp); if (el3.length) subs = [{ from: idf(fp), to: idf(el3[0]), why: "injury", note: "", all: false }]; }
      push({ op: "liveApply", gi: gi3, sa: sc[0], sb: sc[1], subs: subs, swapSides: r() < 0.4, win: r() < 0.5 ? { startAt: 1000, endAt: 1000 + 600000 } : null });
    }
  }
  /* finish: play everything out so the late stages are covered in every scenario */
  var guard = 0;
  while (guard++ < 60) {
    if (ctx.tourRotDone(T) && !T.drawn) { push({ op: "draw", seed: seed + 5 }); continue; }
    if (!ctx.tourNext(T)) break;
    var s2 = score(r); push({ op: "playNext", sa: s2[0], sb: s2[1] });
  }
  return { name: kind + n + "-s" + seed, ops: ops, hashes: hashes, results: results };
}

var list = [], idx = 0;
for (var n = 4; n <= 20; n++) { list.push(["v2", n, n * 3 + 1]); list.push(["v2", n, n * 5 + 2]); }
[6, 8].forEach(function (n) { for (var s = 1; s <= 4; s++) list.push(["v1", n, s + n]); });
var scen = list.map(function (c) { return scenario(idx++, c[0], c[1], c[2]); });
if (!dumpAt) {
  /* plain draws: same seed, same schedule (tests/tournament.test.js 1, tournament-v249.test.js 1) */
  var draws = [];
  for (var n2 = 4; n2 <= 20; n2++) for (var sd = 1; sd <= 12; sd++) { var Tn = ctx.tourNew(uids(n2), seeded(sd * 7 + n2)); draws.push({ n: n2, seed: sd * 7 + n2, hash: fnv(canon(Tn)), games: Tn.games.length }); }
  [6, 8].forEach(function (n3) { for (var s3 = 1; s3 <= 40; s3++) { var Tv = ctx.tourNewV1(uids(n3), seeded(s3)); draws.push({ n: n3, seed: s3, v1: true, hash: fnv(canon(Tv)), games: Tv.games.length }); } });
  var est = []; for (var n4 = 4; n4 <= 20; n4++) est.push({ n: n4, text: ctx.tourEstimateText(ctx.tourEstimate(n4)) });
  fs.writeFileSync(outPath, JSON.stringify({ source: "js/tournament.js", version: "v288", rngSpec: "lcg: s=(s*1664525+1013904223)>>>0; s/4294967296", hash: "fnv1a32 over canon(json): sorted keys, undefined dropped", draws: draws, estimates: est, scenarios: scen }));
  console.log("wrote", outPath, scen.length, "scenarios,", scen.reduce(function (a, s) { return a + s.ops.length; }, 0), "steps");
}
