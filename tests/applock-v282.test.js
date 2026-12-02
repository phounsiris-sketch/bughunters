/* Run: node tests/applock-v280.test.js - v280: optional Face ID / fingerprint app lock (per device, local only, no server). */
var fs = require("fs"), vm = require("vm"), assert = require("assert");
var src = fs.readFileSync("js/applock.js", "utf8"), app = fs.readFileSync("js/app.js", "utf8"), auth = fs.readFileSync("js/auth.js", "utf8");
var set = fs.readFileSync("js/settings.js", "utf8"), html = fs.readFileSync("index.html", "utf8"), sw = fs.readFileSync("sw.js", "utf8"), css = fs.readFileSync("css/styles.css", "utf8");
var store = {};
var ctx = { console: console, atob: atob, btoa: btoa, Uint8Array: Uint8Array, JSON: JSON, Date: Date,
  localStorage: { getItem: function (k) { return k in store ? store[k] : null; }, setItem: function (k, v) { store[k] = String(v); }, removeItem: function (k) { delete store[k]; } } };
ctx.window = ctx; vm.createContext(ctx);
vm.runInContext(src, ctx, { filename: "js/applock.js" });
var R = function (e) { return vm.runInContext(e, ctx); };

// 1. base64url round trip (credential ids are binary)
var bytes = new Uint8Array([0, 250, 251, 252, 253, 254, 255, 62, 63]);
var enc = ctx.lockB64uEnc(bytes.buffer);
assert.ok(!/[+/=]/.test(enc), "base64url has no + / =");
assert.deepStrictEqual(Array.from(ctx.lockB64uDec(enc)), Array.from(bytes));

// 2. parse: only a complete record counts as a lock
assert.strictEqual(ctx.lockParse(null), null);
assert.strictEqual(ctx.lockParse("{bad"), null);
assert.strictEqual(ctx.lockParse(JSON.stringify({ credId: "x", uid: "u1", after: 7 })), null, "after must be 0, 5 or 30");
assert.strictEqual(ctx.lockParse(JSON.stringify({ credId: "", uid: "u1", after: 5 })), null);
assert.strictEqual(ctx.lockParse(JSON.stringify({ credId: "x", uid: "u1", after: 5 })).uid, "u1");
assert.deepStrictEqual(Array.from(R("LOCK_AFTER_CHOICES")), [0, 5, 30]);
assert.strictEqual(R("LOCK_AFTER_DEFAULT"), 5);
assert.strictEqual(R("LOCK_KEY"), "godsmash_lock_v1");

// 3. when does it lock after coming back?
var lk = function (after) { return { credId: "x", uid: "u1", after: after }; };
var MIN = 60000;
assert.strictEqual(ctx.lockDue(lk(0), "u1", 1000, 1001), true, "every open: any hide/show");
assert.strictEqual(ctx.lockDue(lk(5), "u1", 0, 4 * MIN), false, "5 min: 4 min away is fine");
assert.strictEqual(ctx.lockDue(lk(5), "u1", 0, 5 * MIN), true, "5 min: 5 min away locks");
assert.strictEqual(ctx.lockDue(lk(30), "u1", 0, 29 * MIN), false);
assert.strictEqual(ctx.lockDue(lk(30), "u1", 0, 31 * MIN), true);
assert.strictEqual(ctx.lockDue(lk(0), "u1", null, 99), false, "never hidden: no lock");
assert.strictEqual(ctx.lockDue(lk(0), "u2", 0, 99), false, "another uid: no lock");
assert.strictEqual(ctx.lockDue(null, "u1", 0, 99), false);
assert.strictEqual(ctx.lockDue(lk(0), null, 0, 99), false, "signed out: no lock");
assert.strictEqual(ctx.lockApplies(lk(5), "u1"), true);
assert.strictEqual(ctx.lockApplies(lk(5), "u2"), false);
assert.strictEqual(ctx.lockApplies(lk(5), null), false);

// 4. storage helpers + stale lock removal on another uid / sign out
ctx.lockSave({ credId: "x", uid: "u1", after: 5 });
assert.strictEqual(ctx.lockLoad().uid, "u1");
ctx.lockOnAuth({ uid: "u1" }); assert.ok(ctx.lockLoad(), "same person keeps the lock");
ctx.document = { getElementById: function () { return null; }, body: { classList: { remove: function () {} } } };
ctx.lockOnAuth({ uid: "u2" }); assert.strictEqual(ctx.lockLoad(), null, "another uid drops the old lock");
ctx.lockSave({ credId: "x", uid: "u1", after: 5 });
ctx.lockOnAuth(null); assert.strictEqual(ctx.lockLoad(), null, "signed out drops the lock");

// 5. WebAuthn calls: exact options
assert.ok(/PublicKeyCredential && PublicKeyCredential\.isUserVerifyingPlatformAuthenticatorAvailable/.test(src), "availability check");
assert.ok(/rp: \{ name: "Godsmash", id: location\.hostname \}/.test(src), "rp");
assert.ok(/alg: -7 \}, \{ type: "public-key", alg: -257/.test(src), "ES256 and RS256");
assert.ok(/authenticatorAttachment: "platform", userVerification: "required", residentKey: "discouraged"/.test(src), "authenticatorSelection");
assert.ok(/timeout: 60000, attestation: "none"/.test(src), "timeout + attestation");
assert.ok(/rpId: location\.hostname, userVerification: "required"/.test(src) && /allowCredentials: \[\{ type: "public-key"/.test(src), "get options");
assert.ok(/getRandomValues/.test(src), "random challenge");
assert.ok(!/confirm\(|alert\(|prompt\(/.test(src.replace(/askYes|askConfirm/g, "")), "no native dialogs");
assert.ok(!/fsdb|firestore|fetch\(|XMLHttpRequest/i.test(src.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "")), "no server, no Firestore");
// the key is saved only inside the success callback
assert.ok(/lockCreate\(function \(credId\) \{[\s\S]*lockSave\(/.test(src));
// off = ask, then one successful unlock, then clear
assert.ok(/askYes\(t\("lockOffAsk"\)[\s\S]*lockAsk\(lock, function \(\) \{ lockClear\(\)/.test(src), "turn off: ask, unlock, clear");
// sign out asks first, clears, logs out
assert.ok(/askYes\(t\("confirmSignOut"\)[\s\S]*lockClear\(\); lockHide\(\); logoutUser\(\)/.test(src));
// unlock runs from the button tap; 2 failures show the way out
assert.ok(/onclick="lockUnlock\(\)"/.test(src) && /_lockFails >= 2/.test(src));
// overlay: modal dialog, inert behind, focus kept
assert.ok(/role", "dialog"[\s\S]*aria-modal/.test(src) && /setAttribute\("inert", ""\)/.test(src) && /aria-hidden/.test(src) && /focusin/.test(src));
// listeners are not touched
assert.ok(!/stopGroupListeners|stopPolls|stopSessions|dbStopCache/.test(src), "listeners keep running while locked");

// 6. wiring
assert.ok(/APP_VERSION = "v28\d"/.test(app) && /godsmash-v28\d/.test(sw));
assert.ok(html.indexOf('<script defer src="js/applock.js"></script>') > 0 && html.indexOf("js/applock.js") < html.indexOf("js/app.js\""));
assert.ok(sw.indexOf("'./js/applock.js'") > 0, "precached");
assert.ok(/lockInit\(\);\s*\n\s*\/\/ initAuth/.test(app) || /lockInit\(\)/.test(app), "init in app.js");
assert.ok(/lockOnAuth\(user\)/.test(auth), "auth hook");
assert.ok(/lockSettingsHtml\(\)/.test(set), "settings card");
assert.ok(/\.lock-screen \{[^}]*z-index: 10000/.test(css) && /body\.app-locked #askSheet/.test(css), "above everything; confirm sheet above the lock");

// 7. i18n: EN and LA both have every lock key, Lao avoids the banned words
var tr = {}; var c2 = { console: console, localStorage: { getItem: function () { return null; }, setItem: function () {} } };
c2.window = c2; vm.createContext(c2);
vm.runInContext(fs.readFileSync("js/i18n.js", "utf8") + "\n;this.__tr = translations;", c2);
var en = c2.__tr.en, la = c2.__tr.la;
["secSecurity", "lockTitle", "lockHint", "lockOnHint", "lockAfter", "lockEvery", "lock5", "lock30", "lockOffAsk", "lockTurnOff", "lockIsOn", "lockIsOff", "lockOffHelp", "lockCancelled", "lockFailed", "lockedSub", "lockUnlock", "lockReset", "lockResetAsk", "lockResetYes"].forEach(function (k) {
  assert.ok(en[k] && la[k], "EN and LA have " + k);
  assert.ok(!/ເກມ|ເຊດຊັນ|ເຊສຊັ່ນ/.test(la[k]), "LA " + k + " avoids banned words");
  assert.ok(!/\bgames?\b/i.test(en[k]), "EN " + k);
});
assert.strictEqual(en.lockTitle, "Lock with Face ID or fingerprint");
console.log("applock v280 base OK");

// ---- v282: automatic Face ID try ----
assert.ok(/function lockAutoSchedule\(\)/.test(src) && /LOCK_AUTO_MS = 300/.test(src), "auto try after ~300 ms");
assert.ok(/document\.visibilityState !== "visible"\) return/.test(src), "auto only when visible");
assert.ok(/_lockAutoDone = true;\s+\/\/ one per lock show/.test(src) && /_lockFails = 0; _lockAutoDone = false;/.test(src), "one auto try per show");
assert.ok(/lockAutoSchedule\(\);\s*\n\}\s*\nfunction lockHide/.test(src), "lockShow schedules it");
assert.ok(/_lockBusy \|\| document\.visibilityState/.test(src), "busy flag guards the auto try");
assert.ok(/_lockFails\+\+;[^\n]*\n\s*_lockMsg\(_lockErrText\(e\), _lockErrName\(e\)\)/.test(src), "tap failure counts and shows name");
var autoFn = src.slice(src.indexOf("function lockAutoSchedule"), src.indexOf("function lockUnlock"));
assert.ok(!/_lockFails|_lockMsg\(/.test(autoFn), "auto failure is silent and uncounted");
assert.ok(/lockHint/.test(autoFn), "hint shown after silent failure");
assert.strictEqual(ctx.lockHidden, undefined);
assert.strictEqual(ctx._lockErrName({ name: "NotAllowedError" }), "NotAllowedError");
assert.strictEqual(ctx._lockErrName(null), "");
// behaviour: simulate iOS refusing without a gesture
var timers = [], calls = 0, els = {};
function mk(id) { return els[id] = { id: id, style: {}, children: [], textContent: "", setAttribute: function () {}, hasAttribute: function () { return false; }, getAttribute: function () { return null; }, focus: function () {}, remove: function () { delete els[id]; }, appendChild: function (c) { this.children.push(c); }, classList: { add: function () {}, remove: function () {} } }; }
var c3 = { console: console, atob: atob, btoa: btoa, Uint8Array: Uint8Array, JSON: JSON, Date: Date, location: { hostname: "h" }, crypto: { getRandomValues: function (a) { return a; } },
  localStorage: { getItem: function () { return JSON.stringify({ credId: "eA", uid: "u1", after: 5 }); }, setItem: function () {}, removeItem: function () {} },
  t: function (k) { return k; }, escapeHtml: function (x) { return x; }, icon: function () { return ""; }, currentUser: { uid: "u1" },
  setTimeout: function (f) { timers.push(f); return timers.length; }, clearTimeout: function () {},
  navigator: { credentials: { get: function () { calls++; var e = new Error("x"); e.name = "NotAllowedError"; return Promise.reject(e); } } } };
c3.window = c3;
c3.document = { visibilityState: "visible", getElementById: function (id) { return els[id] || null; },
  createElement: function (tag) { return tag === "div" ? mk("lockScreen") : { style: {}, className: "", textContent: "" }; },
  body: { children: [], classList: { add: function () {}, remove: function () {} }, appendChild: function () {} } };
vm.createContext(c3); vm.runInContext(src, c3);
mk("lockHint").style.display = "none"; mk("lockMsg"); mk("lockUnlockBtn");
vm.runInContext("lockShow()", c3);
assert.strictEqual(calls, 0, "nothing before the delay");
mk("lockHint").style.display = "none"; mk("lockMsg"); mk("lockUnlockBtn");
timers.shift()();
assert.strictEqual(calls, 1, "one auto try");
Promise.resolve().then(function () {}).then(function () {}).then(function () {
  assert.strictEqual(vm.runInContext("_lockFails", c3), 0, "auto failure not counted");
  assert.strictEqual(els.lockMsg.textContent, "", "no message");
  assert.strictEqual(els.lockHint.style.display, "", "hint visible");
  vm.runInContext("lockAutoSchedule()", c3);
  assert.strictEqual(timers.length, 0, "no second auto try for this show");
  // hidden page: no auto try
  c3.document.visibilityState = "hidden"; vm.runInContext("_lockAutoDone = false; lockAutoSchedule()", c3);
  assert.strictEqual(timers.length, 0, "hidden: no auto try");
  // i18n
  assert.ok(en.lockTapHint && la.lockTapHint, "EN and LA have lockTapHint");
  assert.ok(!/ເກມ|ເຊດຊັນ|ເຊສຊັ່ນ/.test(la.lockTapHint) && !/\bgames?\b/i.test(en.lockTapHint));
  console.log("applock v282 OK");
});
