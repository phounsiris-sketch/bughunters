/* ============================================================
   app.js — Entry point for the Godsmash badminton PWA
   ============================================================ */

// Palette for player avatars / chart colours
var COLORS = [
  "#4F46E5", // indigo
  "#059669", // emerald
  "#D97706", // amber
  "#DC2626", // red
  "#7C3AED", // violet
  "#0891B2", // cyan
  "#DB2777", // pink
  "#65A30D"  // lime
];

var currentTheme = (function () { try { return localStorage.getItem("theme"); } catch (e) { return null; } })() || "dark";   // blocked storage must not stop the app booting

/* Dark styles: [id, name key, swatch colours, header colour] */
var PALETTES = [
  ["navy", "palNavy", ["#060d1a", "#18304f", "#0d9488", "#4ade80"], "#0d9488"],
  ["violet", "palViolet", ["#110e1a", "#201a31", "#7c4dff", "#5eead4"], "#7c4dff"],
  ["court", "palCourt", ["#0a1220", "#14233d", "#1d5fd1", "#7dd3fc"], "#1d5fd1"],
  ["clean", "palClean", ["#121212", "#1f1f1f", "#3b74d9", "#6ee7b7"], "#3b74d9"],
  ["midnight", "palMidnight", ["#0c0e1c", "#1a1e38", "#5b4dff", "#1d6fe0"], "#5b4dff"]
];
/* Light styles: same shape. Mint is the original light look */
var LIGHT_PALETTES = [
  ["mint", "palMint", ["#e4eaf2", "#ffffff", "#0d9488", "#16a34a"], "#0d9488"],
  ["lilac", "palLilac", ["#ece8f6", "#ffffff", "#6d4aff", "#0d9488"], "#6d4aff"],
  ["sky", "palSky", ["#e3ecf8", "#ffffff", "#1d5fd1", "#0284c7"], "#1d5fd1"],
  ["paper", "palPaper", ["#ececec", "#ffffff", "#2f6fd6", "#059669"], "#2f6fd6"],
  ["sunrise", "palSunrise", ["#f6ede4", "#ffffff", "#ea580c", "#0d9488"], "#ea580c"]
];
function _savedPalette(key, list, fallback) {
  var v = null;
  try { v = localStorage.getItem(key); } catch (e) {}
  return list.some(function (p) { return p[0] === v; }) ? v : fallback;
}
var currentPalette = _savedPalette("palette", PALETTES, "navy");
var currentLightPalette = _savedPalette("paletteLight", LIGHT_PALETTES, "mint");

/* Special (gimmick) themes: a separate choice from the Dark / Light styles. Dark mode only.
   [id, name key, swatch colours, header colour, effect, effect count, date window "MM-DD".."MM-DD"] */
var SPECIALS = [
  ["halloween", "spHalloween", ["#120a2e", "#251650", "#c2410c", "#fdba74"], "#1b0f45", "bats", 3, ["10-20", "11-02"]],
  ["cny", "spCny", ["#2a0606", "#4f1010", "#b91c1c", "#fcd34d"], "#4a0a0a", "lanterns", 10, ["01-20", "02-25"]],
  ["orbs", "spOrbs", ["#06224d", "#104a98", "#c2410c", "#fbbf24"], "#0d3f8f", "orbs", 7, null],
  ["pirate", "spPirate", ["#071634", "#133573", "#dc2626", "#fbbf24"], "#0d2552", "waves", 3, null],
  ["reaper", "spReaper", ["#08080c", "#1b1b24", "#c2410c", "#fafafa"], "#121218", "butterflies", 5, null],
  ["doraemon", "spDoraemon", ["#082a5c", "#0f5bb5", "#e11d48", "#fde047"], "#0b4a9e", "sky", 6, null],
  ["valentine", "spValentine", ["#2b0a14", "#5c1228", "#e11d48", "#fecdd3"], "#4a0f20", "hearts", 14, ["02-07", "02-15"]],
  ["jujutsu", "spJujutsu", ["#07060f", "#1a1436", "#7c3aed", "#38bdf8"], "#0f0b22", "curse", 6, null]
];
var currentSpecial = _savedPalette("special", SPECIALS, "");

/** The animated background of a special theme (js/fx.js): a canvas behind the whole app */
function _fxLayer(sp) { if (!sp) { if (typeof fxStop === "function") fxStop(); } else if (typeof fxStart === "function") fxStart(sp[0]); }

/** Pick a special theme ("" = back to the normal styles). Specials are dark designs, so this switches to dark mode */
function setSpecial(id) {
  currentSpecial = id || "";
  if (id) currentTheme = "dark";
  try { localStorage.removeItem("godsmash_live_theme"); } catch (e) {}   // the live score follows the new theme
  try { localStorage.setItem("special", currentSpecial); if (id) localStorage.setItem("theme", "dark"); } catch (e) {}
  applyTheme();
  if (typeof renderSettings === "function") renderSettings();
  if (typeof refreshCurrentPage === "function") refreshCurrentPage("theme");
}

/** Decorations hang from the bottom edge of the app bar: publish its real height (it grows with the phone's top inset) */
function _syncHeaderVar() {
  var hd = document.querySelector(".app-header");
  if (hd) document.documentElement.style.setProperty("--hdr-h", hd.offsetHeight + "px");
}
window.addEventListener("resize", _syncHeaderVar);
window.addEventListener("load", _syncHeaderVar);

/** The app's own colours are final: tell the browser (meta + root) so OS dark mode / forced darkening never repaints them */
function _syncColorScheme(light) {
  var cs = light ? "only light" : "only dark";
  var m = document.querySelector('meta[name="color-scheme"]');
  if (m) m.setAttribute("content", cs);
  var sm = document.querySelector('meta[name="supported-color-schemes"]');
  if (sm) sm.setAttribute("content", light ? "light" : "dark");
  document.documentElement.setAttribute("data-theme", light ? "light" : "dark");
}

/** Apply theme + dark style to the page and the phone's status bar */
function applyTheme() {
  document.body.setAttribute("data-theme", currentTheme);
  document.body.setAttribute("data-palette", currentPalette);
  document.body.setAttribute("data-special", currentSpecial || "none");
  document.body.setAttribute("data-lpalette", currentLightPalette);
  var light = currentTheme === "light";
  var list = light ? LIGHT_PALETTES : PALETTES, id = light ? currentLightPalette : currentPalette;
  var pal = list.filter(function (p) { return p[0] === id; })[0] || list[0];
  var sp = !light && currentSpecial ? SPECIALS.filter(function (x) { return x[0] === currentSpecial; })[0] : null;
  _syncColorScheme(light);
  var meta = document.querySelector('meta[name="theme-color"]');
  if (meta) meta.setAttribute("content", sp ? sp[3] : pal[3]);
  _syncHeaderVar();
  _fxLayer(sp);
  var themeBtn = document.getElementById("themeBtn");
  if (themeBtn) themeBtn.innerHTML = icon(currentTheme === "dark" ? "sun" : "moon", 18);
}

/** Pick a style; a light style switches to light mode, a dark one to dark */
function setPalette(id) {
  var light = LIGHT_PALETTES.some(function (p) { return p[0] === id; });
  if (light) currentLightPalette = id; else currentPalette = id;
  currentTheme = light ? "light" : "dark";
  if (currentSpecial) { currentSpecial = ""; try { localStorage.setItem("special", ""); } catch (e) {} }   // v287: picking a style turns a special look off
  try { localStorage.setItem(light ? "paletteLight" : "palette", id); localStorage.setItem("theme", currentTheme); } catch (e) {}
  applyTheme();
  if (typeof renderSettings === "function") renderSettings();
  if (typeof _renderDashboard === "function" && typeof currentPage !== "undefined" && currentPage === "dashboard") _renderDashboard();
}

/**
 * Toggle between dark and light themes
 */
function toggleTheme() {
  currentTheme = (currentTheme === "dark") ? "light" : "dark";
  try { localStorage.setItem("theme", currentTheme); } catch (e) {}
  applyTheme();
  if (typeof currentPage !== "undefined" && (currentPage === "settings" || currentPage === "profile") && typeof renderSettings === "function") renderSettings();
}

/**
 * Show a brief toast notification
 */
function showToast(msg) {
  var toast = document.getElementById("toast");
  if (!toast) return;

  // A trailing ✔ becomes the Solar check icon
  var ok = /\s*\u2714\uFE0F?$/.test(msg);
  toast.innerHTML = escapeHtml(String(msg).replace(/\s*\u2714\uFE0F?$/, "")) + (ok ? " " + icon("check", 16) : "");
  toast.classList.add("show");

  setTimeout(function () {
    toast.classList.remove("show");
  }, 2000);
}

// ── Modal helpers ──────────────────────────────────────────
// Callers fill #modalTitle / #modalBody, set `modalCallback`, then call
// openModal(). The callback closes the modal itself when it succeeds, so
// validation errors keep the form open.

var modalCallback = null;

var _modalOpener = null;   // the control that opened the dialog: focus goes back to it when it closes
function openModal() {
  var overlay = document.getElementById("modal");
  if (overlay && !overlay.classList.contains("active")) _modalOpener = document.activeElement;
  if (overlay) overlay.classList.add("active");
  // v279: on touch devices never auto-focus a text field (iOS zooms the page); desktop keeps focus-in
  var coarse = typeof matchMedia === "function" && matchMedia("(pointer: coarse)").matches;
  var first = document.querySelector(coarse ? "#modalBody button" : "#modalBody input, #modalBody select, #modalBody textarea, #modalBody button");
  if (first) setTimeout(function () { first.focus(); }, 50);
}

function closeModal() {
  var overlay = document.getElementById("modal");
  if (overlay) overlay.classList.remove("active");
  if (_modalOpener && _modalOpener.focus && document.body.contains(_modalOpener)) { try { _modalOpener.focus(); } catch (e) {} }
  _modalOpener = null;
  var ok = document.getElementById("modalConfirmBtn"); if (ok) { ok.style.display = ""; ok.textContent = t("save"); }
  modalCallback = null;
}

function modalConfirm() {
  if (typeof modalCallback === "function") {
    modalCallback();
  } else {
    closeModal();
  }
}

// ── Utility ────────────────────────────────────────────────

/** Safe inside onclick='fn(\'...\')': ids are letters, digits, _ and - only (anything else is dropped) */
/** Run a stored action string such as "showSessionDetail('abc')" or "publicTab='buddies';showPage('public')" without eval:
    only calls of existing global functions with simple quoted or numeric arguments (and the one allowed assignment) are run */
function runAction(src) {
  String(src || "").split(";").forEach(function (st) {
    st = st.trim(); if (!st) return;
    var m = /^([A-Za-z_$][\w$]*)\((.*)\)$/.exec(st), a = /^(publicTab)\s*=\s*'([A-Za-z0-9_\-]*)'$/.exec(st);
    if (a) { window[a[1]] = a[2]; return; }
    if (!m || typeof window[m[1]] !== "function") return;
    var args = [], ok = true;
    if (m[2].trim()) m[2].split(",").forEach(function (x) {
      x = x.trim();
      if (/^'[A-Za-z0-9_\-]*'$/.test(x)) args.push(x.slice(1, -1));
      else if (/^-?\d+$/.test(x)) args.push(+x);
      else ok = false;
    });
    if (ok) window[m[1]].apply(null, args);
  });
}
/** A value that is safe inside a class name or id (letters, digits, - and _ only) */
function cssId(v) { return String(v === null || v === undefined ? "" : v).replace(/[^A-Za-z0-9_\-]/g, ""); }
function jsq(v) { return String(v === null || v === undefined ? "" : v).replace(/[^A-Za-z0-9_\-]/g, ""); }

/** A URL that is safe to put in src="...": an image data URL, an img:<id> reference or an http(s) address; "" otherwise */
function safeUrl(v) {
  v = String(v || "");
  if (/^data:image\/(jpeg|png|webp|gif);base64,[A-Za-z0-9+\/=]+$/.test(v)) return v;
  if (/^img:[A-Za-z0-9_\-]{1,60}$/.test(v)) return v;
  if (/^https?:\/\/[^\s"'<>`\\]+$/.test(v)) return v;
  return "";
}

/**
 * Escape HTML special characters to prevent XSS
 */
function escapeHtml(text) {
  if (text === null || text === undefined) return "";
  return String(text)
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

// ── Money (all amounts are whole Lao kip, LAK) ─────────────

var CURRENCY = "\u20AD"; // ₭ — Lao kip (each group can pick LAK, THB or USD)

/** Symbol of the current group's currency */
function curSymbol() {
  return typeof GROUPS_ON !== "undefined" && GROUPS_ON && typeof groupCurrency === "function" ? CURRENCIES[groupCurrency()].symbol : CURRENCY;
}

/** Exact amount with thousands separators: 206000 → "206,000 ₭" */
function fmtLAK(n) {
  var v = Math.round(n || 0);
  if (v === 0) v = 0;                       // never "-0"
  return v.toLocaleString("en-US") + " " + curSymbol();
}

/** Short form for summaries only: 930000 → "930K ₭", 1250000 → "1.25M ₭" */
function fmtShort(n) {
  var v = Math.round(n || 0);
  var a = Math.abs(v);
  var out;
  if (a >= 1e9 - 5e6) out = (v / 1e9).toFixed(2).replace(/\.?0+$/, "") + "B";
  else if (a >= 1e6 - 5e2 * 1 && Math.round(a / 1e3) >= 1000) out = (v / 1e6).toFixed(2).replace(/\.?0+$/, "") + "M";   // 999,950 is "1M", never "1000K"
  else if (a >= 1e6) out = (v / 1e6).toFixed(2).replace(/\.?0+$/, "") + "M";
  else if (a >= 1e3) out = (v / 1e3).toFixed(1).replace(/\.0$/, "") + "K";
  else out = String(v);
  return out + " " + curSymbol();
}

/** "200,000" → 200000 */
function parseMoney(str) {
  var x = String(str || "").replace(/[^0-9.]/g, "");
  // "1.234.567" or "1.234": dots are thousands separators (kip has no decimals)
  if ((x.match(/\./g) || []).length > 1 || /^\d{1,3}\.\d{3}$/.test(x)) x = x.replace(/\./g, "");
  var n = parseFloat(x);
  return isNaN(n) ? 0 : n;
}

/** Text input that shows thousands separators while typing */
function moneyInput(id, value, oninput) {
  return '<input type="text" inputmode="numeric" autocomplete="off" class="form-input money-input"' +
    (id ? ' id="' + id + '"' : '') +
    ' value="' + (value ? Math.round(value).toLocaleString("en-US") : '') + '" placeholder="0"' +
    ' oninput="formatMoneyInput(this);' + (oninput || '') + '">';
}

/** Re-insert separators and keep the caret after the same digit */
function formatMoneyInput(el) {
  var caret = el.selectionStart || 0;
  var digitsBefore = el.value.slice(0, caret).replace(/[^0-9]/g, "").length;
  var digits = el.value.replace(/[^0-9]/g, "").replace(/^0+(?=\d)/, "");
  var formatted = digits ? Number(digits).toLocaleString("en-US") : "";
  el.value = formatted;
  var pos = 0, seen = 0;
  while (pos < formatted.length && seen < digitsBefore) {
    if (/[0-9]/.test(formatted[pos])) seen++;
    pos++;
  }
  try { el.setSelectionRange(pos, pos); } catch (e) {}
}

/* ---------- Dates in the current language (browsers often lack Lao) ---------- */
var _MONTHS = {
  en: ["January","February","March","April","May","June","July","August","September","October","November","December"],
  la: ["ມັງກອນ","ກຸມພາ","ມີນາ","ເມສາ","ພຶດສະພາ","ມິຖຸນາ","ກໍລະກົດ","ສິງຫາ","ກັນຍາ","ຕຸລາ","ພະຈິກ","ທັນວາ"]
};
var _WEEKDAYS = {   // Sunday first, like Date.getDay()
  en: ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"],
  la: ["ອາທິດ","ຈັນ","ອັງຄານ","ພຸດ","ພະຫັດ","ສຸກ","ເສົາ"]
};
var _WEEKDAYS_NARROW = { en: ["S","M","T","W","T","F","S"], la: ["ອາ","ຈ","ອ","ພ","ພຫ","ສຸ","ສ"] };
function _dl() { return currentLang === "la" ? "la" : "en"; }
/** Short month: "Oct" / "ຕຸລາ" */
function monthShort(m) { return _dl() === "la" ? _MONTHS.la[m] : _MONTHS.en[m].slice(0, 3); }
/** "October 2026" / "ຕຸລາ 2026" */
function monthYear(y, m) { return _MONTHS[_dl()][m] + " " + y; }
function weekdayShort(wd) { return _WEEKDAYS[_dl()][wd]; }
function weekdayNarrow(wd) { return _WEEKDAYS_NARROW[_dl()][wd]; }
/** Hours: "2h" / "2 ຊມ" */
function fmtHours(n) { return n + t("hShort"); }

/** "2026-10-01" → "1 Oct 2026" / "1 ຕຸລາ 2026" */
function fmtDate(iso) {
  if (!iso) return "";
  var d = new Date(iso + "T00:00:00");
  if (isNaN(d.getTime())) return iso;
  return d.getDate() + " " + monthShort(d.getMonth()) + " " + d.getFullYear();
}

/** Same colour for the same person everywhere */
function colorFor(uid) {
  var h = 0;
  uid = String(uid || "");
  for (var i = 0; i < uid.length; i++) h = (h * 31 + uid.charCodeAt(i)) >>> 0;
  return COLORS[h % COLORS.length];
}

/** Profile photo if the player has one, otherwise a coloured initial */
/** Photo frames (v226): a ring round the photo that a person picks in Profile. Only these words are accepted. */
var AVATAR_FRAMES = ["gold", "court", "neon", "dash"];   // dash = Court dashes (v230)
var _FRAME_SHUTTLE = '<svg viewBox="0 0 24 24" aria-hidden="true"><g transform="rotate(32 12 12)"><path d="M8.6 15.8 4.6 3.9Q12 1.6 19.4 3.9L15.4 15.8Z" fill="#f8fafc" stroke="#64748b" stroke-width="1" stroke-linejoin="round"/><path d="M5.6 6.9Q12 8.6 18.4 6.9" fill="none" stroke="#f97316" stroke-width="1.4" stroke-linecap="round"/><circle cx="12" cy="18.1" r="3.3" fill="#f59e0b" stroke="#b45309" stroke-width=".9"/></g></svg>';
/** The photo (or the first letter); frame: undefined = the person's own frame, "" = none, or one of AVATAR_FRAMES (used by the chooser) */
function avatarHtml(uid, size, frame) {
  size = size || 32;
  var u = typeof dbFindById === "function" ? findUser(uid) : null;
  var style = 'width:' + size + 'px;height:' + size + 'px;font-size:' + Math.round(size * 0.42) + 'px';
  var inner = null;
  if (u && u.avatarUrl) {
    var av = safeUrl(u.avatarUrl);
    if (av && av.indexOf("img:") !== 0) inner = '<img class="person-avatar" src="' + escapeHtml(av) + '" alt="" style="' + style + '">';
  }
  if (inner === null) {
    var name = typeof plainUserName === "function" ? plainUserName(u) : (u && u.displayName) || "?";
    if (typeof lsMockName === "function" && lsMockName(uid)) name = lsMockName(uid).replace(/\D/g, "") || "?";   // v278: practice players show their number
    inner = '<div class="person-avatar" style="background:' + colorFor(uid) + ';' + style + '">' + escapeHtml(name.charAt(0).toUpperCase()) + '</div>';
  }
  var fr = frame === undefined ? (u && u.frame) : frame;
  if (AVATAR_FRAMES.indexOf(fr) < 0 || size < 22) return inner;
  var r = Math.max(2, Math.round(size * 0.075));
  return '<span class="avf f-' + fr + (size >= 56 ? ' big' : '') + '" style="--s:' + size + 'px;--r:' + r + 'px"><span class="in">' + inner + '</span>' +
    (fr === "court" && size >= 56 ? '<span class="sb">' + _FRAME_SHUTTLE + '</span>' : '') + '</span>';
}

/* ---------- Phone numbers: Lao mobile, +856 20 + 8 digits ---------- */
var PHONE_PREFIX = "+856 20";

/* ---------- Time ranges ("18:00–21:00") ---------- */
function fmtTimeRange(from, to) { return from ? from + (to ? "\u2013" + to : "") : ""; }
/** Two time boxes, from – to. onFrom / onTo are onchange code using this.value. */
function timeRangeHtml(from, to, onFrom, onTo) {
  return '<div class="time-range"><input type="time" class="form-input" step="900" aria-label="' + t("timeFrom") + '" value="' + escapeHtml(from || "") + '" onchange="' + onFrom + '">' +
    '<span class="time-range-dash">\u2013</span><input type="time" class="form-input" step="900" aria-label="' + t("timeTo") + '" value="' + escapeHtml(to || "") + '" onchange="' + onTo + '"></div>';
}
function timeRangeOk(from, to) { return !from || !to || to > from; }

/** The 8 local digits of a stored number ("+8562055551234", "020 5555 1234" → "55551234") */
function phoneDigits(v) {
  var d = String(v || "").replace(/\D/g, "");
  if (d.indexOf("856") === 0) d = d.slice(3);
  if (d.charAt(0) === "0") d = d.slice(1);
  if (d.indexOf("20") === 0 && d.length > 8) d = d.slice(2);
  return d.slice(-8);
}

/** "+856 20 5555 1234" for display */
function fmtPhone(v) {
  var d = phoneDigits(v);
  return d ? PHONE_PREFIX + " " + d.slice(0, 4) + " " + d.slice(4) : "";
}

/** Input with the fixed +856 20 prefix that only takes 8 digits */
function phoneInputHtml(id, value) {
  return '<div class="phone-field"><span class="phone-prefix">' + PHONE_PREFIX + '</span>' +
    '<input class="form-input" id="' + id + '" type="tel" inputmode="numeric" maxlength="8" autocomplete="tel-local" placeholder="xxxxxxxx"' +
    ' value="' + phoneDigits(value) + '" oninput="this.value=this.value.replace(/\\D/g,\'\').slice(0,8)"></div>';
}

/** Read a phone input: { ok, value } — value is "+85620xxxxxxxx" or null when empty */
function readPhone(id) {
  var el = document.getElementById(id);
  var d = el ? el.value.replace(/\D/g, "") : "";
  if (!d) return { ok: true, value: null };
  if (d.length !== 8) return { ok: false, value: null };
  return { ok: true, value: "+85620" + d };
}

/** Avatar that opens the full photo when tapped (if the person has one) */
function avatarZoomHtml(uid, size) {
  var u = typeof dbFindById === "function" ? findUser(uid) : null;
  if (!u || !u.avatarUrl) return avatarHtml(uid, size);
  return '<span class="avatar-zoom" role="button" aria-label="' + t("viewPhoto") + '" onclick="openImage(findUser(\'' + jsq(uid) + '\').avatarUrl)">' + avatarHtml(uid, size) + '</span>';
}

/** Latest first: by play date + time, then by creation time */
function byLatest(getDate) {
  return function (a, b) {
    var da = getDate(a), db = getDate(b);
    if (da !== db) return db.localeCompare(da);
    var ca = a.createdAt && a.createdAt.toDate ? a.createdAt.toDate().getTime() : 0;
    var cb = b.createdAt && b.createdAt.toDate ? b.createdAt.toDate().getTime() : 0;
    return cb - ca;
  };
}

/** Status + month filter row. statusOpts: [[value, label]], months: ["2026-10", …] */
function filterBarHtml(statusOpts, statusVal, months, monthVal, onStatus, onMonth) {
  var html = '<div class="filter-bar"><div class="form-group"><select class="form-select" onchange="' + onStatus + '(this.value)">';
  statusOpts.forEach(function (o) {
    html += '<option value="' + o[0] + '"' + (o[0] === statusVal ? ' selected' : '') + '>' + o[1] + '</option>';
  });
  html += '</select></div><div class="form-group"><select class="form-select" onchange="' + onMonth + '(this.value)">';
  html += '<option value="">' + t("allDates") + '</option>';
  months.forEach(function (m) {
    html += '<option value="' + m + '"' + (m === monthVal ? ' selected' : '') + '>' + _monthName(m) + '</option>';
  });
  return html + '</select></div></div>';
}

function _monthName(ym) {
  var p = ym.split("-");
  return monthYear(parseInt(p[0], 10), parseInt(p[1], 10) - 1);
}

/** Distinct "YYYY-MM" values, newest first */
function monthsOf(items, getDate) {
  var seen = {};
  items.forEach(function (x) { var d = getDate(x); if (d) seen[d.slice(0, 7)] = true; });
  return Object.keys(seen).sort().reverse();
}

/** Re-render whatever page is showing (after data or language changes).
    A burst of snapshots (several listeners firing together) redraws once: the first call runs now, the rest are folded into one call a moment later. */
var _rcpLast = 0, _rcpTimer = null, _rcpReasons = {};
function refreshCurrentPage(reason) {
  var now = Date.now();
  if (now - _rcpLast < 150) {
    _rcpReasons[reason || ""] = 1;
    if (!_rcpTimer) _rcpTimer = setTimeout(function () {
      var rs = Object.keys(_rcpReasons); _rcpReasons = {}; _rcpTimer = null; _rcpLast = Date.now();
      rs.forEach(function (r) { _refreshCurrentPageNow(r || undefined); });
    }, 160);
    return;
  }
  _rcpLast = now;
  _refreshCurrentPageNow(reason);
}
function _refreshCurrentPageNow(reason) {
  if (!currentUser) return;
  if (typeof updateNotifications === "function") updateNotifications();
  if (typeof pbRefresh === "function") pbRefresh();
  if ((currentPage === "settings" || currentPage === "profile" || currentPage === "profile-sub" || currentPage === "config") && typeof renderSettings === "function") {
    renderSettings();
  } else if (currentPage === "user" && typeof loadUserProfile === "function") {
    loadUserProfile();
  } else if (currentPage === "polls" && typeof renderPolls === "function") {
    renderPolls(lastPolls);
  } else if (currentPage === "poll-create" && reason === "courts" && typeof renderPollCreateForm === "function") {
    renderPollCreateForm();
  } else if (currentPage === "session-create" && (reason === "courts" || reason === "users") && typeof renderSessionCreateForm === "function") {
    renderSessionCreateForm();
  } else if (currentPage === "sessions" && typeof renderSessionsList === "function") {
    renderSessionsList(lastSessions);
  } else if (currentPage === "payments" && typeof renderPayments === "function") {
    renderPayments();
  } else if (currentPage === "home" && typeof renderHome === "function") {
    renderHome();
  } else if (currentPage === "games" && typeof renderGames === "function") {
    renderGames();
  } else if (currentPage === "dashboard" && typeof _renderDashboard === "function") {
    _renderDashboard();
  } else if (currentPage === "health" && typeof renderHealthPage === "function") {
    renderHealthPage();
  } else if (currentPage === "workout" && typeof renderWorkoutPage === "function") {
    renderWorkoutPage();
  } else if (currentPage === "stats" && typeof renderStats === "function") {
    renderStats();
  } else if (currentPage === "public" && /^(courts|restaurants)$/.test(reason) && typeof renderPublic === "function") {
    renderPublic();   // a new / edited court or restaurant shows on the maps
  } else if (currentPage === "matches-all" && typeof renderMatchesAll === "function") {
    renderMatchesAll();
  } else if (currentPage === "matches" && typeof renderMatchesPage === "function") {
    renderMatchesPage();
  } else if (currentPage === "session-detail" && reason !== "form" && typeof refreshSessionDetail === "function") {
    // New / edited courts, brands or players show up in an open cost form too
    if (typeof sessionEditing !== "undefined" && sessionEditing && edit && /^(courts|shuttlecocks|users|restaurants|reviews)$/.test(reason)) {
      var court = findCourt(edit.courtId);
      if (court) edit.pricePerHour = courtPrice(court);
      renderEditForm();
    } else {
      refreshSessionDetail();
    }
  }
}

// ── Initialisation ─────────────────────────────────────────

function initApp() {
  // Apply saved theme
  applyTheme();

  // Apply translations
  if (typeof applyI18n === "function") {
    applyI18n();
  }

  // One shared listener per reference collection
  dbStartCache(function (key) {
    if (key === "users") syncMyPerms();
    refreshCurrentPage(key);
  });
}

// ── Service Worker ─────────────────────────────────────────

var APP_VERSION = "v288"; // keep in step with CACHE_NAME in sw.js

// A new version took over (v232): reload once so the page runs the new code too, but only when nothing is being typed or open.
// Otherwise a slim "Update ready, tap to reload" bar waits for the person. The very first install (no worker before) needs no reload.
/** True only inside the Capacitor native shell (Android APK); false for every web user. */
function isNativeApp() {
  try { return !!(window.Capacitor && window.Capacitor.isNativePlatform && window.Capacitor.isNativePlatform()); } catch (e) { return false; }
}

function _appBusy() {
  var a = document.activeElement, tag = a && a.tagName ? a.tagName.toLowerCase() : "";
  if (tag === "input" || tag === "textarea" || tag === "select" || (a && a.isContentEditable)) return true;
  var modal = document.getElementById("modal");
  if (modal && modal.classList.contains("active")) return true;
  return !!(document.getElementById("tnScreen") || document.getElementById("askSheet") || document.getElementById("shareSheet") || document.querySelector(".sheet-wrap"));
}
function swUpdateBar() {
  if (document.getElementById("swUpdate")) return;
  var bar = document.createElement("div");
  bar.id = "swUpdate"; bar.className = "sw-update"; bar.setAttribute("role", "status");
  bar.innerHTML = '<span>' + escapeHtml(t("updateReady")) + '</span><button type="button" class="sw-reload">' + escapeHtml(t("updateReload")) + '</button>' +
    '<button type="button" class="sw-x" aria-label="' + escapeHtml(t("dbDismiss")) + '">\u00D7</button>';
  bar.querySelector(".sw-reload").onclick = function () { window.location.reload(); };
  bar.querySelector(".sw-x").onclick = function () { bar.remove(); };
  document.body.appendChild(bar);
}
var _swReloaded = false;
function swControllerChanged(hadController) {
  if (!hadController || _swReloaded) return;
  if (_appBusy()) { swUpdateBar(); return; }
  _swReloaded = true;
  window.location.reload();
}
if ("serviceWorker" in navigator) {
  var _swHad = !!navigator.serviceWorker.controller;
  navigator.serviceWorker.addEventListener("controllerchange", function () { swControllerChanged(_swHad); _swHad = true; });
}

if ("serviceWorker" in navigator) {
  window.addEventListener("load", function () {
    if (isNativeApp()) return; // Capacitor APK: assets ship inside the app, no service worker
    navigator.serviceWorker.register("./sw.js")
      .then(function (reg) {
        // Always look for a newer version (home-screen apps rarely do on their own)
        reg.update();
        document.addEventListener("visibilitychange", function () {
          if (document.visibilityState === "visible") reg.update();
        });
      })
      .catch(function (err) {
        console.warn("SW registration failed:", err);
      });
  });
}

// ── Boot ───────────────────────────────────────────────────

// Static icons in the page shell (nav, back button)
function fillStaticIcons(root) {
  var els = (root || document).querySelectorAll("[data-icon]");
  for (var i = 0; i < els.length; i++) {
    var nm = els[i].getAttribute("data-icon"), sz = parseInt(els[i].getAttribute("data-size"), 10) || 18;
    // data-plain marks a bottom bar button: it always draws the Menu icons pack (v272)
    if (els[i].hasAttribute("data-plain")) {
      els[i].innerHTML = navIconHtml(nm, sz);
      els[i].classList.add("nav-rich");
    } else els[i].innerHTML = icon(nm, sz);
  }
}
fillStaticIcons();

// Theme + language on the sign-in screen too
applyTheme();
if (typeof applyI18n === "function") applyI18n();

// Splash follows the saved theme / language
var _splashSub = document.getElementById("splashSub");
if (_splashSub && typeof t === "function") _splashSub.textContent = t("headerSub");
// Never leave someone stuck on the splash (e.g. offline at first start)
setTimeout(function () { if (typeof hideSplash === "function") hideSplash(); }, 8000);

/* Keyboard and screen-reader access: anything that has an inline onclick but is not a real control
   (a div, a span, an img) becomes focusable, is announced as a button, and Enter / Space press it. */
(function () {
  var REAL = /^(BUTTON|A|INPUT|SELECT|TEXTAREA|SUMMARY|LABEL|OPTION)$/;
  var SKIP = /(^|\s)(modal-overlay|image-viewer|ls-scrim|notif-panel|lg-sheet)(\s|$)/;
  function fix(el) {
    if (!el || el.nodeType !== 1) return;
    if (el.hasAttribute("onclick") && !REAL.test(el.tagName) && !el.hasAttribute("tabindex") && !el.hasAttribute("data-nokb") && !SKIP.test(el.className || "")) {
      el.setAttribute("tabindex", "0");
      if (!el.hasAttribute("role")) el.setAttribute("role", "button");
      if (el.tagName === "IMG" && !el.hasAttribute("aria-label")) el.setAttribute("aria-label", typeof t === "function" ? t("viewPhoto") : "Photo");
    }
    var kids = el.querySelectorAll ? el.querySelectorAll("[onclick]") : [];
    for (var i = 0; i < kids.length; i++) fix(kids[i]);
    bindLabels(el);
  }
  // A <label> with no `for`: point it at the next field in the same group (tap the text, focus the field; screen readers read it)
  var _lid = 0;
  function bindLabels(root) {
    if (!root.querySelectorAll) return;
    var labels = root.querySelectorAll("label.form-label:not([for])");
    for (var j = 0; j < labels.length; j++) {
      var lb = labels[j], f = null, n = lb.nextElementSibling;
      while (n && !f) { f = n.matches && n.matches("input, select, textarea") ? n : (n.querySelector ? n.querySelector("input, select, textarea") : null); n = n.nextElementSibling; }
      if (!f && lb.parentNode) f = lb.parentNode.querySelector("input, select, textarea");
      if (!f) continue;
      if (!f.id) f.id = "fld" + (++_lid) + "_" + Date.now().toString(36);
      lb.setAttribute("for", f.id);
    }
    var heads = root.querySelectorAll(".card-title:not([role]), .me-title:not([role]), .settings-section:not([role]), .modal-title:not([role])");
    for (var h = 0; h < heads.length; h++) { heads[h].setAttribute("role", "heading"); heads[h].setAttribute("aria-level", heads[h].classList.contains("me-title") || heads[h].classList.contains("modal-title") ? "1" : "2"); }
  }
  new MutationObserver(function (list) {
    list.forEach(function (m) { for (var i = 0; i < m.addedNodes.length; i++) fix(m.addedNodes[i]); });
  }).observe(document.body, { childList: true, subtree: true });
  document.addEventListener("keydown", function (e) {
    if (e.key !== "Enter" && e.key !== " ") return;
    var el = e.target;
    if (!el || !el.hasAttribute || !el.hasAttribute("onclick") || REAL.test(el.tagName) || el.isContentEditable) return;
    e.preventDefault();
    el.click();
  });
  fix(document.body);
})();

// The app lock covers the page from the very first frame when this device has one (v280)
if (typeof lockInit === "function") lockInit();

// initAuth is defined in auth.js (loaded before app.js)
initAuth();
