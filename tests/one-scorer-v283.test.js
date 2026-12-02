/* Run: node tests/one-scorer-v283.test.js — v283: one scorer per SESSION (liveGames/s_{sid}), take over, losing scorer watches, no double-saved games,
   readers handle both board kinds, the rules only ADD (old uid board rule untouched). */
var fs = require("fs"), vm = require("vm"), assert = require("assert"), cp = require("child_process");
var store = {}, toasts = [], els = {}, timers = [], asks = [], db = {}, listeners = {}, writes = [], deletes = [];
function mkEl() { var e = { id: "", className: "", _h: "", parentNode: null, set innerHTML(v) { this._h = v; }, get innerHTML() { return this._h; }, classList: { add: function () {}, remove: function () {} } }; return e; }
var liveEl = { innerHTML: "", classList: { add: function () {}, remove: function () {} } };
var NOW = 1000000000000;
function snapOf(id) { var v = db[id]; return { exists: v !== undefined, id: id, metadata: { fromCache: false }, data: function () { return JSON.parse(JSON.stringify(v)); }, ref: { delete: function () { delete db[id]; return Promise.resolve(); } } }; }
function notify(id) { (listeners[id] || []).forEach(function (f) { f(snapOf(id)); }); }
function docRef(c, id) {
  var key = c === "liveGames" ? id : c + "/" + id;
  return { _key: key, _c: c, _id: id,
    get: function () { return Promise.resolve(snapOf(key)); },
    set: function (d) { writes.push({ c: c, id: id, d: d }); db[key] = JSON.parse(JSON.stringify(d)); notify(key); return Promise.resolve(); },
    update: function (d) { writes.push({ c: c, id: id, d: d, upd: true }); if (db[key]) db[key] = Object.assign(db[key], JSON.parse(JSON.stringify(d))); return { catch: function () {} }; },
    delete: function () { deletes.push(key); delete db[key]; return Promise.resolve(); },
    onSnapshot: function (ok) { (listeners[key] = listeners[key] || []).push(ok); return function () { listeners[key] = (listeners[key] || []).filter(function (f) { return f !== ok; }); }; } };
}
var ME = "devME";
store.godsmash_dev = ME;
var users = { u1: "Ann", u2: "Bob", u3: "Cat", u4: "Dan", host: "Host" };
var ctx = { console: console, Math: Math, JSON: JSON, Date: Date, isFinite: isFinite, Object: Object, Array: Array, String: String, Number: Number, parseInt: parseInt, Promise: Promise,
  t: function (k) { return k; }, showToast: function (m) { toasts.push(m); }, icon: function (n) { return "[" + n + "]"; }, serveShuttleHtml: function () { return ""; }, jsq: String, avatarHtml: function () { return ""; },
  personHtml: function (u) { return u; }, escapeHtml: String, getUserName: function (u) { return users[u] || u; }, plainUserName: function (u) { return u ? u.n : "?"; },
  findUser: function (id) { return { n: users[id] || id }; }, byNameAZ: function (l) { return l.slice().sort(); }, maxPoints: function () { return 30; },
  askYes: function () { throw new Error("no native-style confirm"); }, askConfirm: function (o, f) { asks.push({ o: o, f: f }); },
  currentUser: { uid: "host" }, currentGroupId: "g1", lastSessions: [], currentPage: "other", can: function () { return false; },
  withGroup: function (d) { return Object.assign({ groupId: "g1" }, d); }, scoreProblem: function () { return null; }, showSessionDetail: function () {}, _permError: String,
  groupScoped: function (c) { return c; }, sessionStep: function () { return 1; },
  fsdb: { collection: function (c) { var q = { doc: function (id) { return docRef(c, id); }, onSnapshot: function (ok) { (listeners["__list"] = listeners["__list"] || []).push(ok); return function () {}; } }; return q; },
    runTransaction: function (fn) { var ops = []; var tx = { get: function (ref) { return ref.get(); }, set: function (ref, d) { ops.push(function () { ref.set(d); }); }, delete: function (ref) { ops.push(function () { ref.delete(); }); } };
      return fn(tx).then(function (r) { ops.forEach(function (o) { o(); }); return r; }); } },
  document: { getElementById: function (id) { return id === "liveScreen" ? liveEl : els[id] || null; }, createElement: mkEl, documentElement: {},
    body: { classList: { add: function () {}, remove: function () {}, contains: function () { return false; } }, appendChild: function (e) { els[e.id] = e; e.parentNode = { removeChild: function () { delete els[e.id]; } }; } }, addEventListener: function () {}, hidden: false },
  navigator: {}, localStorage: { getItem: function (k) { return k in store ? store[k] : null; }, setItem: function (k, v) { store[k] = String(v); }, removeItem: function (k) { delete store[k]; } },
  setTimeout: function (f, ms) { timers.push({ f: f, ms: ms }); return timers.length; }, clearTimeout: function () {}, setInterval: function (f) { ctx.__iv = f; return 7; }, clearInterval: function () {}, addEventListener: function () {} };
ctx.btoa = function (x) { return Buffer.from(x, "binary").toString("base64"); }; ctx.Uint8Array = Uint8Array; ctx.DataView = DataView;
ctx.window = ctx; vm.createContext(ctx);
vm.runInContext(fs.readFileSync("js/livescore.js", "utf8"), ctx, { filename: "js/livescore.js" });
var run = function (c) { return vm.runInContext(c, ctx); };
ctx.lsRender = function () {}; ctx._lsShow = function () { ctx.shown = (ctx.shown || 0) + 1; }; ctx.lsClose = function () {}; ctx._lsRemoteStop = function () {}; ctx._lsRemoteStart = function () {}; ctx._lsWake = function () {};
var tick = function () { return new Promise(function (r) { setImmediate(r); }); };
var J = function (x) { return JSON.parse(JSON.stringify(x)); };
function S(o) { return Object.assign({ id: "S1", date: "2026-12-02", players: ["host", "u1", "u2", "u3"], createdBy: "u4", groupId: "g1" }, o || {}); }
function L(o) { return Object.assign({ sid: "S1", type: "md", a: ["u1", "u2"], b: ["u3", "u4"], sa: 7, sb: 5, serve: "B", hist: [{ s: "A", serve: "A" }, { s: "B", serve: "B" }], over: null, startedAt: 111, saved: 0, bo: 1, sw: { A: 0, B: 0 }, gl: [], gid: "g-abc", firstAt: 222 }, o || {}); }
function board(o) { return Object.assign({ hostId: "u1", dev: "devOTHER", groupId: "g1", sid: "S1", type: "md", a: ["u1", "u2"], b: ["u3", "u4"], test: false, swap: true, bo: 3, sw: { A: 1, B: 0 }, gl: [{ a: 21, b: 10 }],
  sa: 7, sb: 5, serve: "B", over: null, saved: 1, theme: 0, startedAt: 111, updatedAt: NOW, hb: NOW, hbAt: NOW, scorer: { uid: "u1", dev: "devOTHER", name: "Ann" },
  hist: [{ s: "A", serve: "A" }, { s: "B", serve: "B" }], firstAt: 222, gid: "G9", tour: { sid: "S1", gi: 2, lab: "A3", a: ["u1", "u2"], b: ["u3", "u4"] }, changes: [] }, o || {}); }
function reset() { db = {}; listeners = {}; writes = []; deletes = []; toasts.length = 0; asks.length = 0; els = {}; ctx.__s = S(); run("lastSessions = [__s]; live = null; liveMode = 'count'; _watch = null; _lsBoardLast = null; _lsBoardId = ''; _lsBoardUnsub = null; _lsLostSid = ''; _lsSharedSid = ''; _lsOldDone = true;"); store = { godsmash_dev: ME }; }
var _now = Date.now; Date.now = function () { return NOW + 5000; };   // 5 s after the last heartbeat

(async function () {
  // ---- 1. entry check ----
  reset(); var ran = 0;
  ctx.__ran = function () { ran++; };
  run("lsOpenFor('S1', function () { __ran(); })"); await tick(); await tick();
  assert.strictEqual(ran, 1, "no board: start scoring as today");
  reset(); ran = 0; db.s_S1 = board({ scorer: { uid: "host", dev: ME, name: "Host" } });
  run("lsOpenFor('S1', function () { __ran(); })"); await tick(); await tick();
  assert.strictEqual(ran, 1, "board of this device: continue");
  reset(); ran = 0; db.s_S1 = board();
  run("lsOpenFor('S1', function () { __ran(); })"); await tick(); await tick();
  assert.strictEqual(ran, 0, "fresh board of another device: nothing starts"); assert.ok(els.lsOpenSheet, "the sheet is shown");
  var h = els.lsOpenSheet.innerHTML;
  assert.ok(h.indexOf("lsTkOther") > 0 && h.indexOf("lsOpenWatch('S1')") > 0 && h.indexOf("lsOpenTake('S1')") > 0, "Watch and Take over are offered");
  assert.ok(h.indexOf("btn-primary") < h.indexOf("btn-secondary") && h.indexOf("lsOpenWatch") < h.indexOf("lsOpenTake"), "Watch is the primary button, Take over the secondary");
  assert.ok(h.indexOf("Ann 7–5 ") >= 0 || h.indexOf("7–5") > 0, "score in the sheet");
  // a stranger (not a player, not the creator, no editSession) is not offered Take over
  run("currentUser = { uid: 'stranger' }"); reset(); run("currentUser = { uid: 'stranger' }"); db.s_S1 = board();
  run("lsOpenFor('S1', function () {})"); await tick(); await tick();
  assert.ok(els.lsOpenSheet.innerHTML.indexOf("lsOpenTake") < 0, "a non-player cannot take over"); run("currentUser = { uid: 'host' }");
  // the session creator may
  reset(); run("currentUser = { uid: 'u4' }"); db.s_S1 = board(); run("lsOpenFor('S1', function () {})"); await tick(); await tick();
  assert.ok(els.lsOpenSheet.innerHTML.indexOf("lsOpenTake") > 0, "the creator may take over"); run("currentUser = { uid: 'host' }");

  // stale board: silent takeover (no question), never starts a blank game over it
  reset(); ran = 0; db.s_S1 = board({ hbAt: NOW - 120000, hb: NOW - 120000 });
  run("lsOpenFor('S1', function () { __ran(); })"); await tick(); await tick(); await tick();
  assert.strictEqual(asks.length, 0, "stale: no confirm"); assert.strictEqual(ran, 0);
  assert.strictEqual(db.s_S1.scorer.dev, ME, "stale: this device is the scorer now");

  // ---- 2. take over (fresh): confirm first, then the transaction copies the board ----
  reset(); db.s_S1 = board(); var x = run("_lsClean(" + JSON.stringify(board()) + ")");
  ctx.__x = x; run("lsTakeOver('S1', __x)");
  assert.strictEqual(asks.length, 1); assert.strictEqual(asks[0].o.kind, "warn", "askConfirm kind warn");
  assert.ok(asks[0].o.title === "lsTkAsk".replace("{name}", "Ann") || /lsTkAsk/.test(asks[0].o.title)); assert.ok(/lsTkAskBody/.test(asks[0].o.body));
  assert.strictEqual(db.s_S1.scorer.dev, "devOTHER", "nothing changes before the answer");
  asks[0].f(); await tick(); await tick(); await tick();
  assert.deepStrictEqual(J(db.s_S1.scorer), { uid: "host", dev: ME, name: "Host" }, "scorer = me");
  assert.strictEqual(db.s_S1.tkFrom, "devOTHER", "the write names the device it takes from");
  var lv = J(run("live"));
  assert.strictEqual(lv.sa, 7); assert.strictEqual(lv.sb, 5); assert.strictEqual(lv.hist.length, 2, "Undo list moved"); assert.strictEqual(lv.gid, "G9"); assert.strictEqual(lv.firstAt, 222);
  assert.strictEqual(lv.bo, 3); assert.deepStrictEqual(lv.sw, { A: 1, B: 0 }); assert.deepStrictEqual(lv.gl, [{ a: 21, b: 10 }]); assert.strictEqual(lv.serve, "B"); assert.strictEqual(lv.tour.gi, 2, "tournament data travelled");
  assert.strictEqual(run("lsSwapped('s')"), true, "the sides travelled");
  assert.ok(JSON.parse(store.godsmash_live_v1).hist.length === 2, "saved locally to continue");
  assert.strictEqual(run("liveMode"), "count"); assert.ok(toasts.indexOf("lsTkDone") >= 0);
  // the count continues: the next write is allowed (same device) and keeps the Undo list
  run("lsTap('A', 1)"); timers.filter(function (q) { return q.ms <= 250; }).forEach(function (q) { q.f(); }); await tick();
  var last = writes.filter(function (w) { return w.id === "s_S1"; }).pop().d;
  assert.strictEqual(last.sa, 8); assert.strictEqual(last.scorer.dev, ME); assert.strictEqual(last.hist.length, 3); assert.ok(!("tkFrom" in last), "a normal write carries no tkFrom");

  // ---- 3. the losing scorer: another phone took over ----
  reset(); db.s_S1 = board({ scorer: { uid: "host", dev: ME, name: "Host" }, hostId: "host", dev: ME });
  ctx.__l = L(); run("live = __l; liveMode = 'count'; localStorage.setItem('godsmash_live_v1', JSON.stringify(live)); _lsBoardWatchStart();");
  assert.ok(listeners.s_S1 && listeners.s_S1.length === 1, "one extra listener on the own session board");
  db.s_S1 = board({ scorer: { uid: "u2", dev: "devNEW", name: "Bob" }, tkFrom: ME }); notify("s_S1");
  assert.strictEqual(run("live"), null, "no local count any more"); assert.ok(!store.godsmash_live_v1, "localStorage count cleared");
  assert.strictEqual(run("liveMode"), "watch", "now watching the same board"); assert.strictEqual(run("_watch.id"), "s_S1");
  assert.ok(toasts.some(function (m) { return /lsTkLost/.test(m); }), "toast says who took over");
  var before = writes.length; run("live = null"); run("_lsSend()"); assert.strictEqual(writes.length, before, "no write after losing");
  assert.strictEqual(run("_lsLostSid"), "S1");
  var wh = run("_lsWatchHtml()"); assert.ok(wh.indexOf("lsTkBack") > 0 && wh.indexOf("lsTakeOver(_watch.sid, _watch)") > 0, "the watch view offers Take back");
  assert.ok(run("_hbTimer") === null, "heartbeat stopped");
  // a refused write (the snapshot has not arrived yet) is recognised by a re-read
  reset(); db.s_S1 = board(); ctx.__l = L(); run("live = __l; liveMode = 'count'; _lsRecheck();"); await tick(); await tick();
  assert.strictEqual(run("liveMode"), "watch", "re-check after a refused write switches to watching");

  // ---- 4. what is written ----
  reset(); ctx.__l = L(); run("live = __l; liveMode = 'count'; _lsSend()"); await tick();
  var w = writes.filter(function (q) { return q.c === "liveGames"; })[0];
  assert.strictEqual(w.id, "s_S1", "session board id"); assert.strictEqual(w.d.scorer.uid, "host"); assert.strictEqual(w.d.scorer.dev, ME); assert.strictEqual(w.d.scorer.name, "Host");
  ["hist", "firstAt", "tour", "gid", "hbAt", "changes", "hostId", "dev", "sid", "groupId"].forEach(function (k) { assert.ok(k in w.d, "field " + k); });
  ctx.__l = L({ hist: Array.from({ length: 400 }, function () { return { s: "A", serve: "A" }; }) }); run("live = __l; _lsSend()"); await tick();
  assert.strictEqual(writes.filter(function (q) { return q.id === "s_S1"; }).pop().d.hist.length, 300, "hist capped at 300");
  reset(); ctx.__l = L({ test: true, sid: "__test__" }); run("live = __l; liveMode = 'count'; _lsSend()"); await tick();
  assert.strictEqual(writes[0].id, "host", "practice board stays per user"); assert.ok(!("scorer" in writes[0].d), "practice board has no scorer");
  // heartbeat only while still the scorer
  reset(); ctx.__l = L(); run("live = __l; liveMode = 'count'; _lsSend()"); await tick(); writes.length = 0;
  assert.ok(ctx.__iv, "heartbeat started"); db.s_S1 = board({ scorer: { uid: "host", dev: ME, name: "Host" } }); ctx.__iv();
  var hbw = writes.filter(function (q) { return q.upd; }); assert.strictEqual(hbw.length, 1, "heartbeat on the session board"); assert.ok("hbAt" in hbw[0].d && "hb" in hbw[0].d);
  writes.length = 0; run("_lsBoardLast = { scorer: { dev: 'devNEW' } }"); ctx.__iv(); assert.strictEqual(writes.length, 0, "no heartbeat once another phone is the scorer");
  // ---- 5. unshare: only the current scorer removes the board ----
  reset(); db.s_S1 = board({ scorer: { uid: "host", dev: ME, name: "Host" } }); run("lsUnshare('S1')"); await tick(); await tick();
  assert.ok(!db.s_S1, "the scorer deletes the board");
  reset(); db.s_S1 = board(); run("lsUnshare('S1')"); await tick(); await tick();
  assert.ok(db.s_S1, "another phone's board is NOT deleted by a phone that is not the scorer");

  // ---- 6. no double-saved games ----
  reset(); ctx.__l = L({ sa: 21, sb: 15, over: "A", saved: 2 }); run("live = __l; liveMode = 'count'; _lsSaving = false;"); run("lsSaveGame(false)"); await tick(); await tick(); await tick();
  var mw = writes.filter(function (q) { return q.c === "matches"; });
  assert.strictEqual(mw.length, 1); assert.strictEqual(mw[0].id, "S1_g-abc_2", "match id = {sid}_{gid}_{n}");
  assert.ok(toasts.indexOf("gameSaved ✔") >= 0);
  // the other phone saves the same game: refused silently, still continues
  reset(); db["matches/S1_g-abc_2"] = { already: 1 }; store = { godsmash_dev: ME }; toasts.length = 0;
  ctx.__l = L({ sa: 21, sb: 15, over: "A", saved: 2 }); run("live = __l; liveMode = 'count'; _lsSaving = false;"); run("lsSaveGame(true)"); await tick(); await tick(); await tick();
  assert.strictEqual(writes.filter(function (q) { return q.c === "matches"; }).length, 0, "an existing id is not written again");
  assert.ok(toasts.indexOf("gameSaved ✔") < 0, "no toast for the refused copy"); assert.strictEqual(run("live.saved"), 3, "the series goes on"); assert.notStrictEqual(run("live.gid"), "g-abc", "a new game gets a new gid");
  // client guard
  reset(); store = { godsmash_dev: ME, godsmash_ls_saved: JSON.stringify(["S1_g-abc_0"]) };
  ctx.__l = L({ sa: 21, sb: 15, over: "A", saved: 0 }); run("live = __l; _lsSaving = false;"); run("lsSaveGame(false)"); await tick(); await tick();
  assert.strictEqual(writes.filter(function (q) { return q.c === "matches"; }).length, 0, "gid already saved on this phone: skipped");
  // new gid at start / reset / new pair
  ctx.__l = L({ gid: "old" }); run("live = __l; _lsReady = function () { return true; }"); run("lsStart()"); assert.notStrictEqual(run("live.gid"), "old", "lsStart sets a new gid");
  assert.ok(run("_lsBlank('S1','md').gid.length") > 5, "a blank game has a gid");

  // ---- 7. readers: both board kinds ----
  reset(); run("currentUser = { uid: 'host' }");
  db.s_S1 = board({ sa: 9 }); db.u1 = board({ id: "u1", sa: 3, scorer: undefined }); delete db.u1.scorer; db.u1.dev = "devOLD";
  var snaps = ["s_S1", "u1"].map(function (k) { return snapOf(k); });
  run("liveWatchStart()");
  listeners.__list[0]({ forEach: function (f) { snaps.forEach(f); } });
  var ln = J(run("liveNow")); assert.strictEqual(ln.length, 1, "one board for one session"); assert.strictEqual(ln[0].id, "s_S1", "the session board wins over the older phone's board");
  run("liveWatchStop()"); run("_liveListUnsub = null");
  db.s_S1 = board({ scorer: { uid: "host", dev: ME, name: "Host" } }); delete db.u1;
  run("liveWatchStart()"); listeners.__list[1]({ forEach: function (f) { f(snapOf("s_S1")); } });
  assert.strictEqual(J(run("liveNow")).length, 0, "my own session board is hidden by scorer.dev");
  run("liveWatchStop()"); run("_liveListUnsub = null");
  // only an old board: still listed
  delete db.s_S1; db.u1 = board({ dev: "devOLD" }); delete db.u1.scorer; run("liveWatchStart()"); listeners.__list[2]({ forEach: function (f) { f(snapOf("u1")); } });
  assert.strictEqual(J(run("liveNow"))[0].id, "u1", "an older phone's board is still watched during rollout");

  // ---- 8. source checks: every entry point, tournament, no native dialog, strings ----
  var ls = fs.readFileSync("js/livescore.js", "utf8"), tn = fs.readFileSync("js/tournament.js", "utf8"), home = fs.readFileSync("js/home.js", "utf8");
  assert.ok(/function showLiveScore\(sid\) \{[\s\S]*?lsOpenFor\(sid, function \(\) \{ _lsOpenNow\(sid\); \}\)/.test(ls), "showLiveScore (stats Games tab, sessions, Home tile, Home Live score) goes through lsOpenFor");
  assert.ok(/function lsChoose\(sid\) \{[\s\S]*?lsOpenFor\(sid/.test(ls) && /function lsPickSession\(id\) \{[\s\S]*?lsOpenFor\(id/.test(ls), "the session picker goes through lsOpenFor");
  assert.ok(/function tourStartLive[\s\S]*?lsOpenFor\(s\.id, go\)/.test(tn), "tourStartLive goes through lsOpenFor");
  ["stats.js", "sessions.js", "home.js"].forEach(function (f) { assert.ok(/showLiveScore\(/.test(fs.readFileSync("js/" + f, "utf8")), f + " opens through showLiveScore"); });
  assert.ok(/_lsBid\(live\.sid\)|_lsBid\(sid\)/.test(ls) && /String\(y\.id\)\.indexOf\("s_"\)/.test(home), "home prefers the session board");
  assert.ok(!/\b(window\.)?(confirm|alert|prompt)\(/.test(ls.replace(/\/\*[\s\S]*?\*\/|\/\/.*/g, "").replace(/\b(ask|_ls|ls)[A-Za-z]*Confirm\(/g, "")), "no native dialog in livescore.js");
  var ic = { console: console, localStorage: { getItem: function () { return null; }, setItem: function () {} } }; ic.window = ic; vm.createContext(ic);
  vm.runInContext(fs.readFileSync("js/i18n.js", "utf8") + "\n;this.__tr = translations;", ic);
  ["lsTkOther", "lsTkAgo", "lsTkBtn", "lsTkBack", "lsTkAsk", "lsTkAskBody", "lsTkYes", "lsTkLost", "lsTkDone", "lsTkFail", "lsTkNoName"].forEach(function (k) {
    assert.ok(ic.__tr.en[k] && ic.__tr.la[k], k + " in EN and LA"); assert.ok(/[^\x00-\x7F]/.test(ic.__tr.la[k]), k + " is Lao");
  });

  // ---- 9. firestore.rules: only additions ----
  var rules = fs.readFileSync("firestore.rules", "utf8");
  assert.ok(/match \/liveGames\/\{uid\} \{\s*allow read: if isSuper\(\) \|\| isMember\(gidOf\(resource\.data\)\);\s*allow create, update: if isAuth\(\) && uid == request\.auth\.uid\s*&& request\.resource\.data\.hostId == request\.auth\.uid\s*&& isMember\(gidOf\(request\.resource\.data\)\) && liveOk\(request\.resource\.data\);\s*allow delete: if isAuth\(\) && \(uid == request\.auth\.uid \|\| isSuper\(\)\);/.test(rules), "the uid board rule is unchanged");
  var sb = rules.match(/match \/liveGames\/\{bid\} \{[\s\S]*?\n    \}\n/)[0];
  [/allow read: if isAuth\(\) && bid\.matches\('\^s_\.\*'\) && \(resource == null/, /allow create: if isAuth\(\) && boardOk\(bid, request\.resource\.data\)/, /resource\.data\.scorer\.uid == request\.auth\.uid/, /request\.resource\.data\.scorer\.dev == resource\.data\.scorer\.dev/,
   /tkFrom', ''\) == resource\.data\.scorer\.dev/, /scorer\.dev != resource\.data\.scorer\.dev/, /boardTake\(/, /duration\.value\(10, 'm'\)/].forEach(function (re) { assert.ok(re.test(sb), "s_ rule has " + re); });
  var helpers = rules.match(/function boardId[\s\S]*?function boardTake[\s\S]*?\n    \}\n/)[0];
  [/hist', \[\]\)\.size\(\) <= 300/, /gid', ''\)\.size\(\) <= 40/, /hasOnly\(\['uid', 'dev', 'name'\]\)/, /size\(\) <= 60/, /hbAt', null\) == request\.time/, /bid == 's_' \+ d\.sid/, /d\.scorer\.uid == request\.auth\.uid/, /players', \[\]\)/, /createdBy', ''\) == request\.auth\.uid/, /canIn\('editSession', gid\)/].forEach(function (re) { assert.ok(re.test(helpers), "helper has " + re); });
  assert.ok(/match \/matches\/\{id\} \{[\s\S]*?allow get: if isAuth\(\) && resource == null;/.test(rules), "matches: reading a free id is allowed (transaction)");
  try {
    var old = cp.execSync("git show origin/main:firestore.rules", { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }).split("\n").map(function (l) { return l.trim(); }).filter(Boolean);
    var cur = {}; rules.split("\n").forEach(function (l) { l = l.trim(); cur[l] = (cur[l] || 0) + 1; });
    old.forEach(function (l) { if (cur[l]) cur[l]--; else assert.fail("firestore.rules lost a line of origin/main: " + l); });
  } catch (e) { if (e.name === "AssertionError") throw e; }   // no git here: the text checks above still run

  Date.now = _now;
  console.log("one-scorer-v283 ok");
})().catch(function (e) { console.error(e); process.exit(1); });
