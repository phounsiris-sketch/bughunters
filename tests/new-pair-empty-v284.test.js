/* Run: node tests/new-pair-empty-v284.test.js — v284: "Continue · new pair" opens setup with both teams EMPTY; "Suggest a pair" is optional. */
var fs = require("fs"), vm = require("vm"), assert = require("assert");
var ls = fs.readFileSync("js/livescore.js", "utf8"), i18n = fs.readFileSync("js/i18n.js", "utf8");
var ctx = { console: console, localStorage: { getItem: function () { return null; }, setItem: function () {} } }; ctx.window = ctx; vm.createContext(ctx);
vm.runInContext(i18n + "\n;this.__tr = translations;", ctx);
["lsSuggestBtn", "lsNewPairHint"].forEach(function (k) { assert.ok(ctx.__tr.en[k] && /[^\x00-\x7F]/.test(ctx.__tr.la[k]), k + " in EN and LA"); });
assert.ok(/tap Suggest/.test(ctx.__tr.en.lsNewPairHint), "hint says pick or tap Suggest");
assert.ok(ctx.__tr.la.lsSuggestBtn !== ctx.__tr.en.lsSuggestBtn);

var fn = function (n) { return ls.match(new RegExp("function " + n + "[\\s\\S]*?\\n\\}\\n"))[0]; };
var sb = { _lsPE: null, _lsTarget: "B", saved: 0, shown: 0, rendered: 0, toast: 0, t: function (k) { return k; }, showToast: function () { sb.toast++; }, lsSave: function () {}, lsRender: function () { sb.rendered++; },
  _lsSession: function () { return { players: ["a", "b", "c", "d", "e", "f"] }; }, _lsSessionGames: function (s, la, lb) { return [{ a: la, b: lb }]; } };
vm.createContext(sb);
vm.runInContext(fn("lsSuggestPair") + fn("lsApplyNextPair") + fn("_lsLine") + fn("_lsLineSaved") + fn("lsSuggestNow"), sb);
sb.live = { type: "md", bo: 3, sw: { A: 1, B: 0 }, swapSides: 1, a: ["a", "b"], b: ["c", "d"], gid: "g1", scorer: { dev: "me" } };
sb.lsApplyNextPair({ players: ["a", "b", "c", "d", "e", "f"] }, ["a", "b"], ["c", "d"]);
assert.strictEqual(sb.live.a.length + sb.live.b.length, 0, "both teams empty");
assert.strictEqual(sb.live.np, 1); assert.strictEqual(sb._lsTarget, null, "target resets: Team A slot 1");
assert.strictEqual(sb.live.type, "md"); assert.strictEqual(sb.live.bo, 3); assert.strictEqual(sb.live.gid, "g1", "gid/scorer untouched here (lsSaveGame sets the new gid)");
sb.lsSuggestNow();
var all = sb.live.a.concat(sb.live.b);
assert.strictEqual(all.length, 4); assert.ok(all.indexOf("e") >= 0 && all.indexOf("f") >= 0, "suggestion (v285 rule): fewest games first, so the players who sat out");
assert.ok(sb.live.a.slice().sort().join() !== "a,b" && sb.live.b.slice().sort().join() !== "a,b", "suggestion: a+b already partnered, not repeated");
assert.strictEqual(sb.rendered, 1);
sb.live.np = 0; sb.live.a = []; sb.lsSuggestNow(); assert.strictEqual(sb.live.a.length, 0, "no suggest outside the new-pair setup");

assert.ok(/onclick="lsSuggestNow\(\)"/.test(ls), "button in the hint row");
assert.ok(!/live\.a = sug \? sug\.a : \[\]/.test(ls), "lsApplyNextPair no longer prefills");
assert.ok(/lsApplyNextPair\(s, la, lb\);\s*lsSave\(\); liveMode = "setup"/.test(ls), "new pair still saves and opens setup");
assert.ok(/live\.gid = lsNewGid\(\);\s*\n?\s*if \(next === "pair"/.test(ls) || /live\.gid = lsNewGid\(\);[\s\S]{0,60}next === "pair"/.test(ls), "new gid before the pair branch (v283)");
console.log("new-pair-empty-v284 ok");
