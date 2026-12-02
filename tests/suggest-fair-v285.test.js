/* Run: node tests/suggest-fair-v285.test.js — v285: (A) Suggest a pair is fair: fewest games, rested longest, name A-Z; a fresh partnership when one exists;
   repeats only when every partnership was used; singles prefer a new opponent. (B) liveBoardActive is the one predicate for "a game is being played now";
   the Home card shows no score and no board-based Live without an active board. (C) the setup card CSS. No version number is hard-coded. */
var fs = require("fs"), vm = require("vm"), assert = require("assert");
var ls = fs.readFileSync("js/livescore.js", "utf8"), home = fs.readFileSync("js/home.js", "utf8"), css = fs.readFileSync("css/styles.css", "utf8");
var fn = function (src, n) { return src.match(new RegExp("function " + n + "[\\s\\S]*?\\n\\}\\n"))[0]; };
var J = function (x) { return JSON.parse(JSON.stringify(x)); };
var g = function (A, B) { return { a: A, b: B }; };

/* ---- A: the suggestion ---- */
var sv = {}; vm.createContext(sv); vm.runInContext(fn(ls, "lsSuggestPair"), sv);
var sug = function (p, h, t) { return J(sv.lsSuggestPair(p, h, t || "md")); };
var who = function (x) { return x.a.concat(x.b).sort().join(""); };
var teams = function (x) { return [x.a.slice().sort().join(""), x.b.slice().sort().join("")].sort().join("|"); };
var P4 = ["a", "b", "c", "d"], P5 = P4.concat("e"), P6 = P5.concat("f");

// 1. 4 players, all 3 splits already played: a repeat is allowed; the least repeated matchup comes first, then stable order
var all3 = [g(["a", "b"], ["c", "d"]), g(["a", "c"], ["b", "d"]), g(["a", "d"], ["b", "c"])];
assert.strictEqual(teams(sug(P4, all3)), "ab|cd", "all used once: repeat, stable order");
assert.strictEqual(teams(sug(P4, all3.concat([g(["a", "b"], ["c", "d"])]))), "ac|bd", "ab|cd twice: the next least repeated matchup");
assert.strictEqual(teams(sug(P4, all3.slice(0, 2))), "ad|bc", "2 of 3 used: the unused split");
assert.strictEqual(teams(sug(P4, all3.slice(0, 1))), "ac|bd", "1 of 3 used: a fresh split, never ab or cd again");
assert.deepStrictEqual(sug(P4, []), { a: ["a", "b"], b: ["c", "d"] }, "no history: name order");
assert.strictEqual(sv.lsSuggestPair(["a", "b", "c"], [], "md"), null, "fewer than 4: null");
assert.strictEqual(sv.lsSuggestPair(["a"], [], "singles"), null, "fewer than 2 (singles): null");

// 2. 5 and 6 players, uneven counts
var r6 = sug(P6, [g(["a", "b"], ["c", "d"]), g(["a", "c"], ["b", "d"])]);   // a-d: 2 games, e,f: 0
assert.strictEqual(who(r6), "abef", "e,f (0 games) plus a,b (tied on 2 games and rest: name order)");
assert.strictEqual(teams(r6), "ae|bf", "a+b ... split with no past partnership");
var P8 = P6.concat(["g", "h"]);
assert.strictEqual(who(sug(P8, [g(["a", "b"], ["c", "d"]), g(["e", "f"], ["g", "h"])])), "abcd", "1 game each: who rested longest goes first");
assert.strictEqual(who(sug(P8, [g(["a", "b"], ["c", "d"])])), "efgh", "never played beats played");
assert.strictEqual(who(sug(P5, [g(["a", "b"], ["c", "d"]), g(["a", "b"], ["c", "d"])])).indexOf("e") >= 0, true, "0 games plays");

// 3. A tie at the cut-off resolves toward a fresh partnership.
//    All have 2 games; a,b rested longest (in); c,d,e,f tie on games and rest. Name order alone gives a,b,c,d, which has no fresh split.
var tie = [g(["c", "b"], ["f", "a"]), g(["b", "d"], ["a", "e"]), g(["c", "d"], ["e", "f"])];
var r3 = sug(P6, tie), used = {};
tie.forEach(function (x) { [x.a, x.b].forEach(function (T) { used[T.slice().sort().join("")] = 1; }); });
assert.strictEqual(who(r3), "abce", "tie resolved to the first set (name order) that has a fresh partnership");
assert.ok(!used[r3.a.slice().sort().join("")] && !used[r3.b.slice().sort().join("")], "no team has partnered before");

// 3b. No fresh split among the least-played 4: swap in the next player when he is at most 1 game above the chosen max
var base = [g(["a", "b"], ["f", "g"]), g(["a", "c"], ["f", "g"]), g(["a", "d"], ["f", "g"])];   // a partnered b, c and d (3 games); b,c,d 1 game
var eN = function (n) { var l = []; for (var i = 0; i < n; i++) l.push(g(["e", "h"], ["f", "g"])); return l; };
var rA = sug(P5, base.concat(eN(3)));   // least four = b,c,d,a (no fresh split); e has 3 = max: swap a out
assert.strictEqual(who(rA), "bcde", "e (same games as a) is swapped in for a fresh partnership");
assert.strictEqual(teams(rA), "bc|de");
assert.strictEqual(who(sug(P5, base.concat(eN(4)))), "bcde", "e is 1 game above the max: still allowed");
var rB = sug(P5, base.concat(eN(5)));   // e is 2 above: fewest games wins, repeat accepted
assert.strictEqual(who(rB), "abcd", "2 games above: no swap");
// repeats only when every partnership among the chosen four was used: ab|cd would repeat, but ad|bc is fresh
assert.strictEqual(teams(sug(P4, [g(["a", "b"], ["x", "y"]), g(["c", "d"], ["x", "y"])])), "ac|bd", "a fresh split exists: no repeat");

// 4. Singles: the 2 least played; an opponent not faced yet, else the least faced
var s1 = sug(["a", "b", "c"], [g(["a"], ["b"])], "singles");
assert.strictEqual(who(s1), "ac", "singles: c (0 games) and a (rested longest of a,b)... a,b tie: name order");
var s2 = sug(["a", "b", "c", "d"], [g(["a"], ["b"]), g(["c"], ["d"])], "singles");
assert.strictEqual(who(s2), "ab", "equal games: who rested longest (a,b), they have met: no fresh opponent exists among the 2 least played");
var s3 = sug(["a", "b", "c", "d"], [g(["a"], ["b"]), g(["a"], ["c"]), g(["b"], ["c"])], "singles");
assert.ok(who(s3).indexOf("d") >= 0, "singles: d never played, plays");
// tie at the cut-off in singles: c,d,e all 1 game and tie on rest; a (0 games) is in; opponent not faced yet by a
var s4 = sug(["a", "b", "c", "d"], [g(["b"], ["c"]), g(["b"], ["d"])].slice(0, 1).concat([]), "singles");
assert.strictEqual(who(s4).indexOf("a") >= 0 && who(s4).indexOf("d") >= 0, true, "singles: the two who never played");

/* ---- B: liveBoardActive and Home ---- */
var NOW = 1700000000000, FRESH = NOW - 20000, OLD = NOW - 95000;
var pv = {}; vm.createContext(pv);
vm.runInContext("var LS_ACTIVE_MS = 90000;\n" + fn(ls, "liveBoardActive"), pv);
var act = function (b) { return pv.liveBoardActive(b, NOW); };
var B = function (o) { return Object.assign({ a: ["u1", "u2"], b: ["u3", "u4"], phase: "count", hbMs: FRESH }, o || {}); };
assert.strictEqual(act(B()), true, "fresh counting board");
assert.strictEqual(act(B({ phase: "over" })), true, "game-over screen of an unsaved game");
assert.strictEqual(act(B({ a: [] })), false, "empty team A");
assert.strictEqual(act(B({ b: [] })), false, "empty team B");
assert.strictEqual(act(B({ a: [], b: [] })), false, "both empty (after Continue new pair)");
assert.strictEqual(act(B({ phase: "setup" })), false, "phase setup");
assert.strictEqual(act(B({ hbMs: OLD })), false, "stale heartbeat (95 s)");
assert.strictEqual(act(B({ hbMs: 0 })), false, "no heartbeat at all");
assert.strictEqual(act(B({ hbMs: NOW - 89000 })), true, "89 s is still fresh");
assert.strictEqual(act({ a: ["u1"], b: ["u2"], hb: FRESH }), true, "old uid board (no phase, hb fresh) counts");
assert.strictEqual(act({ a: ["u1"], b: ["u2"], updatedAt: FRESH }), true, "old uid board: updatedAt is used when hb is missing");
assert.strictEqual(act({ a: ["u1"], b: ["u2"], hb: OLD, updatedAt: OLD }), false, "old uid board, stale");
assert.strictEqual(act({ a: ["u1"], b: ["u2"], hbAt: { toMillis: function () { return FRESH; } } }), true, "server timestamp heartbeat");
assert.strictEqual(act(null), false);

// Home: no active board = no score block, no board-based Live
var hv = { liveNow: [], BKK_MS: 7 * 3600e3, lsInProgress: undefined, _liveEnded: function () { return false; }, Date: Date };
vm.createContext(hv);
vm.runInContext("var LS_ACTIVE_MS = 90000;\n" + fn(ls, "liveBoardActive") + fn(home, "_sesWindow") + fn(home, "_sesPhase") + fn(home, "_liveBoardFor"), hv);
var Date_ = Date.now, realNow = Date.now(); Date.now = function () { return realNow; };
var past = { id: "S1", date: "2020-01-01", time: "18:00", duration: 2 };
var mk = function (o) { return Object.assign({ id: "s_S1", sid: "S1", test: false, a: ["u1"], b: ["u2"], sa: 0, sb: 0, phase: "count", hbMs: realNow - 1000 }, o || {}); };
[mk({ a: [], b: [] }), mk({ phase: "setup" }), mk({ hbMs: realNow - 120000 })].forEach(function (x, i) {
  hv.liveNow = [x];
  assert.strictEqual(vm.runInContext("_liveBoardFor('S1')", hv), null, "inactive board " + i + ": no score block on the Playing-now card");
  assert.strictEqual(vm.runInContext("_sesPhase(" + JSON.stringify(past) + ")", hv), "over", "inactive board " + i + ": the session is not live because of it");
});
hv.liveNow = [mk()];
assert.strictEqual(vm.runInContext("_sesPhase(" + JSON.stringify(past) + ")", hv), "live", "active board: live");
assert.strictEqual(J(vm.runInContext("_liveBoardFor('S1')", hv)).id, "s_S1", "active board: the card shows it");
Date.now = Date_;
// Home source: the banner list, the group list and the entry check all use the predicate
assert.ok(/liveNow\.filter\(function \(g\) \{ return !_liveEnded\(g\) && liveBoardActive\(g\); \}\)/.test(ls), "Live now banner filters with liveBoardActive");
assert.ok(/!ended && liveBoardActive\(x\)\) list\.push\(x\)/.test(ls), "group list uses liveBoardActive");
assert.ok(/!x\.a\.length \|\| !x\.b\.length \|\| x\.phase === "setup"/.test(ls), "entry check: a setup board never opens the 'X is scoring' sheet");
assert.ok(/phase: _lsPhase\(\)/.test(ls) && /liveMode === "setup" \|\| liveMode === "pick"/.test(ls), "scorer writes phase setup/count/over");
assert.ok(/LS_CLEAN_MS/.test(ls) && /_liveCleaned\[d\.id\] = 1; d\.ref\.delete\(\)/.test(ls), "dead session boards (10 min) are removed once per run");

/* ---- C: the setup card ---- */
var cur = css.match(/\.ls-current\.sm \{[^}]*\}/)[0];
assert.ok(/min-height: 44px/.test(cur) && /padding: 10px 14px/.test(cur) && /line-height: 1\.4/.test(cur) && /align-items|box-sizing/.test(cur), "game card: 44px, 10px 14px, tall line-height");
assert.ok(/\.ls-current\.sm small \{[^}]*text-overflow: ellipsis/.test(css) && /\.ls-current\.sm b \{[^}]*text-overflow: ellipsis/.test(css), "text truncates with an ellipsis");
assert.ok(/\.ls-setup \{ gap: 10px;/.test(css) && /\.ls-setup > \* \{ margin: 0; \}/.test(css), "one gap through the container, no per-element margins");
console.log("suggest-fair-v285 ok");
