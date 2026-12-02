/* Run: node tests/live-setup-v277.test.js — v277: Live score setup (one-screen layout, tap a slot to pick the team, swap teams, scroll kept),
   Swap sides kept for the session, and "Add player" from the live score (lists, join session, guest, tournament block, rules). */
var fs = require("fs"), vm = require("vm"), assert = require("assert");
var store = {}, toasts = [], writes = [], guests = [], canEdit = true, canConfig = true, tourRunning = false;
var body = { scrollTop: 0 };
var el = { innerHTML: "", offsetWidth: 1, classList: { add: function () {}, remove: function () {} }, querySelector: function (q) { return q === ".ls-body" ? body : null; } };
var sheet = null;
var users = [{ id: "a", displayName: "Ann" }, { id: "b", displayName: "Bob" }, { id: "c", displayName: "Cat" }, { id: "d", displayName: "Dan" }, { id: "e", displayName: "Eve" }, { id: "f", displayName: "Fay" }];
var ctx = { console: console, Math: Math, JSON: JSON, Date: Date, isFinite: isFinite, Object: Object, Array: Array, String: String, Number: Number, parseInt: parseInt, Promise: Promise,
  t: function (k) { return k; }, showToast: function (m) { toasts.push(m); }, icon: function (n) { return "[" + n + "]"; }, serveShuttleHtml: function () { return ""; }, jsq: String, avatarHtml: function () { return ""; },
  personHtml: function (u) { return "<i>" + u + "</i>"; }, dateBlockHtml: function () { return ""; }, fmtDate: function (d) { return d; }, escapeHtml: String,
  getUserName: function (u) { return u; }, plainUserName: function (u) { return u ? u.displayName : "?"; }, findUser: function (id) { return users.filter(function (u) { return u.id === id; })[0] || null; },
  byNameAZ: function (l) { return l.slice().sort(); }, maxPoints: function () { return 30; },
  currentUser: { uid: "host" }, currentGroupId: "g1", lastSessions: [], currentPage: "home",
  canEditSessionDetails: function () { return canEdit; }, can: function (k) { return k === "editConfig" && canConfig; }, tourOf: function (s) { return s.tourney || null; }, tourComplete: function () { return !tourRunning; },
  sessionPlayersGate: function (s, np, go) { go(np, null); }, sessionWriteEx: function (d) { return d; }, sessionAfterPlayers: function () {},
  dbUpdateSession: function (id, d) { writes.push({ id: id, d: d }); return Promise.resolve(); },
  dbAddManualPlayer: function (d) { guests.push(d); return Promise.resolve({ id: "guest1" }); }, rebuildGroupCache: function () {},
  DB_CACHE: { users: users, allUsers: users },
  fsdb: { collection: function () { return { doc: function () { return { set: function () { return { then: function () { return { catch: function () {} }; } }; }, update: function () { return { catch: function () {} }; }, delete: function () { return { catch: function () {} }; }, onSnapshot: function () { return function () {}; } }; } }; } },
  document: { getElementById: function (id) { return id === "liveScreen" ? el : id === "lsAddSheet" ? sheet : id === "lsGuestName" ? { value: ctx.__guest, focus: function () {} } : null; },
    createElement: function () { return { set innerHTML(v) { this._h = v; }, get innerHTML() { return this._h; }, parentNode: null }; },
    body: { classList: { add: function () {}, remove: function () {}, contains: function () { return false; } }, appendChild: function (e) { sheet = e; e.parentNode = { removeChild: function () { sheet = null; } }; } }, addEventListener: function () {}, hidden: false },
  navigator: {}, localStorage: { getItem: function (k) { return k in store ? store[k] : null; }, setItem: function (k, v) { store[k] = String(v); }, removeItem: function (k) { delete store[k]; } },
  setTimeout: function () { return 1; }, clearTimeout: function () {}, setInterval: function () { return 1; }, clearInterval: function () {}, addEventListener: function () {} };
ctx.btoa = function (x) { return Buffer.from(x, "binary").toString("base64"); }; ctx.Uint8Array = Uint8Array; ctx.DataView = DataView;
ctx.window = ctx; vm.createContext(ctx);
vm.runInContext(fs.readFileSync("js/livescore.js", "utf8"), ctx, { filename: "js/livescore.js" });
var run = function (c) { return vm.runInContext(c, ctx); };
var flush = function () { return new Promise(function (r) { setTimeout(r, 0); }); };
var realSet = setTimeout;
ctx.setTimeout = realSet;
function S(o) { return Object.assign({ id: "S1", date: "2026-12-02", courtName: "Court 1", players: ["a", "b", "c", "d", "e"], createdBy: "host" }, o || {}); }
function setup(live, sess) {
  ctx.__l = live; ctx.__s = sess || S(); run("lastSessions = [__s]; live = __l; liveMode = 'setup'; _lsTarget = null; _lsDrawn = '';");
}
function L(o) { return Object.assign({ sid: "S1", type: "md", a: [], b: [], sa: 0, sb: 0, serve: "A", hist: [], over: null, startedAt: 1, saved: 0, bo: 1, sw: { A: 0, B: 0 }, gl: [] }, o || {}); }
function J(x) { return JSON.parse(JSON.stringify(x)); }

// 1. layout order: options row, one-line game card, teams, pool, rules last
setup(L());
var h = run("_lsSetupHtml()");
var at = function (s) { var i = h.indexOf(s); assert.ok(i >= 0, "missing " + s); return i; };
assert.ok(at('class="ls-opts"') < at('ls-current sm') && at('ls-current sm') < at('class="ls-teams"') && at('class="ls-teams"') < at('ls-poolcard') && at('ls-poolcard') < at('ls-rules'), "order");
assert.strictEqual((h.match(/class="ls-opts"/g) || []).length, 1, "type + format share one row");
assert.ok(h.indexOf("lsType('md')") > 0 && h.indexOf("lsBo(3)") > 0, "both selectors present");
assert.ok(h.indexOf('class="card"><div class="card-title">[medal] lsFormat') < 0, "no separate format card");
assert.ok(/ls-teams-swap[^>]*onclick="lsSwapTeams\(\)"/.test(h), "swap teams button");
assert.ok(h.indexOf("lsTeam</b> A".replace("</b> A", "")) >= 0 && h.indexOf("ls-teams-swap") > h.indexOf("ls-team-box") && h.indexOf("ls-teams-swap") < h.lastIndexOf("ls-team-box"), "swap sits between A and B");

// 2. empty slots are buttons, default target = A then B, tap Team B -> next pool tap fills B
assert.strictEqual((h.match(/class="ls-chip ghost ls-slot/g) || []).length, 4, "4 empty slot buttons");
assert.ok(/onclick="lsTarget\('B'\)"/.test(h), "slot B is a button");
assert.strictEqual(run("_lsTargetSide()"), "A", "default target A");
run("lsAdd('a')"); assert.strictEqual(run("_lsTargetSide()"), "A");
run("lsAdd('b')"); assert.strictEqual(run("_lsTargetSide()"), "B", "A full -> B");
setup(L());
run("lsTarget('B')");
assert.strictEqual(run("_lsTargetSide()"), "B", "tapped B");
assert.ok(/ls-team-box target/.test(run("_lsSetupHtml()")) && run("_lsSetupHtml()").indexOf("ls-slot on") > 0, "target highlighted");
run("lsAdd('c')");
assert.deepStrictEqual(J(run("[live.a, live.b]")), [[], ["c"]], "pool tap fills the tapped team");
run("lsAdd('d')"); assert.deepStrictEqual(J(run("live.b")), ["c", "d"]);
assert.strictEqual(run("_lsTargetSide()"), "A", "B full -> back to A");
run("lsAdd('e')"); assert.deepStrictEqual(J(run("live.a")), ["e"]);
// singles size 1
setup(L({ type: "singles" })); run("lsAdd('a'); lsAdd('b')"); assert.deepStrictEqual(J(run("[live.a, live.b]")), [["a"], ["b"]]); assert.strictEqual(run("_lsTargetSide()"), null);

// 3. swap teams, also partial
setup(L({ a: ["a", "b"], b: ["c"] }));
run("lsSwapTeams()"); assert.deepStrictEqual(J(run("[live.a, live.b]")), [["c"], ["a", "b"]]);
setup(L({ a: ["a"], b: [] })); run("lsSwapTeams()"); assert.deepStrictEqual(J(run("[live.a, live.b]")), [[], ["a"]], "partial teams swap");
assert.notStrictEqual(store["godsmash_live_v1"], undefined, "saved");

// 4. scroll position kept while the setup screen is redrawn
setup(L()); run("lsRender()"); body.scrollTop = 240; run("lsAdd('a')");
assert.strictEqual(body.scrollTop, 240, "scrollTop restored after a tap");
run("_lsDrawn = 'pick'"); body.scrollTop = 99; run("lsRender()");
assert.strictEqual(body.scrollTop, 99, "not carried over from another screen (the old value is left alone, not copied)");

// 5. Add player: hidden without permission, visible with it, ghost chip is a button
setup(L()); canEdit = true;
h = run("_lsSetupHtml()"); assert.ok(h.indexOf("lsAddOpen()") > 0, "add button for session editors");
canEdit = false; h = run("_lsSetupHtml()"); assert.ok(h.indexOf("lsAddOpen()") < 0, "hidden without permission");
run("lsAddOpen()"); assert.strictEqual(sheet, null, "sheet does not open without permission");
canEdit = true;
// the New guest section needs editConfig (as in Settings); session editors without it keep the two lists
run("lsAddOpen()"); assert.ok(sheet.innerHTML.indexOf("lsAddGuest()") > 0, "guest section with editConfig");
canConfig = false; run("lsAddOpen()"); assert.ok(sheet.innerHTML.indexOf("lsAddGuest()") < 0 && sheet.innerHTML.indexOf("lsGuestName") < 0, "no guest section without editConfig");
assert.ok(sheet.innerHTML.indexOf("lsAddListsPlaceholder") < 0 && sheet.innerHTML.indexOf("lsAddSearch") > 0, "search stays");
run("lsAddGuest()"); assert.strictEqual(guests.length, 0, "guest creation refused without editConfig");
canConfig = true; run("lsAddClose()");
assert.ok(!/<span class="ls-chip ghost/.test(run("_lsSetupHtml()")), "ghost chip is no dead span");

// 6. lists: in session (not on court) and group members (not in session), search
var Ls = J(run("lsAddLists(lastSessions[0], ['a','b'], DB_CACHE.users, '')"));
assert.deepStrictEqual(Ls.inSession, ["c", "d", "e"]); assert.deepStrictEqual(Ls.group, ["f"]);
assert.deepStrictEqual(J(run("lsAddLists(lastSessions[0], [], DB_CACHE.users, 'fa')")), { inSession: [], group: ["f"] });

// 7. one tap on a group member: joins the session (write) and fills the target slot
setup(L({ a: ["a"] })); writes.length = 0; toasts.length = 0;
run("lsAddOpen()"); assert.ok(sheet && /lsAddGuest|lsAddInSession/.test(sheet.innerHTML) && /lsAddSearch/.test(sheet.innerHTML), "sheet opens with search");
run("lsAddPick('f')");
flush().then(function () {
  assert.deepStrictEqual(writes.map(function (w) { return w.d.players; })[0], ["a", "b", "c", "d", "e", "f"], "session players += f");
  assert.deepStrictEqual(J(run("live.a")), ["a", "f"], "placed in the target slot");
  assert.strictEqual(sheet, null, "sheet closed");
  // a session player already in: no write
  writes.length = 0; run("lsAddPick('e')");
  assert.strictEqual(writes.length, 0); assert.deepStrictEqual(J(run("live.b")), ["e"]);
  // 8. guest
  setup(L(), S()); guests.length = 0; writes.length = 0; ctx.__guest = "  Zed  ";
  run("lsAddGuest()");
  return flush();
}).then(function () {
  assert.strictEqual(guests.length, 1); assert.strictEqual(guests[0].displayName, "Zed"); assert.strictEqual(guests[0].phone, null);
  assert.ok(writes[0].d.players.indexOf("guest1") >= 0, "guest in the session"); assert.deepStrictEqual(J(run("live.a")), ["guest1"]);
  // duplicate name
  guests.length = 0; ctx.__guest = "ann"; toasts.length = 0; run("lsAddGuest()");
  assert.strictEqual(guests.length, 0); assert.deepStrictEqual(toasts, ["playerExists"]);
  ctx.__guest = "  "; run("lsAddGuest()"); assert.strictEqual(guests.length, 0);
  // 9. running tournament: nothing written, clear message
  tourRunning = true; writes.length = 0; toasts.length = 0; guests.length = 0;
  setup(L(), S({ tourney: { v: 1 } })); run("lsAddPick('f')"); ctx.__guest = "Yan"; run("lsAddGuest()");
  return flush();
}).then(function () {
  assert.strictEqual(writes.length, 0, "tournament untouched"); assert.strictEqual(guests.length, 0, "no guest created either");
  assert.deepStrictEqual(toasts, ["lsAddTourBlock", "lsAddTourBlock"]); assert.deepStrictEqual(J(run("live.a")), []);
  tourRunning = false;

  // 10. firestore.rules is NOT changed by v277 (owner decision): same as the v276 text; session editors already update session.players through the existing session rule
  var rules = fs.readFileSync("firestore.rules", "utf8");
  assert.ok(rules.indexOf("v277") < 0, "no v277 rules branch");
  var users = rules.slice(rules.indexOf("match /users/{uid}"), rules.indexOf("allow delete", rules.indexOf("match /users/{uid}")));
  assert.ok(/canIn\('editConfig', request\.resource\.data\.get\('groupId', ''\)\)/.test(users) && users.indexOf("hasOnly(['displayName'") < 0, "manual player create still needs editConfig only");
  var ses = rules.slice(rules.indexOf("match /sessions/{sessionId}"), rules.indexOf("allow delete", rules.indexOf("match /sessions/{sessionId}")));
  assert.ok(/isCreator\(\)/.test(ses) && /canIn\('editSession', gidOf\(resource\.data\)\)/.test(ses), "creator or editSession may update session players");

  // 11. strings in EN and LA, no native dialogs
  var i18n = fs.readFileSync("js/i18n.js", "utf8"), keys = ["lsTypeShort_md", "lsTypeShort_wd", "lsTypeShort_xd", "lsTypeShort_singles", "lsTabBo3Short", "lsGameType", "lsSlotPick", "lsSwapTeams", "lsAddPlayerBtn", "lsAddSearch", "lsAddInSession", "lsAddGroup", "lsAddGuest", "lsAddDo", "lsAddNone", "lsAddTourBlock"];
  keys.forEach(function (k) { assert.strictEqual((i18n.match(new RegExp("^    " + k + ":", "gm")) || []).length, 2, k + " in EN and LA"); });
  var src = fs.readFileSync("js/livescore.js", "utf8");
  assert.ok(!/[^.\w](confirm|prompt|alert)\(/.test(src.replace(/askConfirm\(/g, "")), "no native dialogs");
  console.log("live-setup-v277 OK");
}).catch(function (e) { console.error(e); process.exit(1); });
