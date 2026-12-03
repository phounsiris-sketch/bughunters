/* Run: node tests/live-players-v286.test.js — v286: the live score Players editor (the setup screen's team boxes + pool inside the running game, score stays
   with the side, Done = apply + save + share + change entry + Undo toast, Back discards), tournament games keep the v281 stand-in sheet. */
var fs = require("fs"), vm = require("vm"), assert = require("assert");
var store = {}, toasts = [], els = {}, timers = [], canEdit = true, shared = 0, asked = [];
var users = ["a", "b", "c", "d", "e", "f", "g", "h"].map(function (x) { return { id: x, displayName: x.toUpperCase() }; });
var liveEl = { innerHTML: "", classList: { add: function () {}, remove: function () {} }, querySelector: function () { return null; } };
function mkEl() {
  var e = { _cls: {}, parentNode: null, setAttribute: function () {}, set innerHTML(v) { this._h = v; }, get innerHTML() { return this._h || ""; },
    classList: { add: function (c) { e._cls[c] = 1; }, remove: function (c) { delete e._cls[c]; } } };
  return e;
}
var ctx = { console: console, Math: Math, JSON: JSON, Date: Date, isFinite: isFinite, Object: Object, Array: Array, String: String, Number: Number, parseInt: parseInt, Promise: Promise,
  t: function (k) { return k; }, showToast: function (m) { toasts.push(m); }, icon: function (n) { return "[" + n + "]"; }, serveShuttleHtml: function () { return ""; }, jsq: String, avatarHtml: function () { return ""; },
  personHtml: function (u) { return "<i>" + u + "</i>"; }, fmtDate: String, escapeHtml: String, getUserName: function (u) { return u.toUpperCase(); },
  plainUserName: function (u) { return u ? u.displayName : "?"; }, findUser: function (id) { return users.filter(function (u) { return u.id === id; })[0] || null; },
  byNameAZ: function (l) { return l.slice().sort(); }, maxPoints: function () { return 30; }, askYes: function (m, f, o) { asked.push({ m: m, f: f, o: o }); }, askConfirm: function () { throw new Error("no confirm allowed"); },
  currentUser: { uid: "host" }, currentGroupId: "g1", lastSessions: [],
  canEditSessionDetails: function () { return canEdit; }, can: function () { return true; },
  sessionMatches: function () { return ctx.__matches || []; },
  fsdb: { collection: function () { return { doc: function () { return { set: function () { shared++; return { then: function () { return { catch: function () {} }; } }; }, update: function () { return { catch: function () {} }; }, delete: function () { return { catch: function () {} }; } }; } }; } },
  document: { getElementById: function (id) { return id === "liveScreen" ? liveEl : els[id] || null; },
    createElement: mkEl, body: { classList: { add: function () {}, remove: function () {} }, appendChild: function (e) { els[e.id] = e; e.parentNode = { removeChild: function () { delete els[e.id]; } }; } }, addEventListener: function () {}, hidden: false, documentElement: {} },
  navigator: {}, localStorage: { getItem: function (k) { return k in store ? store[k] : null; }, setItem: function (k, v) { store[k] = String(v); }, removeItem: function (k) { delete store[k]; } },
  setTimeout: function (f) { timers.push(f); return timers.length; }, clearTimeout: function () {}, setInterval: function () { return 1; }, clearInterval: function () {}, addEventListener: function () {} };
ctx.btoa = function (x) { return Buffer.from(x, "binary").toString("base64"); }; ctx.Uint8Array = Uint8Array; ctx.DataView = DataView;
ctx.window = ctx; vm.createContext(ctx);
["js/livescore.js", "js/tournament.js"].forEach(function (f) { vm.runInContext(fs.readFileSync(f, "utf8"), ctx, { filename: f }); });
var run = function (c) { return vm.runInContext(c, ctx); };
function S(o) { return Object.assign({ id: "S1", date: "2026-12-02", courtName: "C", players: ["a", "b", "c", "d", "e", "f"], createdBy: "host" }, o || {}); }
function L(o) { return Object.assign({ sid: "S1", type: "md", a: ["a", "b"], b: ["c", "d"], sa: 7, sb: 5, serve: "B", hist: [{ s: "A", serve: "A" }, { s: "B", serve: "B" }], over: null, startedAt: 111, saved: 0, bo: 3, sw: { A: 1, B: 0 }, gl: [{ a: 21, b: 10 }] }, o || {}); }
function setup(live, sess) { ctx.__l = live; ctx.__s = sess || S(); run("lastSessions = [__s]; live = __l; liveMode = 'count'; _lsDrawn = '';"); }
function J(x) { return JSON.parse(JSON.stringify(x)); }
var ls = fs.readFileSync("js/livescore.js", "utf8");
var toastH = function () { return els.lsChgToast ? els.lsChgToast.innerHTML : ""; };

// 1. menu: Players is the first item; no Change player, no Swap sides in the menu; tournament games get the same item
setup(L()); run("liveMode = 'menu'");
var m = run("_lsCountHtml()"), menu = m.slice(m.indexOf('class="ls-menu"'));
assert.ok(menu.indexOf("lsPlayersOpen()") > 0 && menu.indexOf("lsPlayersOpen()") < menu.indexOf("lsExit()") && /ls-menu-first/.test(menu) && /\[users\]<span>lsPlayers<\/span>/.test(menu), "Players first, prominent");
assert.ok(menu.indexOf("lsChangeOpen") < 0 && menu.indexOf("lsSwap()") < 0, "no old Change player item, no Swap sides item");
["lsExit()", "lsReset()", "lsOpenSettings()"].forEach(function (c) { assert.ok(menu.indexOf(c) > 0, c + " kept"); });
run("live.over = 'A'"); assert.ok(run("_lsCountHtml()").indexOf("lsPlayersOpen()") < 0, "game over: no Players item"); run("live.over = null");

// 2. open: same components as setup (teams, swap, pool, add, suggest), no type/format row, no rules; header + score; Done enabled when both teams are full
setup(L({ type: "md" }), S()); canEdit = true;
run("lsPlayersOpen()");
assert.strictEqual(run("liveMode"), "players"); assert.deepStrictEqual(J(run("_lsPE.a")), ["a", "b"]);
var h = run("_lsPlayersHtml()");
assert.ok(/ls-teams-swap[^>]*onclick="lsSwapTeams\(\)"/.test(h) && (h.match(/ls-team-box/g) || []).length === 2 && /onclick="lsRemove\('A','a'\)"/.test(h), "team boxes, swap, remove x");
assert.ok(/lsAdd\('e'\)/.test(h) && /lsAdd\('f'\)/.test(h) && !/lsAdd\('a'\)/.test(h), "pool = session players not on court");
assert.ok(/lsAddOpen\(\)/.test(h) && /lsSuggestNow\(\)/.test(h), "+ Add player and Suggest a pair");
assert.ok(!/ls-opts|lsRules|ls-rules|lsType\(|lsBo\(/.test(h), "no type/format row, no rules card");
assert.ok(/<b>lsPlayers<\/b><small>lsPeScore<\/small>/.test(h), "header Players + score line");
assert.ok(!/disabled/.test(h) && /onclick="lsPlayersDone\(\)"/.test(h), "Done enabled with full teams");
// the setup screen is built from the same functions
assert.ok(/_lsTeamsHtml\(\)/.test(ls.slice(ls.indexOf("function _lsSetupHtml"), ls.indexOf("function _lsPlayersHtml"))) && /_lsPoolHtml\(s\)/.test(ls.slice(ls.indexOf("function _lsSetupHtml"), ls.indexOf("function _lsPlayersHtml"))), "setup reuses the shared pieces");
canEdit = false; assert.ok(run("_lsPlayersHtml()").indexOf("lsAddOpen()") < 0, "Add player hidden without the right to edit"); canEdit = true;
// phase stays count: no board flip to setup
assert.strictEqual(run("_lsPhase()"), "count", "board phase stays count in the editor");

// 3. editing a draft never touches the game
var before = J(run("live")), sharedBefore = shared;
run("lsRemove('A','b')");
assert.deepStrictEqual(J(run("live.a")), ["a", "b"], "game untouched while editing"); assert.deepStrictEqual(J(run("_lsPE.a")), ["a"]);
assert.ok(/disabled/.test(run("_lsPlayersHtml()")), "Done disabled when a team is not full");
assert.strictEqual(run("_lsTargetSide()"), "A", "freed slot is the target"); assert.ok(/ls-team-box target/.test(run("_lsPlayersHtml()")));
assert.ok(store.godsmash_live_v1 === undefined || JSON.parse(store.godsmash_live_v1).a.join() === "a,b", "nothing saved before Done");
run("lsPlayersDone()"); assert.strictEqual(run("liveMode"), "players", "Done does nothing until both teams are full");
run("lsAdd('e')"); assert.deepStrictEqual(J(run("_lsPE.a")), ["a", "e"]);

// 4. Done: lineup applied, score/serve/hist/series kept, saved, shared, change recorded, toast with Undo
run("lsPlayersDone()");
var l = J(run("live"));
assert.deepStrictEqual(l.a, ["a", "e"]); assert.deepStrictEqual(l.b, ["c", "d"]);
["sa", "sb", "serve", "hist", "sw", "gl", "bo", "saved", "gid", "startedAt"].forEach(function (k) { assert.deepStrictEqual(l[k], before[k], k + " kept"); });
assert.strictEqual(run("liveMode"), "count"); assert.strictEqual(run("_lsPE"), null);
assert.deepStrictEqual(JSON.parse(store.godsmash_live_v1).a, ["a", "e"], "saved on the phone");
assert.strictEqual(l.changes.length, 1); assert.strictEqual(l.changes[0].out, "b"); assert.strictEqual(l.changes[0].in, "e"); assert.strictEqual(l.changes[0].sa, 7);
assert.ok(els.lsChgToast._cls.show && toastH().indexOf("lsPlayersUpdated") > 0 && toastH().indexOf("lsChangeUndo()") > 0, "toast Players updated + Undo");
timers.splice(0).forEach(function (f) { f(); }); assert.ok(shared > sharedBefore, "shared for the watchers");
assert.ok(!els.lsChgToast._cls.show, "toast leaves after the timer");
// Undo
run("lsPlayersOpen('d')"); run("lsAdd('f')"); run("lsPlayersDone()"); assert.deepStrictEqual(J(run("live.b")), ["c", "f"]);
run("lsChangeUndo()"); assert.deepStrictEqual(J(run("live.b")), ["c", "d"], "Undo restores the lineup"); assert.strictEqual(run("live.sa"), 7); assert.strictEqual(run("live.changes.length"), 1, "Undo also drops the change entry");

// 5. tapping a name opens the editor with that slot selected (freed, targeted)
setup(L(), S()); run("lsPlayersOpen('c')");
assert.deepStrictEqual(J(run("_lsPE.b")), ["d"]); assert.strictEqual(run("_lsTargetSide()"), "B"); assert.strictEqual(run("liveMode"), "players");
assert.ok(!els.lsChgSheet, "no out/in sheet");
// swap button: the players of A and B swap, the score stays with the side
run("_lsPEClose()"); run("lsPlayersOpen()"); run("lsSwapTeams()");
assert.deepStrictEqual(J(run("[_lsPE.a, _lsPE.b]")), [["c", "d"], ["a", "b"]]); assert.deepStrictEqual(J(run("[live.a, live.b]")), [["a", "b"], ["c", "d"]], "live untouched until Done");
run("lsPlayersDone()");
l = J(run("live")); assert.deepStrictEqual([l.a, l.b], [["c", "d"], ["a", "b"]]); assert.strictEqual(l.sa, 7); assert.strictEqual(l.sb, 5); assert.strictEqual(l.serve, "B");
assert.ok(l.changes.length === 4 && l.changes.every(function (c) { return c.swap === 1; }), "each moved player is logged");
run("lsChangeUndo()"); assert.deepStrictEqual(J(run("live.a")), ["a", "b"]);

// 6. Back: unchanged = closes silently; changed = asks first, discards
setup(L(), S()); asked.length = 0;
run("lsPlayersOpen(); lsPlayersBack()"); assert.strictEqual(asked.length, 0, "no question when nothing changed"); assert.strictEqual(run("liveMode"), "count");
run("lsPlayersOpen(); lsRemove('A','a'); lsAdd('e'); lsPlayersBack()");
assert.strictEqual(asked.length, 1); assert.strictEqual(run("liveMode"), "players", "still open until he answers"); assert.deepStrictEqual(J(run("live.a")), ["a", "b"]);
asked[0].f(); assert.strictEqual(run("liveMode"), "count"); assert.deepStrictEqual(J(run("live.a")), ["a", "b"], "discarded"); assert.strictEqual(run("_lsPE"), null);
// Done with no change = just closes, no change entry
run("lsPlayersOpen(); lsPlayersDone()"); assert.strictEqual(run("liveMode"), "count"); assert.ok(!run("live.changes && live.changes.length"));

// 7. singles: 1/1
setup(L({ type: "singles", a: ["a"], b: ["c"] })); run("lsPlayersOpen('a')"); assert.ok(/disabled/.test(run("_lsPlayersHtml()")));
run("lsAdd('b')"); assert.ok(!/disabled/.test(run("_lsPlayersHtml()"))); run("lsPlayersDone()"); assert.deepStrictEqual(J(run("live.a")), ["b"]);

// 8. Suggest a pair in the editor fills the draft only
setup(L({ sa: 0, sb: 0, hist: [], sw: { A: 0, B: 0 }, gl: [] }), S()); run("lsPlayersOpen(); lsSuggestNow()");
assert.deepStrictEqual(J(run("live.a")), ["a", "b"], "live untouched"); assert.strictEqual(run("_lsPE.a.length + _lsPE.b.length"), 4); run("_lsPEClose()");

// 9. add player in the editor goes to the draft (v277 sheet, same gates)
setup(L(), S()); canEdit = true; run("lsPlayersOpen('a')"); run("lsAddOpen()"); assert.ok(els.lsAddSheet, "v277 sheet opens");
run("lsAddClose(); _lsAddPut('f')"); assert.deepStrictEqual(J(run("_lsPE.a")).sort(), ["b", "f"], "new person in the freed slot");
assert.ok(run("_lsAddListsHtml(__s)").indexOf("lsAddPick('b')") < 0, "the sheet lists people not in the draft"); run("_lsPEClose()");
asked.length = 0; run("_lsPE = null");

// 10. tournament game: the menu item and a name tap open the v281 stand-in sheet, the draw is untouched
var ids = ["a", "b", "c", "d", "e", "f", "g", "h"];
var Tn = run("tourNew(" + JSON.stringify(ids) + ", function () { return 0.3; })"), g0 = Tn.games[0];
var onA = g0.a.map(function (i) { return Tn.ids[i]; }), onB = g0.b.map(function (i) { return Tn.ids[i]; });
setup(L({ a: onA, b: onB, sa: 4, sb: 3, tour: { sid: "S1", gi: 0, lab: g0.lab, subs: [] } }), S({ players: ids, tourney: Tn }));
run("lsPlayersOpen('" + onA[0] + "')");
assert.ok(els.lsChgSheet && /lsChgScope/.test(els.lsChgSheet.innerHTML), "tournament: stand-in sheet with scope"); assert.strictEqual(run("liveMode"), "count"); assert.strictEqual(run("_lsPE"), null);
run("lsChangeClose(); liveMode = 'menu'"); assert.ok(/onclick="lsPlayersOpen\(\)"/.test(run("_lsCountHtml()")), "menu item present in a tournament game");
run("lsPlayersOpen()"); assert.ok(els.lsChgSheet, "menu item opens the stand-in sheet"); run("lsChangeClose()");

// 11. one scorer: the editor is only reachable on the counting screen (the watch screen has no buttons); strings; no native dialogs
assert.ok(!/ls-chip pick|lsPlayersOpen/.test(run("_lsWatchHtml({a:['a','b'],b:['c','d'],sa:1,sb:2,type:'md',theme:0})")), "watchers cannot edit");
assert.ok(!/\b(confirm|alert|prompt)\(/.test(ls.slice(ls.indexOf("v286: Players editor"), ls.indexOf("function _lsSettingsHtml") > ls.indexOf("v286: Players editor") ? ls.indexOf("function _lsSettingsHtml") : ls.indexOf("/* ---------- Actions"))), "no native dialogs");
var i18n = fs.readFileSync("js/i18n.js", "utf8"), ic = { console: console, localStorage: { getItem: function () { return null; }, setItem: function () {} } }; ic.window = ic; vm.createContext(ic);
vm.runInContext(i18n + "\n;this.__tr = translations;", ic); var en = ic.__tr.en, la = ic.__tr.la;
["lsPlayers", "lsPeScore", "lsPeHint", "lsPeDiscard", "lsPlayersUpdated"].forEach(function (k) {
  assert.ok(en[k] && la[k] && en[k] !== la[k], k + " in EN and LA"); assert.ok(!/ເກມ|ເຊດຊັນ|ເຊສຊັ່ນ/.test(la[k]), k + " LA no banned word"); assert.ok(!/\bgames?\b/i.test(en[k]), k + " EN no game word");
});
assert.strictEqual(en.lsPlayers, "Players"); assert.strictEqual(en.lsPlayersUpdated, "Players updated"); assert.strictEqual(en.done, "Done"); assert.strictEqual(en.lsSwap, "Swap sides");
var vApp = /APP_VERSION = "(v\d+)"/.exec(fs.readFileSync("js/app.js", "utf8")), vSw = /godsmash-(v\d+)/.exec(fs.readFileSync("sw.js", "utf8"));
assert.ok(vApp && vSw && vApp[1] === vSw[1], "app and service worker bumped together");
console.log("live-players-v286 ok");
