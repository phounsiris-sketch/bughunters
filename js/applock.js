/* ============================================================
   applock.js (v280, v282 auto prompt) - optional Face ID / fingerprint app lock, chosen per device.
   Local presence check only: a WebAuthn platform credential is created on this phone and asked for on unlock.
   Nothing is sent to a server and nothing is written to Firestore. State = one localStorage key (LOCK_KEY).
   Depends on: i18n.js (t), motion.js (askYes), auth.js (currentUser, logoutUser), app.js (showToast, escapeHtml), icons.js (icon)
   ============================================================ */
var LOCK_KEY = "godsmash_lock_v1";
var LOCK_AFTER_CHOICES = [0, 5, 30];   // minutes; 0 = every open (any hide then show)
var LOCK_AFTER_DEFAULT = 5;
var _lockAvail = false;      // a platform authenticator exists (Face ID / Touch ID / fingerprint / Windows Hello)
var _lockHiddenAt = null;    // memory only: a cold start has none, and always locks
var _lockBusy = false;       // a system prompt is open: its hide/show must not count as leaving the app
var _lockFails = 0;
var _lockAutoDone = false;   // v282: one automatic Face ID try per lock show
var _lockAutoTimer = null;
var LOCK_AUTO_MS = 300;      // let the overlay paint first
var _lockInerted = [];

/* ---------- pure helpers (tested in tests/applock-v282.test.js) ---------- */
function lockB64uEnc(buf) {
  var b = new Uint8Array(buf), s = "";
  for (var i = 0; i < b.length; i++) s += String.fromCharCode(b[i]);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
function lockB64uDec(str) {
  var s = String(str).replace(/-/g, "+").replace(/_/g, "/");
  while (s.length % 4) s += "=";
  var bin = atob(s), out = new Uint8Array(bin.length);
  for (var i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}
/** Parse the stored value; anything malformed counts as no lock */
function lockParse(raw) {
  try {
    var o = JSON.parse(raw);
    if (o && typeof o.credId === "string" && o.credId && typeof o.uid === "string" && o.uid && LOCK_AFTER_CHOICES.indexOf(o.after) >= 0) return o;
  } catch (e) {}
  return null;
}
/** Back from the background: lock when it was hidden for at least `after` minutes (0 = any hide). Never hidden = no lock. */
function lockDue(lock, uid, hiddenAt, now) {
  if (!lock || !uid || lock.uid !== uid || hiddenAt === null || hiddenAt === undefined) return false;
  return lock.after === 0 || (now - hiddenAt) >= lock.after * 60000;
}
/** Does a stored lock still apply to who is signed in? (null user = signed out, another uid = another person) */
function lockApplies(lock, uid) { return !!(lock && uid && lock.uid === uid); }

function lockLoad() { try { return lockParse(localStorage.getItem(LOCK_KEY)); } catch (e) { return null; } }
function lockSave(o) { try { localStorage.setItem(LOCK_KEY, JSON.stringify(o)); return true; } catch (e) { return false; } }
function lockClear() { try { localStorage.removeItem(LOCK_KEY); } catch (e) {} }
function _lockRand(n) { var a = new Uint8Array(n); crypto.getRandomValues(a); return a; }
function _lockErrText(e) { return e && e.name === "NotAllowedError" ? t("lockCancelled") : t("lockFailed"); }
/** v282: error name shown small under the message so the owner can report it (empty when unknown) */
function _lockErrName(e) { return e && typeof e.name === "string" ? e.name : ""; }

/* ---------- WebAuthn calls ---------- */
function lockCreate(onOk, onFail) {
  var u = currentUser || {};
  var label = u.email || u.uid || "godsmash";
  _lockBusy = true;
  navigator.credentials.create({ publicKey: {
    rp: { name: "Godsmash", id: location.hostname },
    user: { id: _lockRand(16), name: label, displayName: (currentUserProfile && currentUserProfile.displayName) || label },
    challenge: _lockRand(32),
    pubKeyCredParams: [{ type: "public-key", alg: -7 }, { type: "public-key", alg: -257 }],
    authenticatorSelection: { authenticatorAttachment: "platform", userVerification: "required", residentKey: "discouraged" },
    timeout: 60000, attestation: "none"
  } }).then(function (cred) { _lockBusy = false; if (!cred || !cred.rawId) throw new Error("no credential"); onOk(lockB64uEnc(cred.rawId)); })
    .catch(function (e) { _lockBusy = false; onFail(e); });
}
/** A tap is the reliable way (iOS wants a user gesture); v282 also tries once on its own and falls back to the button */
function lockAsk(lock, onOk, onFail) {
  _lockBusy = true;
  navigator.credentials.get({ publicKey: {
    challenge: _lockRand(32), rpId: location.hostname, userVerification: "required", timeout: 60000,
    allowCredentials: [{ type: "public-key", id: lockB64uDec(lock.credId) }]
  } }).then(function () { _lockBusy = false; onOk(); })
    .catch(function (e) { _lockBusy = false; onFail(e); });
}

/* ---------- Settings card ---------- */
function lockSettingsHtml() {
  if (!_lockAvail || !currentUser) return "";
  var lock = lockLoad(), on = lockApplies(lock, currentUser.uid);
  var after = on ? lock.after : LOCK_AFTER_DEFAULT;
  var html = '<div class="settings-section">' + t("secSecurity") + '</div><div class="card nav-rows" id="lockCard">' +
    '<div class="nav-row"><span class="nav-row-ico">' + icon("lock", 20) + '</span>' +
    '<span class="nav-row-text"><b>' + t("lockTitle") + '</b><small>' + t(on ? "lockOnHint" : "lockHint") + '</small></span>' +
    '<button type="button" class="tgl' + (on ? ' on' : '') + '" id="lockToggle" role="switch" aria-checked="' + on + '" aria-label="' + t("lockTitle") + '" onclick="lockToggle()"><i></i></button></div>';
  if (on) {
    html += '<div class="nav-row lock-after"><span class="nav-row-text"><b>' + t("lockAfter") + '</b></span></div>' +
      '<div class="lock-after-seg" role="group" aria-label="' + t("lockAfter") + '">' + LOCK_AFTER_CHOICES.map(function (m) {
        return '<button type="button" class="seg-btn' + (m === after ? ' active' : '') + '" aria-pressed="' + (m === after) + '" onclick="lockSetAfter(' + m + ')">' + t(m === 0 ? "lockEvery" : m === 5 ? "lock5" : "lock30") + '</button>';
      }).join("") + '</div>';
  }
  return html + '</div>';
}
function _lockRedrawSettings() { if (typeof currentPage !== "undefined" && currentPage === "settings" && typeof renderSettings === "function") renderSettings(); }

function lockToggle() {
  if (!currentUser) return;
  var lock = lockLoad();
  if (lockApplies(lock, currentUser.uid)) {
    askYes(t("lockOffAsk"), function () {
      lockAsk(lock, function () { lockClear(); _lockRedrawSettings(); showToast(t("lockIsOff")); },
        function (e) { showToast(_lockErrText(e) + " " + t("lockOffHelp")); _lockRedrawSettings(); });
    }, { kind: "warn", yes: t("lockTurnOff") });
    return;
  }
  lockCreate(function (credId) {
    if (!currentUser) return;
    lockSave({ credId: credId, uid: currentUser.uid, after: LOCK_AFTER_DEFAULT });
    _lockHiddenAt = null;
    _lockRedrawSettings(); showToast(t("lockIsOn"));
  }, function (e) { showToast(_lockErrText(e)); _lockRedrawSettings(); });
}
function lockSetAfter(m) {
  var lock = lockLoad();
  if (!lock || !currentUser || lock.uid !== currentUser.uid || LOCK_AFTER_CHOICES.indexOf(m) < 0) return;
  lock.after = m; lockSave(lock); _lockRedrawSettings();
}

/* ---------- Lock screen ---------- */
// Glyph: a face inside four corner brackets (Face ID) - also reads as "scan" for a fingerprint sensor
var LOCK_GLYPH = '<svg viewBox="0 0 48 48" width="44" height="44" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' +
  '<path d="M6 16V10a4 4 0 0 1 4-4h6M32 6h6a4 4 0 0 1 4 4v6M42 32v6a4 4 0 0 1-4 4h-6M16 42h-6a4 4 0 0 1-4-4v-6"/><path d="M17 19v4M31 19v4M24 19v8h-2M17 32q7 5 14 0"/></svg>';

function lockIsShown() { return !!document.getElementById("lockScreen"); }
function lockShow() {
  if (lockIsShown() || !document.body) return;
  _lockFails = 0; _lockAutoDone = false;
  var el = document.createElement("div");
  el.id = "lockScreen"; el.className = "lock-screen"; el.setAttribute("role", "dialog"); el.setAttribute("aria-modal", "true"); el.setAttribute("aria-labelledby", "lockT");
  el.innerHTML = '<img class="lock-logo" src="icons/icon-192.png" width="96" height="96" alt="">' +
    '<h1 class="lock-title" id="lockT">Godsmash</h1>' +
    '<p class="lock-sub">' + escapeHtml(t("lockedSub")) + '</p>' +
    '<button type="button" class="lock-unlock" id="lockUnlockBtn" onclick="lockUnlock()">' + LOCK_GLYPH + '<span>' + escapeHtml(t("lockUnlock")) + '</span></button>' +
    '<p class="lock-hint" id="lockHint" style="display:none">' + escapeHtml(t("lockTapHint")) + '</p>' +
    '<p class="lock-msg" id="lockMsg" role="status" aria-live="polite"></p>' +
    '<button type="button" class="lock-reset" id="lockResetBtn" style="display:none" onclick="lockResetSignIn()">' + escapeHtml(t("lockReset")) + '</button>' +
    '<button type="button" class="link-btn lock-out" onclick="lockSignOut()">' + escapeHtml(t("logout")) + '</button>';
  document.body.appendChild(el);
  document.body.classList.add("app-locked");
  // Everything else on the page can neither be tapped, focused nor read by a screen reader
  _lockInerted = [];
  for (var i = 0; i < document.body.children.length; i++) {
    var c = document.body.children[i];
    if (c === el || c.tagName === "SCRIPT") continue;
    _lockInerted.push({ el: c, inert: c.hasAttribute("inert"), hid: c.getAttribute("aria-hidden") });
    c.setAttribute("inert", ""); c.setAttribute("aria-hidden", "true");
  }
  var b = document.getElementById("lockUnlockBtn"); if (b) b.focus();
  lockAutoSchedule();
}
function lockHide() {
  if (_lockAutoTimer) { clearTimeout(_lockAutoTimer); _lockAutoTimer = null; }
  var el = document.getElementById("lockScreen"); if (el) el.remove();
  document.body.classList.remove("app-locked");
  _lockInerted.forEach(function (r) {
    if (!r.inert) r.el.removeAttribute("inert");
    if (r.hid === null) r.el.removeAttribute("aria-hidden"); else r.el.setAttribute("aria-hidden", r.hid);
  });
  _lockInerted = []; _lockFails = 0; _lockHiddenAt = null;
}
function _lockMsg(txt, errName) {
  var m = document.getElementById("lockMsg"); if (!m) return;
  m.textContent = txt || "";
  if (txt && errName) { var s = document.createElement("small"); s.className = "lock-errname"; s.textContent = errName; m.appendChild(s); }
}
/** v282: try Face ID once without a tap, only while the page is visible. Fails silently (iOS may refuse without a gesture). */
function lockAutoSchedule() {
  if (_lockAutoDone || _lockAutoTimer || !lockIsShown()) return;
  if (document.visibilityState !== "visible") return;   // retried by visibilitychange
  _lockAutoTimer = setTimeout(function () {
    _lockAutoTimer = null;
    if (_lockAutoDone || !lockIsShown() || _lockBusy || document.visibilityState !== "visible") return;
    _lockAutoDone = true;   // one per lock show, whatever the result
    var lock = lockLoad();
    if (!lock) { lockHide(); return; }
    lockAsk(lock, function () { lockHide(); }, function () {
      // Silent: no message, not counted. Just show the hint under the button.
      var h = document.getElementById("lockHint"); if (h) h.style.display = "";
    });
  }, LOCK_AUTO_MS);
}

function lockUnlock() {
  var lock = lockLoad();
  if (!lock) { lockHide(); return; }
  if (_lockBusy) return;
  _lockMsg("");
  _lockAutoDone = true;   // a tap replaces any pending automatic try
  if (_lockAutoTimer) { clearTimeout(_lockAutoTimer); _lockAutoTimer = null; }
  lockAsk(lock, function () { lockHide(); }, function (e) {
    _lockFails++;   // taps only: the automatic try never gets here
    _lockMsg(_lockErrText(e), _lockErrName(e));
    // A credential deleted from the phone also ends as NotAllowedError: after 2 misses offer the way out
    if (_lockFails >= 2) { var r = document.getElementById("lockResetBtn"); if (r) r.style.display = ""; }
    var b = document.getElementById("lockUnlockBtn"); if (b) b.focus();
  });
}
function lockSignOut() {
  askYes(t("confirmSignOut"), function () { lockClear(); lockHide(); logoutUser(); }, { kind: "warn", yes: t("logout") });
}
function lockResetSignIn() {
  askYes(t("lockResetAsk"), function () { lockClear(); lockHide(); logoutUser(); }, { kind: "warn", yes: t("lockResetYes") });
}

/* ---------- Wiring ---------- */
/** Called by auth.js on every sign-in state: a signed-out device or another person drops the old lock */
function lockOnAuth(user) {
  var lock = lockLoad();
  if (lock && !lockApplies(lock, user && user.uid)) { lockClear(); lockHide(); }
}

function lockInit() {
  // Cold start: a stored lock shows the screen at once, before sign-in has even answered (opaque, nothing private drawn yet)
  if (lockLoad()) lockShow();
  document.addEventListener("visibilitychange", function () {
    if (_lockBusy) return;   // the Face ID sheet itself
    if (document.visibilityState === "hidden") { if (!lockIsShown()) _lockHiddenAt = Date.now(); return; }
    var lock = lockLoad();
    if (lockDue(lock, currentUser && currentUser.uid, _lockHiddenAt, Date.now())) lockShow();   // lockShow schedules the auto try
    else if (lockIsShown()) lockAutoSchedule();   // cold start that began hidden, or lock still up
  });
  // Focus stays on the lock screen (a toast or sheet opened behind it cannot take it)
  document.addEventListener("focusin", function (e) {
    var ls = document.getElementById("lockScreen");
    if (!ls || ls.contains(e.target) || (e.target.closest && e.target.closest("#askSheet"))) return;
    var b = document.getElementById("lockUnlockBtn"); if (b) b.focus();
  });
  var ok = false;
  try { ok = !!(window.PublicKeyCredential && PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable && window.isSecureContext); } catch (e) {}
  if (ok) PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable().then(function (v) { _lockAvail = !!v; _lockRedrawSettings(); }).catch(function () {});
}
// lockInit() is called from app.js just before initAuth() (escapeHtml and the rest are defined by then)
