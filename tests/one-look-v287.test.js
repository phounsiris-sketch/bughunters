/* Run: node tests/one-look-v287.test.js — v287 one look: ONE Theme fold (styles + specials), ONE Icon style picker (5 looks + Animated switch) with the
   migration from the old three icon settings, and the live score team colours that follow the app theme (watchers get the scorer's colours in `tc`). */
var fs = require("fs"), vm = require("vm"), assert = require("assert");
var store = {}, toasts = [], els = {}, timers = [], canEdit = true, shared = 0, sent = [], asked = [];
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
  fsdb: { collection: function () { return { doc: function () { return { set: function (d) { sent.push(d); shared++; return { then: function () { return { catch: function () {} }; } }; }, update: function () { return { catch: function () {} }; }, delete: function () { return { catch: function () {} }; } }; } }; } },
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
var ls = fs.readFileSync("js/livescore.js", "utf8"), st = fs.readFileSync("js/settings.js", "utf8"), css = fs.readFileSync("css/styles.css", "utf8");

// 1. live score colours follow the theme
store.godsmash_live_theme = "5";
vm.runInContext(ls, ctx, { filename: "js/livescore.js" });   // loading the file clears the old hand-picked colour
assert.ok(!("godsmash_live_theme" in store), "stored godsmash_live_theme cleared on load");
var PAIRS = { navy: ["#0d9488", "#2dd4bf", "#ea580c", "#fb923c"], violet: ["#7c4dff", "#a78bfa", "#0d9488", "#5eead4"], court: ["#1d5fd1", "#60a5fa", "#d97706", "#fbbf24"],
  clean: ["#3b74d9", "#7aa2f5", "#059669", "#34d399"], midnight: ["#5b4dff", "#8b80ff", "#db2777", "#f472b6"],
  mint: ["#0d9488", "#2dd4bf", "#ea580c", "#fb923c"], lilac: ["#7c4dff", "#a78bfa", "#0d9488", "#5eead4"], sky: ["#1d5fd1", "#60a5fa", "#d97706", "#fbbf24"],
  paper: ["#3b74d9", "#7aa2f5", "#059669", "#34d399"], sunrise: ["#ea580c", "#fb923c", "#0d9488", "#2dd4bf"] };
["navy", "violet", "court", "clean", "midnight"].forEach(function (p) { run("currentTheme = 'dark'; currentSpecial = ''; currentPalette = '" + p + "'"); assert.deepStrictEqual(J(run("_lsTheme()")).slice(1), PAIRS[p], "dark " + p); });
["mint", "lilac", "sky", "paper", "sunrise"].forEach(function (p) { run("currentTheme = 'light'; currentSpecial = ''; currentLightPalette = '" + p + "'"); assert.deepStrictEqual(J(run("_lsTheme()")).slice(1), PAIRS[p], "light " + p); });
run("currentTheme = 'dark'; currentSpecial = 'halloween'"); assert.strictEqual(run("_lsTheme()"), run("LS_THEMES[6]"), "a special keeps its own set");
run("currentTheme = 'light'; currentSpecial = 'halloween'"); assert.deepStrictEqual(J(run("_lsTheme()")).slice(1), PAIRS.sunrise, "specials are dark only: light mode uses the palette");
run("currentTheme = 'dark'; currentSpecial = ''; currentPalette = 'court'");
// settings: no colour card, one hint line
setup(L()); run("liveMode = 'settings'");
ctx._todayIso = function () { return "2026-12-02"; }; ctx._canAddGames = function () { return true; }; ctx.sessionStep = function () { return 1; };
var sh = run("_lsSettingsHtml()");
assert.ok(sh.indexOf("lsSetTheme") < 0 && sh.indexOf("ls-themes") < 0 && sh.indexOf("lsTheme\"") < 0 && sh.indexOf("lsThemeFollow") > 0, "settings: colour picker replaced by one hint");
assert.ok(/ls-team-box" style="background:linear-gradient\(160deg,#1d5fd1,#60a5fa\)/.test(sh), "team boxes follow the palette");
assert.ok(ls.indexOf("function lsSetTheme") < 0, "lsSetTheme removed");
// watchers: the scorer's colours travel in tc (rules have no key list on the board, so a new key is allowed); old phones still get the theme index
var rules = fs.readFileSync("firestore.rules", "utf8");
assert.ok(!/hasOnly\(\['(hostId|sid|theme)/.test(rules) && !/d\.keys\(\)\.hasOnly/.test(rules.slice(rules.indexOf("function liveOk"), rules.indexOf("function boardTake"))), "board rules do not list allowed keys, so tc is accepted");
setup(L({ test: true })); sent.length = 0; run("_lsSend()");
assert.ok(sent.length && sent[0].theme === 0 && Array.isArray(sent[0].tc) && sent[0].tc.join() === PAIRS.court.join(), "board doc has theme index + tc");
var clean = run("_lsClean({ sa: 1, sb: 2, tc: ['#112233', '#445566', '#778899', '#aabbcc'], theme: 3 })");
assert.deepStrictEqual(J(clean.tc), ["#112233", "#445566", "#778899", "#aabbcc"], "tc kept");
assert.strictEqual(run("_lsClean({ sa: 1, sb: 2, tc: ['x', '#445566', '#778899', '#aabbcc'] })").tc, null, "bad tc dropped");
assert.strictEqual(run("_lsClean({ sa: 1, sb: 2 })").tc, null, "older phone: no tc");
var wh = run("_watch = { a: ['a','b'], b: ['c','d'], sa: 1, sb: 2, type: 'md', theme: 0, tc: ['#112233', '#445566', '#778899', '#aabbcc'] }; _lsWatchHtml()");
assert.ok(wh.indexOf("#112233") > 0 && wh.indexOf("#778899") > 0 && wh.indexOf("#e2554f") < 0, "watch uses board.tc");
var wo = run("_watch = { a: ['a','b'], b: ['c','d'], sa: 1, sb: 2, type: 'md', theme: 6 }; _lsWatchHtml()");
assert.ok(wo.indexOf("#ea580c") > 0 && wo.indexOf("#4c1d95") > 0, "watch falls back to the theme index");

// 2. icons: one look picker, migration, one refresh
function loadIcons(store) {
  var n = { rs: 0, page: 0 };
  var c = { console: console, localStorage: { getItem: function (k) { return store[k] == null ? null : store[k]; }, setItem: function (k, v) { store[k] = String(v); }, removeItem: function (k) { delete store[k]; } } };
  vm.createContext(c);
  ["js/icons.js", "js/icons-sets.js", "js/icons-solar-bold.js"].forEach(function (f) { vm.runInContext(fs.readFileSync(f, "utf8"), c); });
  c.__n = n; c.renderSettings = function () { n.rs++; }; c.refreshCurrentPage = function () { n.page++; };
  c.document = { body: { setAttribute: function () {} }, querySelector: function () { return null; } };
  return c;
}
var MIG = [
  [{ dashPack: "classic", iconTheme: "tiles" }, "classic", false, "classic"],
  [{ dashPack: "clay", iconTheme: "box" }, "clay", false, "neu"],
  [{ dashPack: "sticker" }, "sticker", false, "tiles"],
  [{ dashPack: "3d", g3dVariant: "real" }, "3d", false, "box"],
  [{ dashPack: "3d", g3dVariant: "clay" }, "3d", false, "box"],
  [{ dashPack: "3d", g3dVariant: "glossy", iconTheme: "neu" }, "glass", false, "glass"],
  [{ dashPack: "3d", g3dVariant: "animated" }, "3d", true, "box"],
  [{}, "3d", false, "box"]
];
MIG.forEach(function (m) {
  var s = J(m[0]), c = loadIcons(s);
  assert.strictEqual(c.currentIconLook, m[1], "migrated look " + JSON.stringify(m[0]));
  assert.strictEqual(c.currentIconAnim, m[2], "migrated anim " + JSON.stringify(m[0]));
  assert.strictEqual(c.currentIconTheme, m[3], "system icons match " + JSON.stringify(m[0]));
  assert.strictEqual(s.iconLook, m[1], "iconLook stored"); assert.strictEqual(s.iconAnim, m[2] ? "1" : "0");
});
var ex = loadIcons({ iconLook: "clay", iconAnim: "0", dashPack: "3d", iconTheme: "box" });
assert.strictEqual(ex.currentIconLook, "clay", "a saved look is never re-derived"); assert.strictEqual(ex.currentDashPack, "clay"); assert.strictEqual(ex.currentIconTheme, "neu");
assert.deepStrictEqual(J(ex.ICON_LOOKS.map(function (l) { return l.join("|"); })), ["classic|classic|classic|", "3d|box|3d|real", "clay|neu|clay|", "sticker|tiles|sticker|", "glass|glass|3d|glossy"]);
// setIconLook: all three values, storage, ONE refresh
var s2 = {}, c3 = loadIcons(s2), n3 = c3.__n;
n3.rs = 0; n3.page = 0; c3.setIconLook("glass");
assert.deepStrictEqual([c3.currentIconTheme, c3.currentDashPack, c3.currentG3dVariant], ["glass", "3d", "glossy"]);
assert.deepStrictEqual([s2.iconLook, s2.iconTheme, s2.dashPack, s2.g3dVariant], ["glass", "glass", "3d", "glossy"]);
assert.strictEqual(n3.rs, 1, "one settings redraw"); assert.strictEqual(n3.page, 1, "one page redraw");
c3.setIconLook("nope"); assert.strictEqual(c3.currentIconLook, "glass", "unknown look ignored"); assert.strictEqual(n3.rs, 1);
c3.setIconAnim(true); assert.strictEqual(c3.currentG3dVariant, "animated"); assert.strictEqual(s2.iconAnim, "1");
c3.setIconLook("3d"); assert.strictEqual(c3.currentG3dVariant, "animated", "switch stays on across 3d / glass");
c3.setIconAnim(false); assert.strictEqual(c3.currentG3dVariant, "real");
c3.setIconLook("glass"); assert.strictEqual(c3.currentG3dVariant, "glossy");
c3.setIconAnim(true); c3.setIconLook("clay"); c3.setIconAnim(false);
assert.strictEqual(c3.currentIconAnim, true, "the switch does nothing for looks without 3D art"); assert.strictEqual(c3.currentIconTheme, "neu");
// previews use the real icons
assert.ok(/menuIconFit\(n, 24, "", r\[2\]\)/.test(st) && /iconAs\(r\[1\], n, 18\)/.test(st), "look cards preview the real menu + system icons");

// 3. settings: ONE theme fold, ONE icon fold, old UI gone
assert.ok((st.match(/_fold\(/g) || []).length >= 1 && st.indexOf("_fold('special'") < 0 && st.indexOf("specialOff") < 0, "no separate Special themes fold");
assert.ok(/_fold\('app', 'dashboard', t\('theme'\)/.test(st) && /t\("lookSpecial"\)/.test(st) && /SPECIALS\.forEach/.test(st) && /PALETTES/.test(st), "one Theme fold: styles + specials");
assert.ok(!/sysIcons|menuIcons|g3dVariant|DASH_PACKS\.map|ICON_THEMES\.map|G3D_VARIANTS\.map/.test(st), "old System / Menu / 3D variant UI removed");
assert.ok(/role="switch"/.test(st) && /setIconAnim\(/.test(st) && /disabled/.test(st), "Animated switch, disabled for other looks");
var app = fs.readFileSync("js/app.js", "utf8");
assert.ok(/function setPalette[\s\S]{0,400}currentSpecial = ""/.test(app), "picking a style turns the special off");
["palette-opt", "look-grid", "look-anim", "sp-pal"].forEach(function (k) { assert.ok(css.indexOf("." + k) >= 0, "css " + k); });
assert.ok(/\.live-screen \{ background: var\(--bg\); color: var\(--text\); \}/.test(css) && /\.live-screen \.ls-half, \.ls-bar \{ color: #fff; \}/.test(css), "live screen on the app background, halves keep white text");
assert.ok(!/\b(alert|confirm|prompt)\(/.test(st.slice(st.indexOf("one Theme fold"))), "no native dialogs");

// 4. strings in EN + LA, none of the v253 banned words
var i18n = fs.readFileSync("js/i18n.js", "utf8"), ic = { console: console, localStorage: { getItem: function () { return null; }, setItem: function () {} } }; ic.window = ic; vm.createContext(ic);
vm.runInContext(i18n + "\n;this.__tr = translations;", ic); var en = ic.__tr.en, la = ic.__tr.la;
["lookStyle", "lookSpecial", "iconStyle", "iconLook_classic", "iconLook_3d", "iconLook_clay", "iconLook_sticker", "iconLook_glass", "iconAnim", "iconAnimHint", "iconAnimOnly", "lsThemeFollow"].forEach(function (k) {
  assert.ok(en[k] && la[k], k + " in EN and LA"); assert.ok(!/ເກມ|ເຊດຊັນ|ເຊສຊັ່ນ/.test(la[k]), k + " LA no banned word"); assert.ok(!/\bgames?\b/i.test(en[k]), k + " EN no game word");
});
assert.strictEqual(en.lsThemeFollow, "Colours follow your theme (Settings \u2192 Theme)");
assert.deepStrictEqual(Object.keys(en).sort(), Object.keys(la).sort(), "EN and LA have the same keys");
var vApp = /APP_VERSION = "(v\d+)"/.exec(app), vSw = /godsmash-(v\d+)/.exec(fs.readFileSync("sw.js", "utf8"));
assert.ok(vApp && vSw && vApp[1] === vSw[1], "app and service worker bumped together");
console.log("one-look-v287 ok");
