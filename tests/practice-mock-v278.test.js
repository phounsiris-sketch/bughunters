/* Run: node tests/practice-mock-v278.test.js — v278: practice live score opens setup with 6 mock players, prefilled teams, no add player. */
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
ctx.t = function (k) { return k === "lsMockPlayer" ? "Player {n}" : k; };
ctx.askYes = function (m, fn) { ctx.__asked = m; };
vm.runInContext(fs.readFileSync("js/livescore.js", "utf8"), ctx, { filename: "js/livescore.js" });
assert.strictEqual(run('lsMockName("__p3__")'), "Player 3");
assert.strictEqual(run('lsMockName("__p7__")'), null);
assert.strictEqual(run('lsMockName("abc")'), null);
run('lsTry()');
assert.strictEqual(run('liveMode'), "setup");
assert.deepStrictEqual(JSON.parse(run('JSON.stringify([live.a, live.b, live.test])')), [["__p1__", "__p2__"], ["__p3__", "__p4__"], true]);
assert.ok(run('_lsReady(live)'));
var h = run('_lsSetupHtml()');
assert.ok(h.indexOf("lsAddOpen") < 0, "no add player in practice");
assert.ok(h.indexOf("lsAdd('__p5__')") > 0 && h.indexOf("lsAdd('__p6__')") > 0, "5 and 6 in pool");
assert.ok(h.indexOf("lsExit()") > 0 && h.indexOf("lsChangeGame") < 0);
run('lsAdd("__p5__")'); run('lsRemove("A","__p1__")'); run('lsAdd("__p5__")');
run('lsSwapTeams()');
assert.strictEqual(run('live.a.length'), 2);
run('lsType("singles")');
assert.deepStrictEqual(JSON.parse(run('JSON.stringify([live.a, live.b])')), [["__p1__"], ["__p2__"]]);
run('lsStart()');
assert.strictEqual(run('liveMode'), "count");
run('lsRender()');
run('lsExit()'); assert.strictEqual(ctx.__asked, "lsExitTestConfirm");
console.log("practice-mock-v278 OK");
var css = fs.readFileSync("css/styles.css", "utf8");
assert.ok(!/\.ls-slots \.ls-chip > span \{/.test(css), "slot rule must not hit the avatar frame span");
assert.ok(/\.ls-slots \.ls-chip > span:not\(\.avf\)/.test(css));
assert.ok(/\.ls-chip \.avf[^{]*\{[^}]*aspect-ratio: 1[^}]*border-radius: 50%/.test(css), "avatar frame stays a circle");
console.log("avatar circle css OK");
