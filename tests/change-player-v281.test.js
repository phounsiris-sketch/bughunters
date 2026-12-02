/* Run: node tests/change-player-v281.test.js — v281: Change player on the live score (every game, score kept, Undo), trade at 0-0,
   tournament scope (stand-in rules kept), no destructive "Change teams", one wording, saved match keeps the final lineup + changes. */
var fs = require("fs"), vm = require("vm"), assert = require("assert");
var store = {}, toasts = [], els = {}, timers = [], canEdit = true, shared = 0;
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
  byNameAZ: function (l) { return l.slice().sort(); }, maxPoints: function () { return 30; }, askYes: function () { throw new Error("no confirm allowed"); }, askConfirm: function () { throw new Error("no confirm allowed"); },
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
var sheetH = function () { return els.lsChgSheet ? els.lsChgSheet.innerHTML : ""; };

// 1. rank: fewest matches first, then A-Z (pure)
assert.deepStrictEqual(J(run("lsChangeRank(['e','d','f','a'], ['a'], {d:2,e:1,f:1})")), ["e", "f", "d"], "fewest first, A-Z on a tie, on-court left out");

// 2. count screen: each chip on court is a button with a pen hint; watch screen and game over: no buttons
setup(L());
var h = run("_lsCountHtml()");
assert.strictEqual((h.match(/class="ls-chip pick"/g) || []).length, 4, "4 player buttons");
assert.ok(/onclick="lsChangeOpen\('a'\)"/.test(h) && /ls-chip-ed">\[pen\]/.test(h), "button opens the sheet for that player, with a pen hint");
assert.ok(/onclick="lsChangeOpen\(\)"/.test(h) === false, "menu closed: no menu item");
run("liveMode = 'menu'"); assert.ok(/onclick="lsChangeOpen\(\)"[\s\S]*lsChgTitle/.test(run("_lsCountHtml()")), "menu item Change player");
run("liveMode = 'count'");
assert.ok(!/ls-chip pick/.test(run("live.over = 'A'; _lsCountHtml()")), "no change buttons once the game is over"); run("live.over = null");
var wh = run("_lsWatchHtml({a:['a','b'],b:['c','d'],sa:1,sb:2,type:'md',theme:0})");
assert.ok(!/ls-chip pick/.test(wh), "the watch screen has no change buttons");

// 3. sheet: preselected out, best pick first, add row, one tap swaps with no confirm, score kept, Undo
setup(L(), S({ players: ["a", "b", "c", "d", "e", "f"] }));
ctx.__matches = [{ teamA: ["a", "b"], teamB: ["c", "d"] }, { teamA: ["a", "e"], teamB: ["c", "d"] }];
run("lsChangeOpen('b')");
var sh = sheetH();
assert.ok(/ls-chg-chip on"[^>]*onclick="lsChangeOut\('b'\)"/.test(sh), "tapped player preselected");
assert.ok(sh.indexOf("lsChangeIn('f')") > 0 && sh.indexOf("lsChangeIn('f')") < sh.indexOf("lsChangeIn('e')") && /ls-chg-in best"[^>]*lsChangeIn\('f'\)/.test(sh), "f (0 matches) is the best pick, at the top");
assert.ok(sh.indexOf("lsChangeIn('a')") < 0 && sh.indexOf("lsChangeIn('c')") < 0, "only people not on court");
assert.ok(/lsChangeAdd\(\)/.test(sh) && sh.indexOf("lsChangeAdd()") > sh.lastIndexOf("lsChangeIn("), "Add player is the last row");
assert.ok(!/lsChgScope/.test(sh), "no scope row outside a tournament");
var before = J(run("live"));
run("lsChangeIn('f')");
var l = J(run("live"));
assert.deepStrictEqual(l.a, ["a", "f"]); assert.deepStrictEqual(l.b, ["c", "d"]);
["sa", "sb", "serve", "hist", "sw", "gl", "bo", "saved"].forEach(function (k) { assert.deepStrictEqual(l[k], before[k], k + " kept"); });
assert.ok(!els.lsChgSheet, "sheet closed"); assert.strictEqual(JSON.parse(store.godsmash_live_v1).a[1], "f", "saved on the phone");
assert.ok(els.lsChgToast && els.lsChgToast._cls.show && els.lsChgToast.innerHTML.indexOf("lsChangeUndo()") > 0, "toast with Undo");
assert.strictEqual(l.changes.length, 1); assert.strictEqual(l.changes[0].out, "b"); assert.strictEqual(l.changes[0].in, "f"); assert.strictEqual(l.changes[0].sa, 7);
timers.splice(0).forEach(function (f) { f(); });   // the share write (250 ms) and the 6 s toast timer
assert.ok(shared > 0, "shared for the watch screen");
assert.ok(!els.lsChgToast._cls.show, "toast leaves after the timer");
run("live.a = ['a','b']; live.changes = []; lsChangeOpen('b')"); run("lsChangeIn('e')"); assert.deepStrictEqual(J(run("live.a")), ["a", "e"]);
run("lsChangeUndo()");
assert.deepStrictEqual(J(run("live.a")), ["a", "b"], "Undo restores the lineup"); assert.strictEqual(run("live.sa"), 7, "score still kept"); assert.strictEqual(run("live.changes.length"), 0);
run("lsChangeUndo()"); assert.deepStrictEqual(J(run("live.a")), ["a", "b"], "a second Undo does nothing");
assert.ok(run("_lsChangeDo('b', 'a', false)") === false && run("_lsChangeDo('b', 'c', false)") === false, "cannot bring in someone already on court");

// 4. trade only at 0-0, outside tournaments
assert.ok(!/lsChangeTrade/.test((function () { run("lsChangeOpen('a')"); return sheetH(); })()), "7-5: no trade option");
run("lsChangeClose(); live.sa = 0; live.sb = 0; live.hist = []; lsChangeOpen('a')");
sh = sheetH();
assert.ok(/lsChangeTrade\('c'\)/.test(sh) && /lsChangeTrade\('d'\)/.test(sh) && !/lsChangeTrade\('b'\)/.test(sh), "at 0-0: the other team's players");
run("lsChangeTrade('c')");
assert.deepStrictEqual(J(run("live.a")), ["c", "b"]); assert.deepStrictEqual(J(run("live.b")), ["a", "d"]);
run("lsChangeUndo()"); assert.deepStrictEqual(J(run("live.a")), ["a", "b"]); assert.deepStrictEqual(J(run("live.b")), ["c", "d"]);
run("live.sa = 1; lsChangeOpen('a')"); assert.ok(!/lsChangeTrade/.test(sheetH()), "after the first point: hidden"); run("lsChangeClose(); live.sa = 0");
// singles
setup(L({ type: "singles", a: ["a"], b: ["c"], sa: 0, sb: 0 }));
run("lsChangeOpen('a')"); assert.ok(/lsChangeIn\('b'\)/.test(sheetH()) && !/lsChangeIn\('c'\)/.test(sheetH()), "singles: 2 on court"); run("lsChangeIn('b')"); assert.deepStrictEqual(J(run("live.a")), ["b"]);

// 5. add player row: new person goes in for the tapped player (v277 sheet)
setup(L(), S()); canEdit = true;
run("lsChangeOpen('a'); lsChangeAdd()");
assert.ok(els.lsAddSheet && !els.lsChgSheet, "the v277 add sheet opens");
run("lsAddClose(); _lsAddPut('f')"); assert.deepStrictEqual(J(run("live.a")), ["f", "b"], "new person in for a");
canEdit = false; setup(L(), S()); run("lsChangeOpen('a')"); assert.ok(!/lsChangeAdd/.test(sheetH()), "no Add row without the right to edit the session"); canEdit = true;
run("lsAddOpen()"); run("lsAddClose()"); assert.strictEqual(run("_lsAddFor"), null, "Add player in setup still puts the player in a team");

// 6. no Change teams in Settings, no native dialogs, wording
var ls = fs.readFileSync("js/livescore.js", "utf8"), tn = fs.readFileSync("js/tournament.js", "utf8"), i18n = fs.readFileSync("js/i18n.js", "utf8");
assert.ok(!/lsEditTeams|lsChangeTeams/.test(ls) && !/lsChangeTeams/.test(i18n), "Change teams is gone");
assert.ok(!/\b(confirm|alert|prompt)\(/.test(ls.slice(ls.indexOf("v281: Change player"), ls.indexOf("v277: add a player"))), "no native dialogs in the new code");
var en = {}, la = {};
var ic = { console: console, localStorage: { getItem: function () { return null; }, setItem: function () {} } }; ic.window = ic; vm.createContext(ic);
vm.runInContext(i18n + "\n;this.__tr = translations;", ic); en = ic.__tr.en; la = ic.__tr.la;
["lsChgTitle", "lsChgAria", "lsChgOut", "lsChgIn", "lsChgPick", "lsChgBest", "lsChgPlayed", "lsChgScope", "lsChgOne", "lsChgAllLeft", "lsChgTrade", "lsChgNoFree", "lsChgWalkover", "lsChgDone", "lsChgTraded", "lsChgBack"].forEach(function (k) {
  assert.ok(en[k] && la[k], k + " in EN and LA"); assert.ok(!/ເກມ|ເຊດຊັນ|ເຊສຊັ່ນ/.test(la[k]), k + " LA has no banned word");
  assert.ok(!/\bgames?\b/i.test(en[k].replace(/\{\w+\}/g, "")), k + " EN has no game word");
});
assert.strictEqual(en.lsChgTitle, "Change player"); assert.strictEqual(en.tourSubBtn, "Change player"); assert.strictEqual(en.lsSwap, "Swap sides"); assert.strictEqual(en.lsSwapTeams, "Swap sides");
assert.ok(!/Replace a player|Replace player|Swap teams|Change teams/.test(Object.keys(en).map(function (k) { return k.indexOf("bill") === 0 ? "" : en[k]; }).join("|")), "EN: only Swap sides and Change player");

// 7. saved match: final lineup + changes (the matches rules accept extra fields: create has no field list)
var rules = fs.readFileSync("firestore.rules", "utf8");
assert.ok(/match \/matches\/\{id\}[\s\S]*?allow create: if request\.resource\.data\.get\('groupId', ''\) != ''[^\n]*\n[^\n]*createdBy == request\.auth\.uid\n[^\n]*confirmed', false\) == false;/.test(rules) && !/matches\/\{id\}[\s\S]{0,400}hasOnly\(\['games'/.test(rules), "matches create allows other fields");
var added = null, addedId = "";
var syncOk = { then: function (f) { var r = f(true); return { then: syncOk.then, catch: function () { return syncOk; } }; }, catch: function () { return syncOk; } };   // a promise that is already done
ctx.fsdb = { collection: function (c) { return { doc: function (id) { return { set: function (d) { if (c === "matches") { added = d; addedId = id; } return syncOk; }, update: function () { return { catch: function () {} }; }, delete: function () { return { catch: function () {} }; } }; } }; } };   // v283: a match is written with a fixed id (no add), no runTransaction here = plain set
ctx._permError = String;
ctx.withGroup = function (d) { return d; }; ctx.scoreProblem = function () { return null; }; ctx.showSessionDetail = function () {};
setup(L({ sa: 21, sb: 15, over: "A", bo: 1, sw: { A: 0, B: 0 }, gl: [], changes: [{ out: "b", in: "f", at: 1, sa: 3, sb: 2 }], a: ["a", "f"] }));
run("lsSaveGame(false)");
assert.deepStrictEqual(J(added.teamA), ["a", "f"], "the saved match uses the final lineup"); assert.strictEqual(added.changes[0].in, "f", "changes kept on the match");
added = null; setup(L({ sa: 21, sb: 15, over: "A", bo: 1, sw: { A: 0, B: 0 }, gl: [] })); run("lsSaveGame(false)");
assert.ok(added && !("changes" in added), "no changes field when nobody changed");

// 8. tournament: the stand-in rules stay (live.tour.subs, scope, walkover), same sheet
var ids = ["a", "b", "c", "d", "e", "f", "g", "h"];
var Tn = run("tourNew(" + JSON.stringify(ids) + ", function () { return 0.3; })");
var g0 = Tn.games[0];
var onA = g0.a.map(function (i) { return Tn.ids[i]; }), onB = g0.b.map(function (i) { return Tn.ids[i]; }), off = Tn.ids.filter(function (u) { return onA.concat(onB).indexOf(u) < 0; });
var sess = S({ players: ids, tourney: Tn });
setup(L({ a: onA, b: onB, sa: 4, sb: 3, tour: { sid: "S1", gi: 0, lab: g0.lab, subs: [] } }), sess);
run("lsChangeOpen('" + onA[0] + "')");
sh = sheetH();
assert.ok(/lsChgScope/.test(sh) && /lsChangeScope\(false\)/.test(sh) && /ls-chg-chip on"[^>]*lsChangeScope\(false\)/.test(sh), "scope row, default this match only");
assert.ok(!/lsChangeAdd/.test(sh) && !/lsChangeTrade/.test(sh), "no add and no trade in a tournament");
off.forEach(function (u) { assert.ok(sh.indexOf("lsChangeIn('" + u + "')") > 0, u + " is eligible"); });
var best = vm.runInContext("tourLiveCands('" + onA[0] + "')", ctx).best;
assert.ok(new RegExp("ls-chg-in best\"[^>]*lsChangeIn\\('" + best + "'\\)").test(sh), "best pick = tourAutoPick");
run("lsChangeIn('" + off[0] + "')");
var lt = J(run("live"));
assert.ok(lt.a.indexOf(off[0]) >= 0 && lt.a.indexOf(onA[0]) < 0 && lt.sa === 4 && lt.sb === 3, "stand-in on court, score kept");
assert.deepStrictEqual(lt.tour.subs.map(function (x) { return [x.from, x.to, x.all]; }), [[onA[0], off[0], false]], "recorded as a this-match stand-in");
assert.ok(!(Tn.hurt || []).length && !(g0.subs || []).length, "the tournament itself is only written at save");
run("lsChangeUndo()"); assert.deepStrictEqual(J(run("live.tour.subs")), [], "Undo drops the stand-in"); assert.deepStrictEqual(J(run("live.a")), onA);
run("lsChangeOpen('" + onA[0] + "'); lsChangeScope(true)"); assert.ok(/ls-chg-chip on"[^>]*lsChangeScope\(true\)/.test(sheetH()));
run("lsChangeIn('" + off[1] + "')"); assert.strictEqual(run("live.tour.subs[0].all"), true, "all matches left"); assert.strictEqual(run("live.tour.subs[0].why"), "injury");
// the stand-in is accepted at save by tourLiveApply (rules unchanged)
var Tc = J(Tn), live2 = J(run("live"));
assert.ok(vm.runInContext("tourLiveApply", ctx)(Tc, live2.tour, 21, 15, live2.a, live2.b, function (i) { return Tc.ids[i]; }), "tourLiveApply takes the lineup");
assert.ok((Tc.hurt || []).length === 1 && Tc.games[0].subs.length === 1, "scope all: out for the matches left");
// nobody free: walkover path
var tcands = run("tourLiveCands");
assert.ok(typeof tcands === "function" && /tourLiveSub\(\)/.test(ls) && /lsChangeWalkover/.test(ls), "walkover fallback keeps the old sheet");
assert.ok(/function tourRankEligible/.test(tn) && /function tourAutoPick[\s\S]{0,200}tourRankEligible/.test(tn), "tourAutoPick shares the ranking");
console.log("change-player-v281 ok");
