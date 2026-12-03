/* ============================================================
   livescore.js — count a game live, then save it as a normal game
   One phone counts. Rules (shuttle rally scoring): a game ends at 21 with a
   2-point lead; if it stays close it ends when a team reaches the cap
   (maxPoints(): 30 or 31 — the group's setting). The team that scores serves.
   Left half of a team = minus, right half = plus.
   The score lives on this phone (localStorage) until the game is saved, so
   a refresh or a phone call does not lose it. A saved game is exactly what
   "Add game score" saves (one document in `matches`).
   Depends on: stats.js (maxPoints, scoreProblem, _canAddGames, byNameAZ,
               withGroup), ui.js (personHtml), sessions.js (lastSessions)
   ============================================================ */

var LS_KEY = "godsmash_live_v1";
var LS_THEME_KEY = "godsmash_live_theme";
/** name, team A (from, to), team B (from, to) */
var LS_THEMES = [
  ["Classic", "#e2554f", "#ef7a73", "#4f86f0", "#7aa2f5"],
  ["Sunset", "#f97316", "#fb923c", "#7c3aed", "#a78bfa"],
  ["Forest", "#16a34a", "#4ade80", "#0f766e", "#2dd4bf"],
  ["Ocean", "#0891b2", "#22d3ee", "#4338ca", "#818cf8"],
  ["Night", "#db2777", "#f472b6", "#1e293b", "#475569"],
  ["Royal", "#ca8a04", "#facc15", "#1e3a8a", "#3b82f6"],
  ["Halloween", "#ea580c", "#fb923c", "#4c1d95", "#7c3aed"],
  ["Christmas", "#b91c1c", "#ef4444", "#166534", "#22c55e"],
  ["Chinese New Year", "#dc2626", "#f87171", "#b45309", "#fcd34d"],
  ["Arcade", "#c026d3", "#e879f9", "#0891b2", "#22d3ee"],
  ["Ninja Village", "#ea580c", "#fb923c", "#1e3a8a", "#3b82f6"],
  ["Dragon Orbs", "#d97706", "#fcd34d", "#1d4ed8", "#60a5fa"],
  ["Pirate Seas", "#dc2626", "#f87171", "#1d4ed8", "#fbbf24"],
  ["Soul Reaper", "#ea580c", "#fb923c", "#18181b", "#52525b"],
  ["Kitty Pink", "#db2777", "#f9a8d4", "#9d174d", "#f472b6"],
  ["Sky Pocket", "#0284c7", "#38bdf8", "#dc2626", "#fbbf24"],
  ["Valentine", "#e11d48", "#fb7185", "#9f1239", "#fda4af"],
  ["Cursed Night", "#6d28d9", "#a78bfa", "#0369a1", "#38bdf8"]
];
/** A special theme gives the live score its own team colours, until the player picks one by hand */
var LS_SPECIAL_IDX = { halloween: 6, cny: 8, orbs: 11, pirate: 12, reaper: 13, doraemon: 15, valentine: 16, jujutsu: 17 };
/* v287: without a special theme the team colours follow the app palette: [name, A from, A to, B from, B to] per dark palette and per light palette */
var LS_PALETTE_TEAMS = {
  navy: ["Navy", "#0d9488", "#2dd4bf", "#ea580c", "#fb923c"], mint: ["Mint", "#0d9488", "#2dd4bf", "#ea580c", "#fb923c"],
  violet: ["Violet", "#7c4dff", "#a78bfa", "#0d9488", "#5eead4"], lilac: ["Lilac", "#7c4dff", "#a78bfa", "#0d9488", "#5eead4"],
  court: ["Court", "#1d5fd1", "#60a5fa", "#d97706", "#fbbf24"], sky: ["Sky", "#1d5fd1", "#60a5fa", "#d97706", "#fbbf24"],
  clean: ["Clean", "#3b74d9", "#7aa2f5", "#059669", "#34d399"], paper: ["Paper", "#3b74d9", "#7aa2f5", "#059669", "#34d399"],
  midnight: ["Midnight", "#5b4dff", "#8b80ff", "#db2777", "#f472b6"], sunrise: ["Sunrise", "#ea580c", "#fb923c", "#0d9488", "#2dd4bf"]
};
var LS_START_POINTS = 21;
try { localStorage.removeItem("godsmash_live_theme"); } catch (e) {}   // v287: the hand-picked live colour is gone, the live score follows the theme

var live = null;          // the running game, or null
var liveMode = "count";   // setup | count | settings | menu | players (v286)
var _wakeLock = null;

/* ---------- Rules (pure; tested without a screen) ---------- */

/** Is the game over? { done, winner: "A"|"B"|null } */
function lsOver(a, b, cap) {
  var hi = Math.max(a, b), lo = Math.min(a, b);
  var done = (hi >= LS_START_POINTS && hi - lo >= 2) || hi >= cap;
  return { done: done, winner: done ? (a > b ? "A" : "B") : null };
}

/** Which team is one point from winning ("A", "B", or null) */
function lsGamePoint(a, b, cap) {
  if (lsOver(a, b, cap).done) return null;
  if (lsOver(a + 1, b, cap).done && a >= b) return "A";
  if (lsOver(a, b + 1, cap).done && b >= a) return "B";
  return null;
}

/** Add (delta +1) or take away (-1) a point for a side. Returns a new state. */
function lsApply(st, side, delta, cap) {
  var n = JSON.parse(JSON.stringify(st));
  if (n.over) return n;
  var k = side === "A" ? "sa" : "sb";
  if (delta > 0) {
    n.hist.push({ s: side, serve: n.serve });
    n[k] += 1;
    n.serve = side;
    var r = lsOver(n.sa, n.sb, cap);
    if (r.done) n.over = r.winner;
  } else if (n[k] > 0) {
    // Take back this side's latest point from the history too, so Undo can never push a score below 0
    for (var hi = n.hist.length - 1; hi >= 0; hi--) {
      if (n.hist[hi].s !== side) continue;
      if (hi === n.hist.length - 1) n.serve = n.hist[hi].serve;
      n.hist.splice(hi, 1);
      break;
    }
    n[k] -= 1;
  }
  return n;
}

/** Undo the last point of either team */
function lsUndoLast(st) {
  var n = JSON.parse(JSON.stringify(st));
  var last = n.hist.pop();
  if (!last) return n;
  n[last.s === "A" ? "sa" : "sb"] -= 1;
  n.serve = last.serve;
  n.over = null;
  return n;
}

/* ---------- Storage ---------- */

function lsSave() {
  if (live && live.test) { lsShare(); return; }   /* a practice game is never kept on the phone, but it is shared so the watch screen can be tried */
  try { if (live) localStorage.setItem(LS_KEY, JSON.stringify(live)); else localStorage.removeItem(LS_KEY); } catch (e) {}
  if (live) { lsShare(); _lsBoardWatchStart(); } else lsUnshare(_lsSharedSid);
}
function lsLoad() { try { var s = JSON.parse(localStorage.getItem(LS_KEY) || "null"); if (s && s.bo > 3) s.bo = 3; return s && s.sid ? s : null; } catch (e) { return null; } }
/** v287: the team colours of the running app theme: a special (dark) uses its LS_THEMES set, else the pair of the current palette */
function lsThemeIdx() {
  var sp = typeof currentSpecial !== "undefined" && currentSpecial && currentTheme === "dark" ? LS_SPECIAL_IDX[currentSpecial] : null;
  return sp != null ? sp : 0;
}
function _lsTheme() {
  var sp = typeof currentSpecial !== "undefined" && currentSpecial && currentTheme === "dark" ? LS_SPECIAL_IDX[currentSpecial] : null;
  if (sp != null) return LS_THEMES[sp];
  var light = typeof currentTheme !== "undefined" && currentTheme === "light";
  var id = light ? (typeof currentLightPalette !== "undefined" ? currentLightPalette : "mint") : (typeof currentPalette !== "undefined" ? currentPalette : "navy");
  return LS_PALETTE_TEAMS[id] || LS_THEMES[0];
}

/* ---------- v267: Swap sides (display only) ----------
   Players change ends on court, so the referee can show team A on the right. This only changes how the two halves are DRAWN: team A / B in the
   data, the taps (each button carries its own side), Undo and the score stay as they are. Nothing is written to Firestore.
   The choice is kept on this device for the current session (slot "s" = the counting screen, slot "w" = the watching screen, each its own).
   v277: it is kept for the whole SESSION (next game, new pair, next game of a series), another session starts normal. */
var LS_SWAP_KEY = "godsmash_ls_swap";
var _lsSwapMem = { s: { k: "", on: false }, w: { k: "", on: false } };
var _lsEndsDone = { s: "", w: "" };   // the "Change ends?" question already answered for this point of the game
function _lsSwapSlot() { return liveMode === "watch" ? "w" : "s"; }
function _lsSwapBoard(slot) { return slot === "w" ? _watch : live; }
/** v277: the Swap-sides choice belongs to the SESSION (one id per session), not to a game: the next game, New pair and the next game of a series keep the sides.
    The old per-game id stays as _lsGameKey: the "Change ends?" question is still asked once per game. */
function _lsSwapKey(st) { return st ? String(st.sid || "") : ""; }
function _lsGameKey(st) {
  if (!st) return "";
  var sw = st.sw || {}, gl = st.gl || [];
  return [st.id || "", st.sid || "", st.startedAt || 0, st.saved || 0, gl.length, (sw.A || 0) + "-" + (sw.B || 0)].join("|");
}
/* v269: the watching screen follows the scorer. The scorer's choice travels in the live doc (field `swap`, written by _lsSend with the score, no extra write path or listener).
   The viewer's own button is a "Mirror this screen" flip for an iPad on the opposite side of the court. It is kept per DEVICE (not per game, the iPad stays where it stands).
   Viewer display = scorer swap XOR local mirror. A missing field (older scorer) counts as false. */
var LS_MIRROR_KEY = "godsmash_ls_mirror", _lsMirrorOn = null;
function lsMirror() {
  if (_lsMirrorOn === null) { try { _lsMirrorOn = localStorage.getItem(LS_MIRROR_KEY) === "1"; } catch (e) { _lsMirrorOn = false; } }
  return _lsMirrorOn;
}
/** What the watching screen shows: scorer swap XOR local mirror */
function _lsViewSwapped(remote, mirror) { return !!remote !== !!mirror; }
function _lsSwapAnim() {
  var el = document.getElementById("liveScreen");
  if (el) { el.classList.remove("ls-swapping"); void el.offsetWidth; el.classList.add("ls-swapping"); setTimeout(function () { el.classList.remove("ls-swapping"); }, 520); }
}
function lsSwapped(slot) {
  slot = slot || _lsSwapSlot();
  if (slot === "w") return _watch ? _lsViewSwapped(_watch.swap, lsMirror()) : lsMirror();
  var k = _lsSwapKey(_lsSwapBoard(slot)), m = _lsSwapMem[slot];
  if (!k) return false;
  if (m.k !== k) {
    m.k = k; m.on = false;
    try { var s = JSON.parse(localStorage.getItem(LS_SWAP_KEY + "_" + slot) || "null"); if (s && s.k === k) m.on = !!s.v; } catch (e) {}
  }
  return m.on;
}
/** The team drawn on the left (top on a phone held upright) */
function lsLeftSide() { return lsSwapped("s") ? "B" : "A"; }
/** The two sides in drawing order */
function _lsOrder(slot) { return lsSwapped(slot) ? ["B", "A"] : ["A", "B"]; }
function lsSwap() {
  var slot = _lsSwapSlot(), st = _lsSwapBoard(slot);
  if (!st) return;
  if (slot === "w") {   // v269: the viewer's button = local mirror only
    _lsMirrorOn = !lsMirror();
    try { localStorage.setItem(LS_MIRROR_KEY, _lsMirrorOn ? "1" : "0"); } catch (e) {}
    lsRender(); _lsSwapAnim();
    return;
  }
  var on = !lsSwapped(slot), m = _lsSwapMem[slot];
  m.on = on;
  try { localStorage.setItem(LS_SWAP_KEY + "_" + slot, JSON.stringify({ k: m.k, v: on ? 1 : 0 })); } catch (e) {}
  var code = _lsEndsCode(st);
  if (code) _lsEndsDone[slot] = code + "|" + _lsGameKey(st);   // swapping answers "Change ends?"
  try { if (navigator.vibrate) navigator.vibrate(15); } catch (e) {}
  lsRender();
  _lsSwapAnim();
  lsShare();   // v269: the watchers get the new side state with the next normal write
}
/** Badminton: players change ends after each game and at 11 in the deciding game. "start-N" = a new game of a match begins, "mid" = 11 in the deciding game. "" = no question. Only in a match of 2 or 3 games. */
function _lsEndsCode(st) {
  if (!st || st.over || (st.bo || 1) < 2) return "";
  var sw = st.sw || {}, idx = (sw.A || 0) + (sw.B || 0), sa = st.sa || 0, sb = st.sb || 0;
  if (idx >= 1 && sa + sb === 0) return "start-" + idx;
  if ((st.bo || 1) >= 3 && idx === 2 && Math.max(sa, sb) >= 11) return "mid";
  return "";
}
function _lsEndsHtml(slot) {
  var st = _lsSwapBoard(slot), code = _lsEndsCode(st);
  if (!code) return "";
  if (_lsEndsDone[slot] === code + "|" + _lsGameKey(st)) return "";
  return '<div class="ls-ends" role="status"><span>' + t("lsChangeEnds") + '</span><button type="button" class="ls-ends-yes" onclick="lsSwap()">' + _lsSwapIcon(16) + ' ' + t("lsSwapDo") + '</button>' +
    '<button type="button" class="ls-ends-x" aria-label="' + t("close") + '" onclick="lsEndsDismiss()">' + icon("close", 14) + '</button></div>';
}
function lsEndsDismiss() {
  var slot = _lsSwapSlot(), code = _lsEndsCode(_lsSwapBoard(slot));
  if (code) _lsEndsDone[slot] = code + "|" + _lsGameKey(_lsSwapBoard(slot));
  lsRender();
}
function _lsSwapIcon(px) {
  return '<svg class="ls-swap-svg" width="' + px + '" height="' + px + '" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 8h15M15 4l4 4-4 4M20 16H5M9 12l-4 4 4 4"/></svg>';
}
function _lsSwapBtn() {
  var w = liveMode === "watch", on = w ? lsMirror() : lsSwapped(), lab = t(w ? "lsMirror" : "lsSwap");
  return '<button type="button" class="ls-mid-btn ls-swap-btn' + (on ? ' on' : '') + '" aria-label="' + lab + '" aria-pressed="' + on + '" title="' + lab + '" onclick="lsSwap()">' + _lsSwapIcon(28) + '</button>';
}

function _lsSessions() {
  var today = _todayIso();
  return lastSessions.filter(function (s) { return s.status !== "cancelled" && s.status !== "completed" && _canAddGames(s) && (s.date || "") <= today && sessionStep(s) < 3; })
    .sort(function (a, b) { return (b.date || "").localeCompare(a.date || ""); });
}
function _lsSession(id) {
  for (var i = 0; i < lastSessions.length; i++) if (lastSessions[i].id === id) return lastSessions[i];
  return null;
}
function _lsBlank(sid, type) {
  return { sid: sid, type: type || "md", a: [], b: [], sa: 0, sb: 0, serve: "A", hist: [], over: null, startedAt: Date.now(), saved: 0, bo: 1, sw: { A: 0, B: 0 }, gl: [], gid: lsNewGid() };
}
/** v283: a random id for one game of the session. It names the saved match ({sid}_{gid}_{n}), so a game saved twice (two phones) is one match */
function lsNewGid() { return Math.random().toString(36).slice(2, 10) + Date.now().toString(36).slice(-4); }

/* ---------- Match format: single game, best of 3, best of 5 (the same pairs play on) ---------- */

function lsNeed(st) { var bo = (st || live).bo || 1; return bo === 2 ? 2 : Math.ceil(bo / 2); }   // 2 games (rematch): win both
/** Name of a format: single game, rematch (2 games) or best of N */
function _boLabel(n) { return n === 1 ? t("lsSingleGame") : n === 2 ? t("lsTwoGames") : t("lsBestOf").replace("{n}", n); }
/** Games won so far in this match, counting the game that just finished */
function lsSeriesAfter(st, winner) {
  var sw = st.sw || { A: 0, B: 0 }, n = { A: sw.A || 0, B: sw.B || 0 };
  n[winner] += 1;
  return n;
}
function lsMatchDecided(st, winner) {
  var bo = st.bo || 1, n = lsSeriesAfter(st, winner);
  return bo > 1 && (n[winner] >= lsNeed(st) || n.A + n.B >= bo);   // someone won enough games, or all games of the rematch were played (1–1 = draw)
}
function lsBo(n) {
  if (!live) return;
  live.bo = n; live.sw = { A: 0, B: 0 }; live.gl = [];
  lsSave(); lsRender();
}
function _boSegHtml() {
  var cur = live.bo || 1, tabs = [[1, "lsTabSingle"], [2, "lsTabRematch"], [3, "lsTabBo3"]];
  return '<div class="seg ls-fmt" role="tablist">' + tabs.map(function (x) {
    return '<button type="button" role="tab" aria-selected="' + (cur === x[0]) + '" class="seg-btn' + (cur === x[0] ? ' active' : '') + '" onclick="lsBo(' + x[0] + ')">' + t(x[1]) + '</button>';
  }).join("") + '</div>';
}

/** Match score: a flip card with the games won, and under it the points of each finished game as "G1 21" (the game this team won in bold) */
/** Games won and finished games to show: once a game is over it already counts (1–1 after a drawn rematch), before it is saved */
function _lsShown(st) {
  var sw = st.sw || { A: 0, B: 0 }, gl = st.gl || [];
  if (!st.over) return { sw: sw, gl: gl };
  return { sw: lsSeriesAfter(st, st.over), gl: gl.concat([{ a: st.sa, b: st.sb }]) };
}
function flipBoardHtml(side, sw, gl) {
  var o = side === "A" ? "B" : "A", k = side.toLowerCase(), q = o.toLowerCase();
  var html = '<div class="ls-flip" aria-label="' + t("lsGamesWon").replace("{n}", sw[side]) + '"><span class="fc won' + (sw[side] > sw[o] ? ' lead' : '') + '">' + sw[side] + '</span>';
  // Always drawn (empty before the first game ends): the names must not jump when the first points appear
  html += '<div class="ls-pts">' + (gl || []).map(function (g, i) {
    return '<span class="ls-pt' + (g[k] > g[q] ? ' win' : '') + '"><i>' + t("lsGameShort").replace("{n}", i + 1) + '</i> ' + g[k] + (g[k] > g[q] ? ' ' + icon("medal", 12) : '') + '</span>';
  }).join("") + '</div>';
  return html + '</div>';
}

/* ---------- Open / close ---------- */

/** Open live score. With a session id: go straight to it. Without: resume a game
 *  being counted, or ask which session this game belongs to. */
function showLiveScore(sid) {
  var saved = lsLoad();
  if (!sid && saved && _lsSession(saved.sid) && (saved.sa + saved.sb > 0 || _lsReady(saved))) sid = saved.sid;
  if (sid && _lsSession(sid)) { lsOpenFor(sid, function () { _lsOpenNow(sid); }); return; }   // v283: one scorer per session: every entry asks the board first
  _lsOpenNow(sid);
}
function _lsOpenNow(sid) {
  var saved = lsLoad();
  if (sid && _lsSession(sid)) {
    var s = _lsSession(sid);
    var preset = !(saved && saved.sid === sid) && typeof tourLivePreset === "function" ? tourLivePreset(s) : null;   // v236: tournament pair already set
    live = saved && saved.sid === sid ? saved : (preset || _lsBlank(sid, s.gameType && s.gameType !== "any" ? s.gameType : "md"));
    if (preset) lsSave();
    liveMode = _lsReady(live) ? "count" : "setup";
  } else {
    live = null;
    liveMode = "pick";
  }
  _lsShow();
}

function _lsReady(st) { if (st.test) return true;  var size = st.type === "singles" ? 1 : 2; return st.a.length === size && st.b.length === size; }

function _lsShow() {
  var el = document.getElementById("liveScreen");
  if (!el) return;
  el.classList.add("on");
  document.body.classList.add("live-on");
  lsRender();
  _lsWake(true);
  if (live && !live.test) _lsSharedSid = live.sid;
  if (liveMode !== "watch") { _lsRemoteStart(); _lsBoardWatchStart(); }   // the iPad watch screen is not counted from a watch
}

function lsClose() {
  var el = document.getElementById("liveScreen");
  if (el) { el.classList.remove("on"); el.innerHTML = ""; }
  document.body.classList.remove("live-on");
  _lsWake(false);
  _lsRemoteStop();
  lsChangeClose(); _lsChgHide(); _lsPE = null;   // v281, v286
  if (typeof refreshCurrentPage === "function") refreshCurrentPage("live");
}

function _lsWake(on) {
  try {
    if (on && navigator.wakeLock && !_wakeLock) navigator.wakeLock.request("screen").then(function (l) { _wakeLock = l; l.addEventListener("release", function () { _wakeLock = null; }); }).catch(function () {});
    if (!on && _wakeLock) { _wakeLock.release(); _wakeLock = null; }
  } catch (e) {}
}

/* ---------- Render ---------- */

var _lsDrawn = "";   // the screen drawn last (the scroll position is only kept inside setup)
function lsRender() {
  var el = document.getElementById("liveScreen");
  if (!el) return;
  var was = _lsDrawn; _lsDrawn = liveMode;
  _lsRender(el, was);
}
function _lsRender(el, was) {
  if (liveMode === "watch") { el.innerHTML = _lsWatchHtml(); lsSyncUpdate(); return; }
  if (liveMode === "pick") { el.innerHTML = _lsPickHtml(); return; }
  if (!live) return;
  if (liveMode === "players" && !_lsPE) liveMode = "count";   // v286: no draft (lost on a take-over): back to counting
  if (liveMode === "setup" || liveMode === "players") {   // v277: a tap re-draws the screen, the scroll position stays (v286: same for the players editor)
    var bd = el.querySelector ? el.querySelector(".ls-body") : null, top = bd && was === liveMode ? bd.scrollTop : 0;
    el.innerHTML = liveMode === "players" ? _lsPlayersHtml() : _lsSetupHtml();
    bd = el.querySelector ? el.querySelector(".ls-body") : null;
    if (bd && top) bd.scrollTop = top;
  }
  else if (liveMode === "settings") el.innerHTML = _lsSettingsHtml();
  else { el.innerHTML = _lsCountHtml(); lsSyncUpdate(); lsRemoteMeta(); }
}

/** What just ended: "game" (the match goes on), "match" (single game, or the deciding game: trophy) or "draw" (rematch 1–1: medal for both). null while playing. */
function _lsEnd(st) {
  if (!st || !st.over) return null;
  var bo = st.bo || 1;
  if (bo === 1) return "match";
  if (!lsMatchDecided(st, st.over)) return "game";
  var n = lsSeriesAfter(st, st.over);
  return n.A === n.B ? "draw" : "match";
}
/** Game won: glow + confetti + medal on the winner. Match won: the same, with a trophy. Draw: a medal on both, nobody fades. */
function _lsWinCls(side, st) {
  var e = _lsEnd(st);
  if (!e) return "";
  if (e === "draw") return " ls-draw";
  return st.over === side ? " ls-winner" + (e === "match" ? " ls-champ" : "") : " ls-loser";
}
function _lsCrown(side, st) {
  var e = _lsEnd(st);
  if (!e || (e !== "draw" && st.over !== side)) return "";
  return '<div class="ls-crown' + (e === "match" ? ' ls-trophy' : '') + '">' + icon(e === "match" ? "trophy" : "medal", 52) + '</div>';
}
function _lsConfetti(side, st) {
  var e = _lsEnd(st);
  if (!e || e === "draw" || st.over !== side) return "";
  var h = '<div class="ls-confetti" aria-hidden="true">';
  for (var i = 0; i < 16; i++) h += "<i></i>";
  return h + "</div>";
}
function _lsTeam(side, ids, pick) {
  return ids.map(function (u) {
    if (!pick) return '<span class="ls-chip">' + avatarHtml(u, 26) + '<span>' + getUserName(u) + '</span></span>';
    // v281: on the counting screen each player on court is a button (v286: tap = the Players editor, a tournament game keeps the stand-in sheet)
    return '<button type="button" class="ls-chip pick" aria-label="' + t("lsChgAria").replace("{name}", String(getUserName(u)).replace(/["<>]/g, "")) + '" onclick="lsPlayersOpen(\'' + jsq(u) + '\')">' + avatarHtml(u, 26) + '<span>' + getUserName(u) + '</span><i class="ls-chip-ed">' + icon("pen", 12) + '</i></button>';
  }).join("");
}

function _lsCountHtml() {
  var th = _lsTheme(), cap = maxPoints(), gp = lsGamePoint(live.sa, live.sb, cap);
  var half = function (side) {
    var score = side === "A" ? live.sa : live.sb, from = side === "A" ? th[1] : th[3], to = side === "A" ? th[2] : th[4];
    var ids = byNameAZ(side === "A" ? live.a : live.b);
    return '<div class="ls-half' + _lsWinCls(side, live) + '" style="background:linear-gradient(160deg,' + from + ',' + to + ')">' + _lsConfetti(side, live) +
      '<button type="button" class="ls-zone ls-minus" aria-label="' + t("lsMinus") + '" onclick="lsTap(\'' + side + '\',-1)"><span>' + icon("minus", 18) + '</span></button>' +
      '<button type="button" class="ls-zone ls-plus" aria-label="' + t("lsPlus") + '" onclick="lsTap(\'' + side + '\',1)"><span>' + icon("plus", 24) + '</span></button>' +
      '<div class="ls-info">' + _lsCrown(side, live) + '<div class="ls-head"><div class="ls-team">' + (live.serve === side ? serveShuttleHtml(26) + ' ' : '') + '<span class="ls-tname">' + t("lsTeam") + ' ' + side + '</span></div>' +
      '<div class="ls-chips">' + _lsTeam(side, ids, !live.over && liveMode === "count") + '</div></div><div class="ls-score" data-d="' + String(score).length + '">' + score + '</div>' +
      ((live.bo || 1) > 1 ? flipBoardHtml(side, _lsShown(live).sw, _lsShown(live).gl) : '') + '</div></div>';
  };
  var ord = _lsOrder("s");
  var html = half(ord[0]) + half(ord[1]) + '<div id="lsSync" class="ls-sync" hidden></div>';
  html += '<button type="button" class="ls-exit ls-exit-count" onclick="lsExit()">' + icon("back", 18) + ' ' + t("lsExit") + '</button>';
  if (live.test) html += '<div class="ls-test">' + icon("warning", 14) + ' ' + t("lsTestBadge") + '</div>';
  html += '<div class="ls-mid"><button type="button" class="ls-mid-btn" aria-label="' + t("lsUndo") + '" onclick="lsUndo()">' + icon("history", 22) + '</button>' +
    '<span class="ls-pill">' + t("lsGameN").replace("{n}", (live.bo || 1) > 1 ? (live.sw.A + live.sw.B + 1) : live.saved + 1) + '<span class="ls-pill-x"> · ' + t("lsTo").replace("{n}", LS_START_POINTS) +
      ((live.bo || 1) > 1 ? ' · ' + _boLabel(live.bo) + ' (' + live.sw.A + '\u2013' + live.sw.B + ')' : '') + '</span></span>' +
    _lsSwapBtn() + '<button type="button" class="ls-mid-btn" aria-label="' + t("lsMenu") + '" onclick="lsMenu()">' + icon("settings", 22) + '</button></div>';
  if (!live.over && liveMode !== "menu") html += _lsEndsHtml("s");
  if (gp && !live.over) html += '<div class="ls-gp"><span>' + t("lsGamePoint") + ' · ' + t("lsTeam") + ' ' + gp + '</span></div>';
  if (liveMode === "menu") {
    html += '<div class="ls-scrim" onclick="lsMenu(false)"></div><div class="ls-menu">' +
      (!live.over ? '<button type="button" class="ls-menu-first" onclick="lsPlayersOpen()">' + icon("users", 32) + '<span>' + t("lsPlayers") + '</span></button>' : '') +   // v286: first and prominent: the setup screen's team editor (a tournament game: the v281 stand-in sheet)
      '<button type="button" onclick="lsExit()">' + icon("back", 32) + '<span>' + t("lsExit") + '</span></button>' +
      '<button type="button" onclick="lsReset()">' + icon("trash", 32) + '<span>' + t("lsReset") + '</span></button>' +
      '<button type="button" onclick="lsOpenSettings()">' + icon("settings", 32) + '<span>' + t("lsSettings") + '</span></button>' +
      (document.documentElement.requestFullscreen ? '<button type="button" onclick="lsFullscreen()">' + icon("scoreboard", 32) + '<span>' + t("lsFullscreen") + '</span></button>' : '') +
      (_lsRemoteOk() ? '<button type="button" class="' + (_remoteOn ? 'on' : '') + '" onclick="lsRemoteToggle()">' + icon("watch", 32) + '<span>' + t("lsRemote") + ' \u00B7 ' + t(_remoteOn ? "lsOn" : "lsOff") + '</span></button>' : '') + '</div>' +
      '<button type="button" class="ls-menu-x" aria-label="' + t("close") + '" onclick="lsMenu(false)">' + icon("close", 26) + '</button>';
  }
  if (live.over) html += _lsOverHtml();
  return html;
}

/** Match over (best of 3 decided, or a rematch finished): one summary to check and confirm: every game, the match score, then Save */
function _lsSummaryHtml(decided, draw, title, after) {
  var all = (live.gl || []).concat([{ a: live.sa, b: live.sb }]);
  var rows = '<div class="ls-sum-row head"><i></i><b>' + t("lsTeam") + ' A</b><b>' + t("lsTeam") + ' B</b></div>' + all.map(function (g, i) {
    return '<div class="ls-sum-row"><i>' + t("lsGameN").replace("{n}", i + 1) + '</i><b class="' + (g.a > g.b ? 'w' : '') + '">' + g.a + '</b><b class="' + (g.b > g.a ? 'w' : '') + '">' + g.b + '</b></div>';
  }).join("") + '<div class="ls-sum-row total"><i>' + t("lsMatchScoreShort") + '</i><b class="' + (after.A > after.B ? 'w' : '') + '">' + after.A + '</b><b class="' + (after.B > after.A ? 'w' : '') + '">' + after.B + '</b></div>';
  var btns = live.test
    ? '<button class="btn-primary" onclick="lsTestAgain()">' + icon("scoreboard", 16) + ' ' + t("lsRematch") + '</button><button class="btn-secondary" onclick="lsExit()">' + t("lsExit") + '</button>'
    : '<button class="btn-primary" onclick="lsSaveGame(true)">' + icon("check", 16) + ' ' + t("lsRematch") + '</button>' + _lsNewPairBtn(true) + '<button class="btn-secondary" onclick="lsSaveGame(false)">' + t("lsSaveFinish") + '</button>';
  return '<div class="ls-scrim dark sum"></div><div class="ls-over ls-sum"><div class="ls-over-cap">' + t("lsConfirmMatch") + '</div>' +
    '<div class="ls-over-title">' + icon(draw ? "medal" : "trophy", 30) + ' ' + title + '</div><div class="ls-sum">' + rows + '</div>' +
    (live.test ? '<div class="form-hint">' + t("lsTestBadge") + '</div>' : '') + btns + '<button class="link-btn" onclick="lsUndo()">' + t("lsUndo") + '</button></div>';
}

function _lsOverHtml() {
  var w = live.over, ids = byNameAZ(w === "A" ? live.a : live.b);
  var after = lsSeriesAfter(live, w), decided = lsMatchDecided(live, w), multi = (live.bo || 1) > 1;
  var draw = decided && after.A === after.B;
  var title = draw ? t("lsMatchDraw").replace("{a}", after.A).replace("{b}", after.B) : decided
    ? t("lsMatchWins").replace("{team}", t("lsTeam") + " " + w).replace("{a}", after.A).replace("{b}", after.B)
    : t("lsWins").replace("{team}", t("lsTeam") + " " + w);
  var series = multi ? '<div class="ls-over-series">' + t("lsMatchScore").replace("{a}", after.A).replace("{b}", after.B) + ' \u00B7 ' + _boLabel(live.bo) + '</div>' : '';
  var gcap = '<div class="ls-over-cap">' + t("lsGameResult").replace("{n}", multi ? live.sw.A + live.sw.B + 1 : live.saved + 1) + '</div>';
  if (decided && multi) return _lsSummaryHtml(decided, draw, title, after);   // match over: summary page to confirm
  if (live.test) {
    return '<div class="ls-scrim dark"></div><div class="ls-over"><div class="ls-over-title">' + icon("medal", 28) + ' ' + title + '</div>' +
      gcap + '<div class="ls-over-score">' + live.sa + ' \u2013 ' + live.sb + '</div>' + series + '<div class="form-hint">' + t("lsTestBadge") + '</div>' +
      '<button class="btn-primary" onclick="lsTestAgain()">' + icon("scoreboard", 16) + ' ' + t(decided ? "lsRematch" : "lsTestAgain") + '</button>' +
      '<button class="btn-secondary" onclick="lsExit()">' + t("lsExit") + '</button>' +
      '<button class="link-btn" onclick="lsUndo()">' + t("lsUndo") + '</button></div>';
  }
  return '<div class="ls-scrim dark"></div><div class="ls-over"><div class="ls-over-title">' + icon("medal", 28) + ' ' + title + '</div>' +
    gcap + '<div class="ls-over-score">' + live.sa + ' \u2013 ' + live.sb + '</div>' + series + '<div class="ls-over-people">' + ids.map(function (u) { return personHtml(u, 30); }).join("") + '</div>' +
    '<button class="btn-primary" onclick="lsSaveGame(true)">' + icon("check", 16) + ' ' + t(decided ? "lsRematch" : "lsSaveNext") + '</button>' +
    _lsNewPairBtn(decided) +
    '<button class="btn-secondary" onclick="lsSaveGame(false)">' + t("lsSaveFinish") + '</button>' +
    '<button class="link-btn" onclick="lsUndo()">' + t("lsUndo") + '</button></div>';
}

/** Step 1: which game (session) is this score for? */
function _lsPickHtml() {
  var list = _lsSessions(), today = _todayIso();
  var html = '<div class="ls-bar"><button type="button" class="ls-back" aria-label="' + t("lsExit") + '" onclick="lsClose()">' + icon("back", 22) + '</button><div><b>' + t("lsPickGame") + '</b><small>' + t("lsPickGameHint") + '</small></div></div><div class="ls-body">';
  html += '<button type="button" class="ls-try" onclick="lsTry()">' + icon("scoreboard", 22) + '<span><b>' + t("lsTry") + '</b><small>' + t("lsTryHint") + '</small></span>' + icon("chevron", 16) + '</button>';
  if (!list.length) {
    html += '<div class="card"><div class="empty-state" style="padding:16px"><div class="empty-icon">' + icon("sessions", 40) + '</div><div>' + t("homeNoSession") + '</div></div></div>';
  }
  list.forEach(function (s, i) {
    var pl = s.players || [];
    html += '<button type="button" class="ls-game-row" onclick="lsChoose(\'' + jsq(s.id) + '\')">' + dateBlockHtml(s.date) +
      '<span class="ls-game-main"><b>' + escapeHtml(s.courtName || "–") + '</b><small>' + iconStatHtml("users", pl.length) + ' ' + iconStatHtml("clock", escapeHtml(s.time || "–")) + '</small>' +
      '<span class="ls-game-people">' + peopleHtml(pl, 20, 3) + '</span></span>' +
      (i === 0 ? pillHtml("teal", s.date === today ? t("lsToday") : t("lsCurrent")) : '') + icon("chevron", 16) + '</button>';
  });
  html += '</div>';
  return html;
}

/** Practice: count points to see how it works. Nothing is saved or kept, no game is needed. */
/** v278: practice players are fake ids __p1__ .. __p6__ (never real users). Name = "Player n"; null for any other id. */
var LS_MOCK_IDS = ["__p1__", "__p2__", "__p3__", "__p4__", "__p5__", "__p6__"];
function lsMockName(uid) {
  var m = /^__p([1-6])__$/.exec(String(uid || ""));
  return m ? t("lsMockPlayer").replace("{n}", m[1]) : null;
}
/** Practice teams: doubles 1+2 vs 3+4, singles 1 vs 2 (5 and 6 stay in the pool) */
function _lsMockPrefill(st) {
  if (st.type === "singles") { st.a = ["__p1__"]; st.b = ["__p2__"]; }
  else { st.a = ["__p1__", "__p2__"]; st.b = ["__p3__", "__p4__"]; }
}
function lsTry() {
  live = _lsBlank("__test__", "md");
  live.test = true;
  _lsMockPrefill(live);
  _lsTarget = null;
  liveMode = "setup";
  lsShare();   // a practice board can be watched too, to try the iPad
  lsRender();
}

function lsChoose(sid) {
  var s = _lsSession(sid);
  if (!s) return;
  lsOpenFor(sid, function () {   // v283
    if (_lsSharedSid && _lsSharedSid !== sid) lsUnshare(_lsSharedSid);   // v285: the game left behind must not stay on the board list
    live = _lsBlank(sid, s.gameType && s.gameType !== "any" ? s.gameType : "md");
    _lsTarget = null;
    lsSave();
    liveMode = "setup";
    lsRender();
  });
}

function lsChangeGame() { liveMode = "pick"; lsRender(); }

/** v277: the team that the next pool tap fills. A team the user tapped (lsTarget) while it still has room, else the first team with room (A, then B). null = both full. */
var _lsTarget = null;
function _lsSize() { return live && live.type === "singles" ? 1 : 2; }
/** v286: the two teams being edited: the draft of the Players editor, else the running game (setup screen) */
var _lsPE = null;
function _lsLine() { return _lsPE || live; }
/** After a change of the teams: the setup screen saves at once; the editor keeps a draft until Done */
function _lsLineSaved() { if (!_lsPE) lsSave(); lsRender(); }
function _lsTargetSide() {
  var size = _lsSize(), L = _lsLine();
  if (_lsTarget && (_lsTarget === "A" ? L.a : L.b).length < size) return _lsTarget;
  if (L.a.length < size) return "A";
  if (L.b.length < size) return "B";
  return null;
}
function lsTarget(side) { _lsTarget = side === "B" ? "B" : "A"; lsRender(); }
/** v277: someone who may edit the session may add players from here (people who did not vote, latecomers, guests) */
function _lsCanAddGuest() { return typeof can === "function" && can("editConfig"); }   // same right as creating a manual player in Settings (rules: editConfig)
function _lsCanAddPlayers(s) { return !!(s && s.id && typeof canEditSessionDetails === "function" && canEditSessionDetails(s)); }

/** Game type and format on one row: short labels, the full name stays in aria-label */
function _lsOptsHtml() {
  var cur = live.bo || 1, types = ["md", "wd", "xd", "singles"], fmts = [[1, "lsTabSingle"], [2, "lsTabRematch"], [3, "lsTabBo3Short", "lsTabBo3"]];
  return '<div class="ls-opts"><div class="seg ls-seg-sm" role="group" aria-label="' + t("lsGameType") + '">' + types.map(function (x) {
      return '<button type="button" class="seg-btn' + (live.type === x ? ' active' : '') + '" aria-pressed="' + (live.type === x) + '" aria-label="' + t("gameType_" + x) + '" title="' + t("gameType_" + x) + '" onclick="lsType(\'' + x + '\')">' + t("lsTypeShort_" + x) + '</button>';
    }).join("") + '</div><div class="seg ls-seg-sm ls-fmt" role="tablist" aria-label="' + t("lsFormat") + '">' + fmts.map(function (x) {
      return '<button type="button" role="tab" aria-selected="' + (cur === x[0]) + '" aria-label="' + t(x[2] || x[1]) + '" class="seg-btn' + (cur === x[0] ? ' active' : '') + '" onclick="lsBo(' + x[0] + ')">' + t(x[1]) + '</button>';
    }).join("") + '</div></div>';
}

/** v286: the Team A / swap / Team B boxes. Shared by the setup screen and the live Players editor (L = _lsLine()). */
function _lsTeamsHtml() {
  var L = _lsLine(), size = _lsSize(), th = _lsTheme(), tgt = _lsTargetSide();
  var team = function (side, ids, from, to) {
    var html = '<div class="ls-team-box' + (tgt === side ? ' target' : '') + '" style="background:linear-gradient(160deg,' + from + ',' + to + ')"><div class="ls-team-head"><b>' + t("lsTeam") + ' ' + side + '</b><span>' + ids.length + '/' + size + '</span></div><div class="ls-slots">';
    html += ids.map(function (u) { return '<button type="button" class="ls-chip rm" onclick="lsRemove(\'' + side + '\',\'' + jsq(u) + '\')">' + avatarHtml(u, 26) + '<span>' + getUserName(u) + '</span>' + icon("close", 12) + '</button>'; }).join("");
    for (var i = ids.length; i < size; i++) {
      html += '<button type="button" class="ls-chip ghost ls-slot' + (tgt === side && i === ids.length ? ' on' : '') + '" aria-pressed="' + (tgt === side) + '" aria-label="' + t("lsTeam") + ' ' + side + ': ' + t("lsSlotPick") + '" onclick="lsTarget(\'' + side + '\')">' + icon("add", 16) + ' ' + t("lsSlotPick") + '</button>';
    }
    return html + '</div></div>';
  };
  return '<div class="ls-teams">' + team("A", L.a, th[1], th[2]) +
    '<button type="button" class="ls-teams-swap" aria-label="' + t("lsSwapTeams") + '" title="' + t("lsSwapTeams") + '" onclick="lsSwapTeams()">' + _lsSwapIcon(22) + '</button>' +
    team("B", L.b, th[3], th[4]) + '</div>';
}
/** v286: the pool of session players not on court + "+ Add player". Shared by setup and the live Players editor. */
function _lsPoolHtml(s) {
  var L = _lsLine(), tgt = _lsTargetSide(), taken = L.a.concat(L.b);
  var pool = byNameAZ((live.test ? LS_MOCK_IDS : (s.players || [])).filter(function (u) { return taken.indexOf(u) < 0; }));
  return '<div class="card ls-poolcard"><div class="card-title">' + icon("users", 14) + ' ' + t("lsPickPlayers") + (tgt ? ' <small>\u2192 ' + t("lsTeam") + ' ' + tgt + '</small>' : '') + '</div><div class="ls-pool">' +
    pool.map(function (u) { return '<button type="button" class="ls-pool-chip" onclick="lsAdd(\'' + jsq(u) + '\')">' + personHtml(u, 26) + '</button>'; }).join("") +
    (!live.test && _lsCanAddPlayers(s) ? '<button type="button" class="ls-pool-chip ls-pool-add" onclick="lsAddOpen()">' + icon("add", 18) + ' ' + t("lsAddPlayerBtn") + '</button>' : '') +
    (!pool.length && (live.test || !_lsCanAddPlayers(s)) ? '<div class="form-hint">' + t("lsNoMore") + '</div>' : '') +
    '</div></div>';
}

function _lsSetupHtml() {
  var s = _lsSession(live.sid) || {};
  var hint = live.np ? ['lsNewPairTitle', 'lsNewPairHint'] : live.saved > 0 ? ['lsSamePlayers', 'lsSamePlayersHint'] : null;
  var html = '<div class="ls-bar"><button type="button" class="ls-back" aria-label="' + t("back") + '" onclick="' + (live.test ? 'lsExit()' : 'lsChangeGame()') + '">' + icon("back", 22) + '</button><div><b>' + t("lsTitle") + '</b><small>' + (live.test ? t("lsTestBadge") : fmtDate(s.date) + ' \u00B7 ' + escapeHtml(s.courtName || "")) + '</small></div></div><div class="ls-body ls-setup">' +
    _lsOptsHtml() +
    (live.test ? '<div class="ls-current sm"><b>' + t("lsTry") + '</b><small>' + t("lsTestBadge") + '</small></div>' :
      '<button type="button" class="ls-current sm" onclick="lsChangeGame()"><b>' + escapeHtml(s.courtName || "\u2013") + '</b><small>' + t("lsCurrentGame") + ' \u00B7 ' + fmtDate(s.date) + '</small><i>' + t("lsChange") + '</i></button>') +
    (hint ? '<div class="ls-same sm" title="' + escapeHtml(t(hint[1])) + '">' + icon("users", 16) + '<span><b>' + t(hint[0]) + '</b></span>' + (live.np ? '<button type="button" class="ls-suggest" onclick="lsSuggestNow()">' + t("lsSuggestBtn") + '</button>' : '') + '</div>' : '') +
    _lsTeamsHtml() + _lsPoolHtml(s) +
    '<div class="card ls-rules"><div class="card-title">' + icon("medal", 14) + ' ' + t("lsRules") + '</div>' +
    '<div>' + icon("medal", 16) + ' ' + t("lsRule1").replace("{n}", LS_START_POINTS) + '</div><div>' + icon("check", 16) + ' ' + t("lsRule2") + '</div>' +
    '<div>' + icon("crown", 16) + ' ' + t("lsRule3").replace("{cap}", maxPoints()) + '</div><div>' + serveShuttleHtml(16) + ' ' + t("lsRule4") + '</div></div></div>' +
    '<div class="ls-foot"><button class="btn-primary" ' + (_lsReady(live) ? '' : 'disabled') + ' onclick="lsStart()">' + icon("scoreboard", 18) + ' ' + t("lsStart") + '</button></div>';
  return html;
}

/* ---------- v286: Players editor (live score, the score stays) ----------
   The SAME team boxes and pool as the setup screen, on a DRAFT of the two teams (_lsPE). The game keeps running underneath: phase stays "count", the score,
   serve, hist, series and gid are not touched (the score belongs to the SIDE: Team A keeps sa, Team B keeps sb). Done applies the lineup, saves, shares,
   records the change(s) and shows "Players updated" with Undo (the v281 toast). Back throws the draft away (asks first when something changed). */
function _lsPEDirty() { return !!_lsPE && !(_lsTeamEq(_lsPE.a, live.a) && _lsTeamEq(_lsPE.b, live.b)); }
function _lsPlayersHtml() {
  var s = _lsSession(live.sid) || {};
  return '<div class="ls-bar"><button type="button" class="ls-back" aria-label="' + t("back") + '" onclick="lsPlayersBack()">' + icon("back", 22) + '</button><div><b>' + t("lsPlayers") + '</b><small>' +
    t("lsPeScore").replace("{a}", live.sa).replace("{b}", live.sb) + '</small></div></div><div class="ls-body ls-setup">' +
    '<div class="ls-same sm">' + icon("users", 16) + '<span><b>' + t("lsPeHint") + '</b></span>' + (!live.test ? '<button type="button" class="ls-suggest" onclick="lsSuggestNow()">' + t("lsSuggestBtn") + '</button>' : '') + '</div>' +
    _lsTeamsHtml() + _lsPoolHtml(s) + '</div>' +
    '<div class="ls-foot"><button class="btn-primary" ' + (_lsReady(_lsPE) ? '' : 'disabled') + ' onclick="lsPlayersDone()">' + icon("check", 18) + ' ' + t("done") + '</button></div>';
}
/** Open the editor (uid = the player tapped on the count screen: his slot is freed and selected). A tournament game keeps the v281 stand-in sheet. */
function lsPlayersOpen(uid) {
  if (!live || live.over) return;
  if (live.tour) { lsChangeOpen(uid); return; }
  lsChangeClose();
  _lsPE = { type: live.type, a: live.a.slice(), b: live.b.slice() };
  _lsTarget = null;
  if (uid) {
    var side = _lsPE.a.indexOf(uid) >= 0 ? "A" : _lsPE.b.indexOf(uid) >= 0 ? "B" : null;
    if (side) { var k = side === "A" ? "a" : "b"; _lsPE[k] = _lsPE[k].filter(function (u) { return u !== uid; }); _lsTarget = side; }
  }
  liveMode = "players";
  lsRender();
}
function _lsPEClose() { _lsPE = null; _lsTarget = null; liveMode = "count"; lsRender(); }
function lsPlayersBack() {
  if (!_lsPE) { _lsPEClose(); return; }
  if (_lsPEDirty()) askYes(t("lsPeDiscard"), _lsPEClose, { danger: true, yes: t("confirm") });
  else _lsPEClose();
}
function lsPlayersDone() {
  if (!_lsPE || !live || !_lsReady(_lsPE)) return;
  var na = _lsPE.a.slice(), nb = _lsPE.b.slice(), oa = live.a, ob = live.b;
  if (!_lsPEDirty()) { _lsPEClose(); return; }   // nothing changed: just go back
  var snap = _lsChgSnapNow(), before = oa.concat(ob), after = na.concat(nb), at = Date.now();
  var outs = before.filter(function (u) { return after.indexOf(u) < 0; }), ins = after.filter(function (u) { return before.indexOf(u) < 0; });
  var ch = live.changes = live.changes || [];
  outs.forEach(function (o, i) { ch.push({ out: o, in: ins[i] || null, at: at, sa: live.sa, sb: live.sb }); });
  // a player who stays but plays for the other team now (also after the swap button)
  before.filter(function (u) { return after.indexOf(u) >= 0 && (oa.indexOf(u) >= 0) !== (na.indexOf(u) >= 0); })
    .forEach(function (u) { ch.push({ out: u, in: u, at: at, sa: live.sa, sb: live.sb, swap: 1 }); });
  if (ch.length > 20) live.changes = ch.slice(-20);
  live.a = na; live.b = nb;   // only the players change: sa, sb, serve, hist, series and gid stay with their SIDE
  _lsPE = null; _lsTarget = null; liveMode = "count";
  _lsChgDone(snap, t("lsPlayersUpdated"));   // lsSave (+ share to the watchers), render, toast with Undo
}

function _lsSettingsHtml() {
  var size = live.type === "singles" ? 1 : 2;
  var games = _lsSessions();
  var html = '<div class="ls-bar"><button type="button" class="ls-back" aria-label="' + t("back") + '" onclick="liveMode=\'count\';lsRender()">' + icon("back", 22) + '</button><div><b>' + t("lsSettings") + '</b></div></div><div class="ls-body">';
  html += '<div class="card"><div class="card-title">' + icon("medal", 14) + ' ' + t("lsFormat") + '</div>' + _boSegHtml() + '</div>';
  html += '<div class="card"><div class="card-title">' + icon("court", 14) + ' ' + t("lsCurrentGame") + '</div>' +
    games.map(function (s) {
      var on = s.id === live.sid;
      return '<button type="button" class="ls-game-row' + (on ? ' on' : '') + '" onclick="lsPickSession(\'' + jsq(s.id) + '\')"><span class="radio-dot' + (on ? ' on' : '') + '"></span><span><b>' + fmtDate(s.date) + '</b><small>' + escapeHtml(s.courtName || "") + ' · ' + (s.players || []).length + ' ' + t("playersWord") + '</small></span></button>';
    }).join("") + '</div>';
  html += '<div class="card"><div class="card-title">' + icon("users", 14) + ' ' + t("lsTeamsPlaying") + '</div>' +
    ["A", "B"].map(function (side) {
      var ids = side === "A" ? live.a : live.b, th = _lsTheme();
      return '<div class="ls-team-box" style="background:linear-gradient(160deg,' + (side === "A" ? th[1] : th[3]) + ',' + (side === "A" ? th[2] : th[4]) + ')"><div class="ls-team-head"><b>' + t("lsTeam") + ' ' + side + '</b><span>' + ids.length + '/' + size + '</span></div><div class="ls-chips">' +
        ids.map(function (u) { return '<span class="ls-chip">' + avatarHtml(u, 26) + '<span>' + getUserName(u) + '</span></span>'; }).join("") + '</div></div>';
    }).join("") +
    '</div>';
  html += '<div class="card"><div class="form-hint" style="margin:0">' + icon("sun", 14) + ' ' + t("lsThemeFollow") + '</div></div></div>' +
    '<div class="ls-foot"><button class="btn-primary" onclick="liveMode=\'count\';lsRender()">' + icon("check", 18) + ' ' + t("done") + '</button></div>';
  return html;
}

/* ---------- Actions ---------- */

function lsTap(side, delta, fromRemote) {
  if (!live || live.over) return;
  if (!fromRemote) _lsRemoteResume();   // a tap is the user gesture iOS needs to start the silent audio
  var before = live.sa + live.sb;
  live = lsApply(live, side, delta, maxPoints());
  if (delta > 0 && before === 0 && live.sa + live.sb > 0 && !live.firstAt) live.firstAt = Date.now();   // the clock for health starts at the first point
  if (delta > 0 && live.sa + live.sb !== before) { try { if (navigator.vibrate) navigator.vibrate(live.over ? [60, 40, 60] : 25); } catch (e) {} }
  lsSave();
  lsRender();
}
function lsUndo() { if (!live) return; live = lsUndoLast(live); lsSave(); lsRender(); }
function lsFullscreen() {
  try { if (document.fullscreenElement) document.exitFullscreen(); else document.documentElement.requestFullscreen(); } catch (e) {}
  lsMenu(false);
}
function lsMenu(on) { liveMode = on === false ? "count" : "menu"; lsRender(); }
function lsOpenSettings() { liveMode = "settings"; lsRender(); }
/** Anything that would throw away a score already counted asks first */
function _lsHasScore() { return !!(live && (live.sa > 0 || live.sb > 0 || (live.gl && live.gl.length) || (live.sw && (live.sw.A || live.sw.B)))); }
function _lsGuard(fn) { if (_lsHasScore()) askYes(t("lsLoseScoreConfirm"), fn, { danger: true, yes: t("confirm") }); else fn(); }
function lsPickSession(id) {
  if (id === live.sid) return;
  _lsGuard(function () { var ty = live.type; lsOpenFor(id, function () { if (_lsSharedSid && _lsSharedSid !== id) lsUnshare(_lsSharedSid); live = _lsBlank(id, ty); lsSave(); liveMode = "setup"; lsRender(); }); });   // v283
}
function lsType(x) { if (live.type === x) return; _lsGuard(function () { live.type = x; live.a = []; live.b = []; if (live.test) _lsMockPrefill(live); _lsTarget = null; lsSave(); lsRender(); }); }
function lsAdd(uid) {   // v286: on the draft of the Players editor when it is open (L = _lsLine())
  var size = _lsSize(), side = _lsTargetSide(), L = _lsLine();
  if (L.a.concat(L.b).indexOf(uid) >= 0) return;
  if (side === "A") L.a.push(uid); else if (side === "B") L.b.push(uid);
  if (side && (side === "A" ? L.a : L.b).length >= size) _lsTarget = null;
  _lsLineSaved();
}
function lsRemove(side, uid) { var L = _lsLine(), k = side === "A" ? "a" : "b"; L[k] = L[k].filter(function (u) { return u !== uid; }); _lsLineSaved(); }
/** v277: swap the two teams' players (a <-> b), also when a team is not full yet. v286: in the editor only the draft moves, the score stays with its side. */
function lsSwapTeams() {
  var L = _lsLine(), x = L.a; L.a = L.b; L.b = x;
  if (_lsTarget) _lsTarget = _lsTarget === "A" ? "B" : "A";
  _lsLineSaved();
}

/* ---------- v281: Change player (v286: TOURNAMENT games only; a normal game uses the Players editor above) ----------
   Tap a player on court (or Menu > Players) in a tournament game: who goes out, who comes in. One tap on the incoming player does it, no confirm, then a toast with Undo
   (about 6 s) puts the old lineup back. Score, serve, hist and series are untouched. The toast and Undo are shared with the v286 Players editor.
   The stand-in rules of v238 stay: live.tour.subs, written at save by tourLiveApply; scope "this match only" / "all matches left". */

var _lsChg = null, _lsChgSnap = null, _lsChgTimer = null, LS_CHG_MS = 6000;
function _lsChgEl() { return typeof document !== "undefined" ? document.getElementById("lsChgSheet") : null; }
/** Pure: the players who may come in, best first: fewest matches this session, then A–Z. */
function lsChangeRank(pool, taken, counts, nameOf) {
  var nm = nameOf || function (u) { return String(u); };
  return (pool || []).filter(function (u) { return taken.indexOf(u) < 0; }).sort(function (x, y) {
    return ((counts && counts[x]) || 0) - ((counts && counts[y]) || 0) || String(nm(x)).localeCompare(String(nm(y))) || (x < y ? -1 : 1);
  });
}
/** Matches each player has played in this session (saved games of the list) */
function _lsChgCounts(s) {
  var c = {};
  (s && typeof sessionMatches === "function" ? sessionMatches(s.id) : []).forEach(function (m) { (m.teamA || []).concat(m.teamB || []).forEach(function (u) { c[u] = (c[u] || 0) + 1; }); });
  return c;
}
function lsChangeOpen(uid) {
  if (!live || live.over) return;
  if (liveMode === "menu") { liveMode = "count"; lsRender(); }
  lsChangeClose();
  _lsChg = { out: uid && live.a.concat(live.b).indexOf(uid) >= 0 ? uid : null, all: false };
  var el = document.createElement("div");
  el.id = "lsChgSheet"; el.className = "sheet-wrap";
  el.onclick = function (e) { if (e.target === el) lsChangeClose(); };
  document.body.appendChild(el);
  _lsChgDraw();
}
function lsChangeClose() { _lsChg = null; var el = _lsChgEl(); if (el && el.parentNode) el.parentNode.removeChild(el); }
function _lsChgDraw() {
  var el = _lsChgEl();
  if (!el || !_lsChg || !live) return;
  var on = live.a.concat(live.b), out = _lsChg.out, tour = !!live.tour;
  var h = '<div class="sheet ls-addsheet ls-chgsheet" role="dialog" aria-modal="true" aria-label="' + escapeHtml(t("lsChgTitle")) + '"><div class="sheet-grab"></div><div class="sheet-title">' + t("lsChgTitle") + '</div>' +
    '<div class="ls-add-h">' + t("lsChgOut") + '</div><div class="ls-chg-out">' + on.map(function (u) {
      return '<button type="button" class="ls-chg-chip' + (u === out ? ' on' : '') + '" aria-pressed="' + (u === out) + '" onclick="lsChangeOut(\'' + jsq(u) + '\')">' + avatarHtml(u, 26) + '<span>' + getUserName(u) + '</span></button>';
    }).join("") + '</div>';
  if (tour) h += '<div class="ls-add-h">' + t("lsChgScope") + '</div><div class="ls-chg-out">' +
    '<button type="button" class="ls-chg-chip' + (!_lsChg.all ? ' on' : '') + '" aria-pressed="' + !_lsChg.all + '" onclick="lsChangeScope(false)"><span>' + t("lsChgOne") + '</span></button>' +
    '<button type="button" class="ls-chg-chip' + (_lsChg.all ? ' on' : '') + '" aria-pressed="' + _lsChg.all + '" onclick="lsChangeScope(true)"><span>' + t("lsChgAllLeft") + '</span></button></div>';
  if (!out) h += '<div class="form-hint">' + t("lsChgPick") + '</div>';
  else {
    var tc = typeof tourLiveCands === "function" ? tourLiveCands(out) : null;
    var list = tc ? tc.cands : [], best = tc ? tc.best : null, none = !list.length;
    h += '<div class="ls-add-h">' + t("lsChgIn") + '</div>' + list.map(function (x) {
      return '<button type="button" class="ls-add-row ls-chg-in' + (x.u === best ? ' best' : '') + '" onclick="lsChangeIn(\'' + jsq(x.u) + '\')">' + personHtml(x.u, 30) +
        '<span class="ls-chg-k">' + (x.u === best ? '<b class="ls-chg-tag">' + t("lsChgBest") + '</b> ' : '') + t("lsChgPlayed").replace("{k}", x.k) + '</span></button>';
    }).join("");
    if (none) h += '<div class="form-hint">' + t("tourSubNone") + '</div><button type="button" class="btn-secondary" onclick="lsChangeWalkover()">' + t("lsChgWalkover") + '</button>';
  }
  h += '<button type="button" class="btn-secondary ls-add-close" onclick="lsChangeClose()">' + t("close") + '</button></div>';
  el.innerHTML = h;
}
function lsChangeOut(uid) { if (!_lsChg) return; _lsChg.out = uid; _lsChgDraw(); }
function lsChangeScope(all) { if (!_lsChg) return; _lsChg.all = !!all; _lsChgDraw(); }
function lsChangeWalkover() { lsChangeClose(); if (typeof tourLiveSub === "function") tourLiveSub(); }   // nobody free: the old sheet asks, then the match ends as a walkover
function _lsAddPut(uid) { lsAdd(uid); }
function lsChangeIn(uid) { if (!_lsChg || !_lsChg.out) return; var all = _lsChg.all, out = _lsChg.out; lsChangeClose(); _lsChangeDo(out, uid, all); }
function _lsChgSnapNow() {
  return { t: live.startedAt, a: live.a.slice(), b: live.b.slice(), subs: live.tour ? (live.tour.subs || []).slice() : null, ch: (live.changes || []).slice() };
}
/** The swap itself: out leaves, inn plays. Score, serve, hist and series stay. Returns true when done. */
function _lsChangeDo(out, inn, all) {
  if (!live || live.over || out === inn || live.a.concat(live.b).indexOf(out) < 0 || live.a.concat(live.b).indexOf(inn) >= 0) return false;
  var snap = _lsChgSnapNow();
  if (!live.tour || typeof tourLiveChange !== "function" || !tourLiveChange(out, inn, all)) { showToast(t("tourSubFail")); return false; }   // v286: tournament games only
  (live.changes = live.changes || []).push({ out: out, in: inn, at: Date.now(), sa: live.sa, sb: live.sb });
  _lsChgDone(snap, t("lsChgDone").replace("{in}", String(getUserName(inn))).replace("{out}", String(getUserName(out))));
  return true;
}
function _lsChgDone(snap, msg) {
  _lsChgSnap = snap;
  lsSave(); lsRender();   // saved on the phone and shared: the watch screen shows the new names
  _lsChgToast(msg);
}
function _lsChgToast(msg) {
  if (typeof document === "undefined") return;
  var el = document.getElementById("lsChgToast");
  if (!el) { el = document.createElement("div"); el.id = "lsChgToast"; el.className = "ls-chg-toast"; el.setAttribute("role", "status"); document.body.appendChild(el); }
  el.innerHTML = '<span>' + escapeHtml(msg) + '</span><button type="button" onclick="lsChangeUndo()">' + t("lsUndo") + '</button>';
  el.classList.add("show");
  clearTimeout(_lsChgTimer);
  _lsChgTimer = setTimeout(_lsChgHide, LS_CHG_MS);
}
function _lsChgHide() { clearTimeout(_lsChgTimer); _lsChgSnap = null; var el = document.getElementById("lsChgToast"); if (el) el.classList.remove("show"); }
/** Undo: the lineup as it was (score untouched) */
function lsChangeUndo() {
  var sn = _lsChgSnap;
  _lsChgHide();
  if (!sn || !live || live.startedAt !== sn.t) return;
  live.a = sn.a; live.b = sn.b; live.changes = sn.ch;
  if (live.tour && sn.subs) live.tour.subs = sn.subs;
  lsSave(); lsRender();
  showToast(t("lsChgBack"));
}

/* ---------- v277: add a player from the live score ---------- */

var _lsAddQ = "";
function _lsSheetEl() { return typeof document !== "undefined" ? document.getElementById("lsAddSheet") : null; }
function lsAddOpen() {
  var s = _lsSession(live && live.sid);
  if (!_lsCanAddPlayers(s)) return;
  lsAddClose(true);
  _lsAddQ = "";
  var el = document.createElement("div");
  el.id = "lsAddSheet"; el.className = "sheet-wrap";
  el.innerHTML = '<div class="sheet ls-addsheet" role="dialog" aria-modal="true" aria-label="' + escapeHtml(t("lsAddPlayerBtn")) + '"><div class="sheet-grab"></div><div class="sheet-title">' + t("lsAddPlayerBtn") + '</div>' +
    '<input type="search" class="form-input ls-add-q" id="lsAddQ" autocomplete="off" placeholder="' + escapeHtml(t("lsAddSearch")) + '" aria-label="' + escapeHtml(t("lsAddSearch")) + '" oninput="lsAddFilter(this.value)">' +
    '<div class="ls-add-lists" id="lsAddLists">' + _lsAddListsHtml(s) + '</div>' +
    (_lsCanAddGuest() ? '<div class="ls-add-guest"><div class="ls-add-h">' + t("lsAddGuest") + '</div><div class="ls-add-guest-row"><input class="form-input" id="lsGuestName" maxlength="40" autocomplete="off" placeholder="' + escapeHtml(t("name")) + '" aria-label="' + escapeHtml(t("lsAddGuest")) + '">' +
    '<button type="button" class="btn-primary" onclick="lsAddGuest()">' + t("lsAddDo") + '</button></div></div>' : '') +
    '<button type="button" class="btn-secondary ls-add-close" onclick="lsAddClose()">' + t("close") + '</button></div>';
  el.onclick = function (e) { if (e.target === el) lsAddClose(); };
  document.body.appendChild(el);
  var q = document.getElementById("lsAddQ"); if (q && !(typeof matchMedia === "function" && matchMedia("(pointer: coarse)").matches)) q.focus();   // v279: no auto-focus on touch (iOS zoom)
}
function lsAddClose(quick) { var el = _lsSheetEl(); if (el && el.parentNode) el.parentNode.removeChild(el); }
function lsAddFilter(v) {
  _lsAddQ = String(v || "");
  var el = document.getElementById("lsAddLists"), s = _lsSession(live && live.sid);
  if (el) el.innerHTML = _lsAddListsHtml(s);
}
/** Pure: the two lists of the sheet. inSession = session players not on court, group = group members who are not in the session. q = search text. */
function lsAddLists(s, taken, roster, q) {
  q = String(q || "").trim().toLowerCase();
  var inS = (s && s.players || []), nm = function (u) { return String(plainUserNameSafe(u)).toLowerCase(); };
  var ok = function (u) { return !q || nm(u).indexOf(q) >= 0; };
  var a = inS.filter(function (u) { return taken.indexOf(u) < 0 && ok(u); });
  var g = (roster || []).map(function (u) { return u.id; }).filter(function (u) { return inS.indexOf(u) < 0 && taken.indexOf(u) < 0 && ok(u); });
  return { inSession: byNameAZ(a), group: byNameAZ(g) };
}
function _lsAddListsHtml(s) {
  var L = lsAddLists(s, _lsLine().a.concat(_lsLine().b), (typeof DB_CACHE !== "undefined" && DB_CACHE.users) || [], _lsAddQ);
  var row = function (u) { return '<button type="button" class="ls-add-row" onclick="lsAddPick(\'' + jsq(u) + '\')">' + personHtml(u, 30) + '<span class="ls-add-go">' + icon("add", 18) + '</span></button>'; };
  var sec = function (title, list) { return list.length ? '<div class="ls-add-h">' + title + ' (' + list.length + ')</div>' + list.map(row).join("") : ''; };
  var h = sec(t("lsAddInSession"), L.inSession) + sec(t("lsAddGroup"), L.group);
  return h || '<div class="form-hint">' + t("lsAddNone") + '</div>';
}
function plainUserNameSafe(u) { return typeof plainUserName === "function" ? plainUserName(findUser(u)) : u; }
/** One tap: a player already in the session goes to the team; a group member joins the session first (sessionPlayersGate rules), then goes to the team.
    A running tournament is never changed from here: the add is refused with a message. */
function lsAddPick(uid) {
  var s = _lsSession(live && live.sid);
  if (!_lsCanAddPlayers(s)) return;
  var done = function () { lsAddClose(); _lsAddPut(uid); };
  if ((s.players || []).indexOf(uid) >= 0) { done(); return; }
  _lsJoinSession(s, uid, done);
}
function _lsJoinSession(s, uid, done) {
  var T = typeof tourOf === "function" ? tourOf(s) : null;
  if (T && typeof tourComplete === "function" && !tourComplete(T)) { showToast(t("lsAddTourBlock")); return; }
  var np = (s.players || []).concat([uid]);
  sessionPlayersGate(s, np, function (pl, ex) {
    if (pl.indexOf(uid) < 0) return;   // the gate kept the old list
    dbUpdateSession(s.id, sessionWriteEx({ players: pl }, ex))
      .then(function () { s.players = pl; sessionAfterPlayers(s, ex); done(); })
      .catch(function (error) { showToast(typeof _permError === "function" ? _permError(error) : t("errGeneric")); });
  });
}
/** New guest: a manual player of the group (same as Settings > Add player), then into the session and the team */
function lsAddGuest() {
  var s = _lsSession(live && live.sid), inp = document.getElementById("lsGuestName");
  if (!_lsCanAddPlayers(s) || !_lsCanAddGuest() || !inp) return;
  var name = inp.value.trim().replace(/\s+/g, " ");
  if (!name) { showToast(t("name")); inp.focus(); return; }
  for (var i = 0; i < DB_CACHE.users.length; i++) if ((DB_CACHE.users[i].displayName || "").toLowerCase() === name.toLowerCase()) { showToast(t("playerExists")); return; }
  var T = typeof tourOf === "function" ? tourOf(s) : null;
  if (T && typeof tourComplete === "function" && !tourComplete(T)) { showToast(t("lsAddTourBlock")); return; }   // checked before the guest is created
  dbAddManualPlayer({ displayName: name, phone: null, email: null, avatarUrl: null })
    .then(function (ref) {
      var u = { id: ref.id, displayName: name, manual: true, groupId: typeof currentGroupId !== "undefined" ? currentGroupId : null };
      if (!findUser(ref.id)) { (DB_CACHE.allUsers = DB_CACHE.allUsers || []).push(u); if (typeof rebuildGroupCache === "function") rebuildGroupCache(); }
      _lsJoinSession(s, ref.id, function () { lsAddClose(); _lsAddPut(ref.id); });
    })
    .catch(function (error) { showToast(typeof _permError === "function" ? _permError(error) : t("errGeneric")); });
}
function lsStart() { if (!_lsReady(live)) return; delete live.np; live.sa = 0; live.sb = 0; live.hist = []; live.over = null; live.gid = lsNewGid(); liveMode = "count"; lsSave(); lsRender(); }

/* ---------- v273: Continue with a new pair ---------- */

/** The "Continue \u00B7 new pair" button of the finish prompt: a normal session only (a tournament decides its own next game; a practice game is not saved),
    and only when the match is over (single game or a decided series: inside a running series the pairs must stay the same). */
function _lsNewPairBtn(decided) {
  if (!live || live.test || live.tour) return '';
  if ((live.bo || 1) > 1 && !decided) return '';
  return '<button class="btn-secondary" onclick="lsSaveGame(\'pair\')">' + icon("users", 16) + ' ' + t("lsNewPair") + '</button>';
}

/** Pure: who plays next, as { a: [uids], b: [uids] } or null when too few players. v285: a fair, deterministic rule.
    players = uids in the session, games = [{ a: [uids], b: [uids] }] played in it (oldest first), type = "singles" or a doubles type.
    1) Players: fewest games first; then who rested longest (last game oldest, never played = oldest); then name A-Z (the uid text; stable).
       When several players tie at the cut-off, pick among them the set that allows a fresh partnership.
    2) Split (doubles): (a) neither team has partnered before; else (b) fewest past partnerships (sum over both teams); then (c) the exact matchup seen least; then stable order.
       A repeat happens only when every partnership among the chosen four was used.
    3) No fresh partnership among the least-played four, but the next least-played player (at most 1 game above the chosen max) would allow one: swap him in.
    4) Singles: the 2 least-played; prefer an opponent not faced yet, else the least faced. */
function lsSuggestPair(players, games, type) {
  var size = type === "singles" ? 1 : 2, need = size * 2, list = [], seen = {};
  (players || []).forEach(function (u) { if (!seen[u]) { seen[u] = 1; list.push(u); } });
  if (list.length < need) return null;
  var cnt = {}, last = {}, tog = {}, vs = {}, whole = {};
  var key = function (x, y) { return x < y ? x + "|" + y : y + "|" + x; };
  var teamKey = function (arr) { return arr.slice().sort().join("+"); };
  (games || []).forEach(function (g, i) {
    var A = g.a || [], B = g.b || [];
    A.concat(B).forEach(function (u) { cnt[u] = (cnt[u] || 0) + 1; last[u] = i; });
    [A, B].forEach(function (T) { for (var x = 0; x < T.length; x++) for (var y = x + 1; y < T.length; y++) { var k = key(T[x], T[y]); tog[k] = (tog[k] || 0) + 1; } });
    A.forEach(function (u) { B.forEach(function (v) { var k = key(u, v); vs[k] = (vs[k] || 0) + 1; }); });
    var wk = key(teamKey(A), teamKey(B)); whole[wk] = (whole[wk] || 0) + 1;
  });
  var nm = function (u) { return typeof getUserName === "function" ? String(getUserName(u)).toLowerCase() : String(u); };
  var cmp = function (x, y) { for (var i = 0; i < x.length; i++) if (x[i] !== y[i]) return x[i] < y[i] ? -1 : 1; return 0; };
  var rank = list.map(function (u) { return { u: u, c: cnt[u] || 0, l: last[u] == null ? -1 : last[u], n: nm(u) }; });
  rank.sort(function (p, q) { return cmp([p.c, p.l, p.n, p.u], [q.c, q.l, q.n, q.u]); });
  // the players who are in for sure (strictly ahead of the cut-off player) and the ones tied with the cut-off player on games and rest
  var cut = rank[need - 1], sure = [], tie = [];
  rank.forEach(function (o) {
    if (o.c < cut.c || (o.c === cut.c && o.l < cut.l)) sure.push(o.u);
    else if (o.c === cut.c && o.l === cut.l) tie.push(o.u);
  });
  var room = need - sure.length, cands = [];
  (function comb(from, acc) {
    if (acc.length === room) { cands.push(sure.concat(acc)); return; }
    for (var i = from; i < tie.length; i++) comb(i + 1, acc.concat([tie[i]]));
  })(0, []);
  if (size === 1) {   // singles: not faced yet, else the least faced
    var bp = null;
    cands.forEach(function (q) { var sc = [vs[key(q[0], q[1])] || 0]; if (!bp || cmp(sc, bp.sc) < 0) bp = { q: q, sc: sc }; });
    return { a: [bp.q[0]], b: [bp.q[1]] };
  }
  var past = function (T) { return tog[key(T[0], T[1])] || 0; };
  // the best of the 3 splits of 4 players: [has a repeated partner (0/1), past partnerships, same matchup count, stable index]
  var bestSplit = function (q) {
    var best = null;
    [[[q[0], q[1]], [q[2], q[3]]], [[q[0], q[2]], [q[1], q[3]]], [[q[0], q[3]], [q[1], q[2]]]].forEach(function (sp, i) {
      var pp = past(sp[0]) + past(sp[1]), sc = [pp === 0 ? 0 : 1, pp, whole[key(teamKey(sp[0]), teamKey(sp[1]))] || 0, i];
      if (!best || cmp(sc, best.sc) < 0) best = { sp: sp, sc: sc };
    });
    return best;
  };
  var pick = null;
  cands.forEach(function (q) { var b = bestSplit(q); if (!pick || cmp(b.sc.slice(0, 3), pick.b.sc.slice(0, 3)) < 0) pick = { q: q, b: b }; });
  if (pick.b.sc[0] !== 0) {   // 3) no fresh partnership: let the next least-played player in (at most 1 game above the chosen max)
    var maxC = Math.max.apply(null, pick.q.map(function (u) { return cnt[u] || 0; })), alt = null;
    rank.forEach(function (o, ri) {
      if (pick.q.indexOf(o.u) >= 0 || o.c > maxC + 1) return;
      pick.q.forEach(function (out) {
        var q = pick.q.map(function (u) { return u === out ? o.u : u; }), b = bestSplit(q);
        if (b.sc[0] !== 0) return;
        // first the earliest in the fairness order, then drop the one who played most / most recently
        var sc = [ri, -(cnt[out] || 0), -(last[out] == null ? -1 : last[out])];
        if (!alt || cmp(sc, alt.sc) < 0) alt = { b: b, sc: sc };
      });
    });
    if (alt) pick = alt;
  }
  return { a: pick.b.sp[0], b: pick.b.sp[1] };
}

/** Games already played in the session (the saved ones of this phone's list, plus the one that was just saved when the list does not have it yet), as teams */
function _lsSessionGames(s, la, lb, sinceAt) {
  var out = [], has = false;
  (typeof sessionMatches === "function" ? sessionMatches(s.id) : []).forEach(function (m) {
    if (!m.teamA || !m.teamB) return;
    out.push({ a: m.teamA, b: m.teamB, at: m.createdAt || m.endAt || 0 });
    if ((m.createdAt || 0) >= sinceAt - 2000 && m.live && _lsTeamEq(m.teamA, la) && _lsTeamEq(m.teamB, lb)) has = true;
  });
  out.sort(function (x, y) { return x.at - y.at; });
  if (!has) out.push({ a: la, b: lb, at: Date.now() });
  return out;
}
function _lsTeamEq(x, y) { return x.length === y.length && x.slice().sort().join("+") === y.slice().sort().join("+"); }

/** v284: a new pair starts with both teams EMPTY (target = Team A slot 1, the pool shows everyone). The finished pair is remembered only so the optional "Suggest a pair" button can count it as the last game. */
var _lsNpLast = null;
function lsApplyNextPair(s, la, lb) {
  _lsNpLast = { a: la.slice(), b: lb.slice() };
  live.a = []; live.b = []; _lsTarget = null;
  live.np = 1;   // the setup screen shows the new-pair hint row; lsStart clears it. Game type, format and swap-sides choice are not touched.
}

/** v284: the optional button of the new-pair hint row: fill both teams with the suggestion (the finished game's pair is the last game); they stay editable */
function lsSuggestNow() {
  if (!live || !(live.np || _lsPE)) return;
  var s = _lsSession(live.sid) || {}, last = _lsPE ? { a: live.a, b: live.b } : (_lsNpLast || { a: [], b: [] });   // v286: in the editor the game being played counts as the last game
  var sug = lsSuggestPair(s.players || [], _lsSessionGames(s, last.a, last.b, Date.now() - 60000), live.type);
  if (!sug) { showToast(t("lsNoMore")); return; }
  var L = _lsLine();
  L.a = sug.a; L.b = sug.b; _lsTarget = null;
  _lsLineSaved();
}

/** Reset everything counted in this match: the score, the games won (best of) and who serves. The pairs stay. */
function lsReset() {
  askYes(t("lsResetConfirm"), function () {
    live.sa = 0; live.sb = 0; live.hist = []; live.over = null; live.serve = "A"; live.sw = { A: 0, B: 0 }; live.gl = []; live.firstAt = null; live.changes = []; live.gid = lsNewGid();
    lsSave(); liveMode = "count"; lsRender();
  }, { danger: true, yes: t("confirm") });
}

function lsTestAgain() {
  var w = live.over || "A", decided = lsMatchDecided(live, w);
  live.gl = decided ? [] : (live.gl || []).concat([{ a: live.sa, b: live.sb }]);
  live.sw = decided ? { A: 0, B: 0 } : lsSeriesAfter(live, w);
  live.sa = 0; live.sb = 0; live.hist = []; live.over = null; live.serve = w; live.changes = [];
  lsShare(); lsRender();
}

/** Quit: ask first, then clear this live game (nothing counted is kept) */
function lsExit() {
  if (liveMode === "watch") { lsWatchStop(); return; }
  askYes(t(live && live.test ? "lsExitTestConfirm" : "lsExitConfirm"), function () {
    live = null; lsSave();
    liveMode = "count";
    lsClose();
  }, { danger: true, yes: t("confirm") });
}

/** When a live game really ran: from its first point to the save, in whole minutes (1 to 180). Waiting before the first point is not counted. */
function lsGameWindow(st, now) {
  var startAt = st.firstAt || st.startedAt || now, endAt = now;
  return { startAt: startAt, endAt: endAt, minutes: Math.max(1, Math.min(180, Math.round((endAt - startAt) / 60000))) };
}

/** Save the finished game like "Add game score" does, then continue or finish */
var _lsSaving = false;
function lsSaveGame(next) {   // next: true = continue with the same pairs, "pair" = continue with a new pair (v273), false = finish
  if (!live || live.test) return;   // practice games are never saved
  if (_lsSaving) return;            // a double tap must not write two games
  var s = _lsSession(live.sid);
  if (!s) { showToast(t("sessionNotFound")); return; }
  if (!live.over) return;
  var a = live.sa, b = live.sb, p = scoreProblem(a, b);
  if (p) { showToast(p); return; }
  _lsSaving = true;
  var win = lsGameWindow(live, Date.now());
  var tour = live.tour || null, la = live.a.slice(), lb = live.b.slice();
  if (!live.gid) live.gid = lsNewGid();
  var mid = String(s.id) + "_" + live.gid + "_" + (live.saved || 0);   // v283: one id per game: a second save of the same game (another phone, a retry) is refused
  var data = { type: live.type, teamA: live.a.slice(), teamB: live.b.slice(), games: [{ a: a, b: b }],
    minutes: win.minutes, startAt: win.startAt, endAt: win.endAt };
  if (live.changes && live.changes.length) data.changes = live.changes.slice(0, 20);   // v281: who changed during the match (the matches rules allow extra fields)
  var payload = withGroup(Object.assign(data, { sessionId: s.id, date: s.date, mode: s.mode || "competition",
    court: null, shuttles: 0, createdBy: currentUser.uid, createdAt: Date.now(), confirmed: false, live: true }));
  var saved = _lsSavedHas(mid) ? Promise.resolve(false) : _lsSaveOnce(mid, payload);
  saved.then(function (created) {
      _lsSaving = false;
      _lsSavedAdd(mid);
      if (created) showToast(t("gameSaved") + " \u2714");
      if (tour && typeof tourFromLive === "function") {   // v236: a tournament game goes back to the tournament screen
        live = null; lsSave(); liveMode = "count"; lsClose();
        tourFromLive(tour, a, b, la, lb, win);
        return;
      }
      if (!live) return;
      if (next) {
        var winner = live.over, decided = lsMatchDecided(live, winner);
        live.gl = decided ? [] : (live.gl || []).concat([{ a: live.sa, b: live.sb }]);
        live.sw = decided ? { A: 0, B: 0 } : lsSeriesAfter(live, winner);   // a decided match starts again from 0\u20130
        live.changes = [];
        live.saved += 1; live.sa = 0; live.sb = 0; live.hist = []; live.over = null; live.serve = winner; live.startedAt = Date.now(); live.firstAt = null; live.gid = lsNewGid();
        if (next === "pair" && !live.tour) {   // v273: new pair: the setup screen opens with a suggestion, the player picks stay editable
          live.gl = []; live.sw = { A: 0, B: 0 };
          lsApplyNextPair(s, la, lb);
          lsSave(); liveMode = "setup"; lsRender();
          return;
        }
        lsSave(); liveMode = "count"; lsRender();   // the same pairs play on; Change player swaps people
      } else {
        live = null; lsSave(); liveMode = "count";   // session over: leave nothing behind, the next open starts from a clean page
        lsClose();
        showSessionDetail(s.id, "games");
      }
    }).catch(function (e) { _lsSaving = false; showToast(_permError(e)); });
}

/** v283: write the match only if its id is free (a transaction: read, then create). true = written, false = it was already saved. */
function _lsSaveOnce(mid, payload) {
  var ref = fsdb.collection("matches").doc(mid);
  if (typeof fsdb.runTransaction !== "function") return ref.set(payload).then(function () { return true; });
  return fsdb.runTransaction(function (tx) {
    return tx.get(ref).then(function (d) { if (d.exists) return false; tx.set(ref, payload); return true; });
  }).catch(function (e) {
    if (e && (e.code === "unavailable" || (typeof navigator !== "undefined" && navigator.onLine === false))) return ref.set(payload).then(function () { return true; });   // offline: queue the write as before
    throw e;
  });
}
/** The ids of the games this phone saved (last 30): a client guard on top of the one-id rule */
var LS_SAVED_KEY = "godsmash_ls_saved";
function _lsSavedList() { try { var l = JSON.parse(localStorage.getItem(LS_SAVED_KEY) || "[]"); return Array.isArray(l) ? l : []; } catch (e) { return []; } }
function _lsSavedHas(mid) { return _lsSavedList().indexOf(mid) >= 0; }
function _lsSavedAdd(mid) { try { var l = _lsSavedList().filter(function (x) { return x !== mid; }); l.push(mid); localStorage.setItem(LS_SAVED_KEY, JSON.stringify(l.slice(-30))); } catch (e) {} }

/** Drop a half-counted game from the Home banner (asks first) */
function lsCancelSaved() {
  askYes(t("lsExitConfirm"), function () {
    live = null; lsSave();
    if (typeof refreshCurrentPage === "function") refreshCurrentPage("live");
  }, { danger: true, yes: t("confirm") });
}

/** A game is still being counted on this phone (for the Home banner) */
function lsInProgress() {
  var s = lsLoad();
  if (!s || s.over || !(s.sa + s.sb > 0) || !_lsSession(s.sid)) return null;
  if (_liveEnded(s)) {   // the game was ended or cancelled: nothing left to count, drop the banner and the board
    try { localStorage.removeItem(LS_KEY); } catch (e) {}
    if (live && live.sid === s.sid) live = null;
    lsUnshare(s.sid);
    return null;
  }
  return s;
}


/* ============================================================
   Watch remote (Apple Watch / Wear OS / Bluetooth earbuds or clicker).
   A web app cannot run on a watch, but a watch shows the Now Playing
   controls of whatever the phone plays. The app plays a silent track and
   listens to those buttons through the Media Session API:
     previous track = point for the team on the left   next track = point for the team on the right (Team A / B, or the other way round after Swap sides)
     play / pause   = undo the last point
   The title on the watch shows the score.
   ============================================================ */
var LS_REMOTE_KEY = "godsmash_ls_remote";
var _remoteOn = false, _remoteAudio = null, _remoteUndoAt = 0;
function _lsRemoteOk() { return typeof navigator !== "undefined" && "mediaSession" in navigator && typeof Audio !== "undefined"; }
try { _remoteOn = localStorage.getItem(LS_REMOTE_KEY) === "1"; } catch (e) {}

/** 10 s of silence as a WAV (Chrome only shows media controls for media of a few seconds or more) */
function _silentWavUri() {
  var rate = 8000, n = rate * 10, b = new Uint8Array(44 + n), v = new DataView(b.buffer);
  var str = function (o, x) { for (var i = 0; i < x.length; i++) b[o + i] = x.charCodeAt(i); };
  str(0, "RIFF"); v.setUint32(4, 36 + n, true); str(8, "WAVE"); str(12, "fmt "); v.setUint32(16, 16, true);
  v.setUint16(20, 1, true); v.setUint16(22, 1, true); v.setUint32(24, rate, true); v.setUint32(28, rate, true);
  v.setUint16(32, 1, true); v.setUint16(34, 8, true); str(36, "data"); v.setUint32(40, n, true);
  for (var i = 44; i < b.length; i++) b[i] = 128;
  var bin = "", step = 8192;
  for (var k = 0; k < b.length; k += step) bin += String.fromCharCode.apply(null, b.subarray(k, k + step));
  return "data:audio/wav;base64," + btoa(bin);
}
function _lsRemoteStart() {
  if (!_lsRemoteOk() || !_remoteOn) return;
  try {
    if (!_remoteAudio) { _remoteAudio = new Audio(_silentWavUri()); _remoteAudio.loop = true; }
    var ms = navigator.mediaSession, act = function (name, fn) { try { ms.setActionHandler(name, fn); } catch (e) {} };
    var ok = function () { return liveMode === "count" && live && !live.over; };
    act("previoustrack", function () { if (ok()) lsTap(lsLeftSide(), 1, true); });   // v267: previous = the team drawn on the left, also after Swap sides
    act("nexttrack", function () { if (ok()) lsTap(lsLeftSide() === "A" ? "B" : "A", 1, true); });
    var undo = function () {
      if (ok() && Date.now() - _remoteUndoAt > 500) { _remoteUndoAt = Date.now(); lsUndo(); }
      _lsRemoteResume();
    };
    act("play", undo); act("pause", undo);
    var p = _remoteAudio.play();
    if (p && p.catch) p.catch(function () {});   // needs a tap first; the next score tap starts it
    ms.playbackState = "playing";
    lsRemoteMeta();
  } catch (e) {}
}
function _lsRemoteResume() {
  if (!_remoteOn || !_remoteAudio || !_remoteAudio.paused) { if (_remoteOn && !_remoteAudio) _lsRemoteStart(); return; }
  var p = _remoteAudio.play(); if (p && p.catch) p.catch(function () {});
}
function _lsRemoteStop() {
  try {
    if (_remoteAudio) _remoteAudio.pause();
    if (_lsRemoteOk()) {
      ["previoustrack", "nexttrack", "play", "pause"].forEach(function (n) { try { navigator.mediaSession.setActionHandler(n, null); } catch (e) {} });
      navigator.mediaSession.metadata = null;
      navigator.mediaSession.playbackState = "none";
    }
  } catch (e) {}
}
/** What the watch shows: "A 12 – 10 B" */
function lsRemoteMeta() {
  if (!_remoteOn || !live || !_lsRemoteOk() || typeof MediaMetadata === "undefined") return;
  try {
    navigator.mediaSession.metadata = new MediaMetadata({
      title: lsSwapped("s") ? "B " + live.sb + " \u2013 " + live.sa + " A" : "A " + live.sa + " \u2013 " + live.sb + " B",
      artist: live.over ? t("lsWins").replace("{team}", t("lsTeam") + " " + live.over) : t("lsRemoteHint"),
      album: "Godsmash"
    });
  } catch (e) {}
}
function lsRemoteToggle() {
  _remoteOn = !_remoteOn;
  try { localStorage.setItem(LS_REMOTE_KEY, _remoteOn ? "1" : "0"); } catch (e) {}
  if (_remoteOn) _lsRemoteStart(); else _lsRemoteStop();
  lsMenu(false);   // this tap is the gesture that lets the audio start
  if (_remoteOn) showToast(t("lsRemoteHint"));
}

/* ============================================================
   Share and watch: the phone that counts publishes the score to
   liveGames/{hostUid}; other devices of the group (an iPad on a
   stand, a friend's phone) open it read-only and see it change.
   ============================================================ */

var LIVE_STALE_MS = 3 * 3600e3;   // a board nobody touched for 3 h is ignored
var liveNow = [];                  // other people's live games in my group (v285: only boards that pass liveBoardActive when the list was read)
var _liveCleaned = {}, _liveExpiryT = null, LS_CLEAN_MS = 10 * 60e3;
/** A random id kept on this device, so the board of my OWN phone is not offered to my own iPad logged in with the same account */
function _lsDev() {
  try { var d = localStorage.getItem("godsmash_dev"); if (!d) { d = Math.random().toString(36).slice(2, 10); localStorage.setItem("godsmash_dev", d); } return d; } catch (e) { return "nodev"; }
}
var _liveListUnsub = null, _watchUnsub = null, _watch = null, _shareTimer = null, _shared = false;
var _shareLast = 0, _syncPendingSince = 0, _syncFailed = false, _hbTimer = null, _watchSeenAt = 0, _syncTick = null;
var _watchWait = null, _watchWaitTimer = null, LS_FOLLOW_MS = 15 * 60e3;   // v265: the watched game ended and the board is gone: wait this long for the next game of the same session
var LS_HB_MS = 15000, LS_DELAY_MS = 40000;

/** Publish the running game. The first tap goes out at once; fast taps after it are bundled into one write 250 ms later. */
function lsShare() {
  if (!live || !currentUser || !currentGroupId) return;
  // v285: not ready (a new pair is being picked): write only when a board of this session already exists, so it can say phase "setup" (never live before Start)
  if (!_lsReady(live) && !(_shared && !live.test && _lsSharedSid === live.sid)) return;
  clearTimeout(_shareTimer);
  var wait = Math.max(0, 250 - (Date.now() - _shareLast));
  _shareTimer = setTimeout(_lsSend, wait);
}
/* ---- v283: one scorer per SESSION ----
   A real session has ONE board: liveGames/s_{sid}. It holds the score and who counts it (scorer {uid, dev, name}), the Undo list (hist, last 300 points),
   firstAt, the tournament stand-in data (tour), the game id (gid) and a server heartbeat (hbAt). Only the scorer's device writes it (firestore.rules checks
   scorer.dev on every write). Another phone must "Take over scoring" (a transaction that copies the board and names a new scorer); the old phone sees it
   through its own board listener, stops writing and watches. Practice boards (live.test) stay liveGames/{uid} as before. Phones on v276-v281 still write
   liveGames/{uid}; the lock holds between v283+ phones only. */
var LS_BOARD_MS = 60000;   // a heartbeat older than this = the scorer is gone: another phone takes over without the question
var _lsBoardUnsub = null, _lsBoardId = "", _lsBoardLast = null, _lsSharedSid = "", _lsLostSid = "", _lsOldDone = false;
function _lsBid(sid) { return "s_" + sid; }
function _lsTs() { return typeof firebase !== "undefined" && firebase.firestore && firebase.firestore.FieldValue ? firebase.firestore.FieldValue.serverTimestamp() : Date.now(); }
function _lsMe() {
  var n = "";
  try { n = typeof plainUserName === "function" ? plainUserName(findUser(currentUser.uid)) || "" : ""; } catch (e) {}
  return { uid: currentUser.uid, dev: _lsDev(), name: String(n).slice(0, 60) };
}
/** The device that counts a board: scorer.dev on a session board, dev on an old uid board */
function _lsBoardDev(x) { return x && x.scorer && x.scorer.dev ? x.scorer.dev : x && x.dev; }
function _lsStale(x) { return !x || Date.now() - (x.hbMs || 0) > LS_BOARD_MS; }
/** This phone may take over a session board: a player of it, its creator, or an editor of sessions (the same test as firestore.rules) */
function _lsCanTake(sid) {
  var s = _lsSession(sid);
  if (!s || !currentUser) return false;
  return (s.players || []).indexOf(currentUser.uid) >= 0 || s.createdBy === currentUser.uid || (typeof can === "function" && can("editSession"));
}
/** Is this phone still the scorer? false when the last board snapshot names another device */
function _lsStillScorer() {
  if (!_lsBoardLast || !_lsBoardLast.scorer) return true;
  return _lsBoardLast.scorer.dev === _lsDev();
}
/** The doc this phone writes: the session board, or the per-user board of a practice game */
function _lsRef() { return fsdb.collection("liveGames").doc(live.test ? currentUser.uid : _lsBid(live.sid)); }

/** v285: what the board says the scorer is doing: "setup" (picking the pair, changing game: NOT live), "count" (counting) or "over" (game over, not saved yet) */
function _lsPhase() {
  if (!live || liveMode === "setup" || liveMode === "pick" || !_lsReady(live)) return "setup";
  return live.over ? "over" : "count";
}
function _lsSend() {
  if (!live || !currentUser || !currentGroupId) return;
  if (!live.test && !_lsStillScorer()) { _lsLost(_lsBoardLast, _lsBoardId); return; }   // someone took over: do not write
  _shared = true;
  _shareLast = Date.now();
  if (!_syncPendingSince) _syncPendingSince = Date.now();
  var d = {
    hostId: currentUser.uid, dev: _lsDev(), groupId: currentGroupId, sid: live.sid, type: live.type, a: live.a, b: live.b,
    test: !!live.test, swap: lsSwapped("s"), bo: live.bo || 1, sw: live.sw || { A: 0, B: 0 }, gl: live.gl || [], sa: live.sa, sb: live.sb, serve: live.serve || "A", over: live.over || null, saved: live.saved || 0,
    theme: lsThemeIdx(), tc: _lsTheme().slice(1), startedAt: live.startedAt || Date.now(), updatedAt: Date.now(), hb: Date.now(), phase: _lsPhase()
  };
  if (!live.test) {
    if (!live.gid) live.gid = lsNewGid();
    d.scorer = _lsMe(); d.hist = (live.hist || []).slice(-300); d.firstAt = live.firstAt || null; d.tour = live.tour || null; d.gid = live.gid; d.hbAt = _lsTs();
    d.changes = (live.changes || []).slice(0, 20);
    if (!_lsOldDone) { _lsOldDone = true; fsdb.collection("liveGames").doc(currentUser.uid).delete().catch(function () {}); }   // the per-user board of an older version: gone
  }
  _lsRef().set(d)
    .then(function () { _syncPendingSince = 0; _syncFailed = false; lsSyncUpdate(); })
    .catch(function (e) { _syncFailed = true; lsSyncUpdate(); if (!live.test && e && e.code === "permission-denied") _lsRecheck(); });   // watching is a bonus: counting never fails because of it
  _lsHbStart();
  setTimeout(lsSyncUpdate, 3200);   // still waiting after 3 s: show "Not synced"
}
/** A write was refused: maybe another phone took over before this phone heard of it. Read the board once. */
function _lsRecheck() {
  if (!live || live.test) return;
  var sid = live.sid;
  fsdb.collection("liveGames").doc(_lsBid(sid)).get().then(function (doc) {
    if (!live || live.sid !== sid || !doc.exists) return;
    var x = doc.data();
    if (x.scorer && x.scorer.dev && x.scorer.dev !== _lsDev()) _lsLost(x, doc.id);
  }).catch(function () {});
}
/** While counting, a tiny write every 15 s tells the watchers the phone is alive (a quiet minute is normal, a dead link is not) */
function _lsHbStart() {
  if (_hbTimer) return;
  _hbTimer = setInterval(function () {
    if (!live || !currentUser || document.hidden) return;
    if (live.test) { fsdb.collection("liveGames").doc(currentUser.uid).update({ hb: Date.now() }).catch(function () {}); return; }
    if (!_lsStillScorer()) return;
    _lsRef().update({ hb: Date.now(), hbAt: _lsTs() }).catch(function () {});
  }, LS_HB_MS);
}
/** Stop sharing: the heartbeat, the pending write and the board listener (nothing is deleted here) */
function _lsShareStop() {
  clearTimeout(_shareTimer);
  if (_hbTimer) { clearInterval(_hbTimer); _hbTimer = null; }
  _syncPendingSince = 0; _syncFailed = false; _shared = false;
  _lsBoardWatchStop();
}
/** Exit or finish: remove the board. Only the current scorer deletes a session board (a transaction checks scorer.dev). */
function lsUnshare(sid) {
  _lsShareStop();
  if (!currentUser) return;   // always ask for the delete: after a reload this page no longer knows it shared
  fsdb.collection("liveGames").doc(currentUser.uid).delete().catch(function () {});
  var id = sid || _lsSharedSid;
  _lsSharedSid = ""; _lsBoardLast = null;
  if (!id) return;
  var ref = fsdb.collection("liveGames").doc(_lsBid(id));
  if (typeof fsdb.runTransaction !== "function") { ref.delete().catch(function () {}); return; }
  fsdb.runTransaction(function (tx) {
    return tx.get(ref).then(function (doc) { if (doc.exists && doc.data().scorer && doc.data().scorer.dev === _lsDev()) tx.delete(ref); });
  }).catch(function () {});
}

/** One extra listener on this session's board while counting: it is how the old scorer learns that another phone took over */
function _lsBoardWatchStart() {
  if (!live || live.test || !currentUser || !fsdb || typeof fsdb.collection !== "function") return;
  var id = _lsBid(live.sid);
  if (_lsBoardUnsub && _lsBoardId === id) return;
  _lsBoardWatchStop();
  _lsBoardId = id;
  try {
    _lsBoardUnsub = fsdb.collection("liveGames").doc(id).onSnapshot(function (doc) {
      if (!doc.exists) { _lsBoardLast = null; return; }
      var x = doc.data();
      _lsBoardLast = x;
      if (live && !live.test && liveMode !== "watch" && x.scorer && x.scorer.dev && x.scorer.dev !== _lsDev()) _lsLost(x, doc.id);
    }, function () {});
  } catch (e) { _lsBoardUnsub = null; }
}
function _lsBoardWatchStop() {
  if (_lsBoardUnsub) { try { _lsBoardUnsub(); } catch (e) {} }
  _lsBoardUnsub = null; _lsBoardId = ""; _lsBoardLast = null;
}
/** Another phone is the scorer now: stop writing, drop the local count, keep watching the same board */
function _lsLost(x, id) {
  if (!live || !x || !x.scorer) return;
  _lsLostSid = live.sid;
  _lsShareStop();
  try { localStorage.removeItem(LS_KEY); } catch (e) {}
  live = null; _lsSharedSid = "";
  _lsRemoteStop(); lsChangeClose(); _lsChgHide();
  showToast(t("lsTkLost").replace("{name}", x.scorer.name || t("lsTkNoName")));
  var nd = _lsClean(JSON.parse(JSON.stringify(x))); nd.id = id || _lsBid(nd.sid);
  lsWatch(nd.id, nd);
}

/** The entry check, used by every Live score entry point for a real session. `then` = start or continue scoring as today. */
function lsOpenFor(sid, then) {
  var s = _lsSession(sid);
  if (!sid || !s || !currentUser || typeof fsdb === "undefined" || !fsdb || typeof fsdb.collection !== "function") { then(); return; }
  var fin = false, go = function (fn) { if (fin) return; fin = true; fn(); };
  var ref; try { ref = fsdb.collection("liveGames").doc(_lsBid(sid)); } catch (e) { then(); return; }
  ref.get().then(function (doc) {
    if (!doc.exists) { go(then); return; }
    var x = _lsClean(doc.data()); x.id = doc.id;
    if (!x.scorer || x.scorer.dev === _lsDev()) { go(then); return; }   // this phone counts it
    if (!x.a.length || !x.b.length || x.phase === "setup") { go(function () { _lsTakeDo(sid, x, then, true); }); return; }   // v285: a setup board is not a game: no "X is scoring" sheet; this phone just becomes the scorer and starts fresh
    if (_lsStale(x) || _liveEnded(x)) { go(function () { _lsTakeDo(sid, x, then); }); return; }   // the scorer is gone: no question
    go(function () { _lsOpenSheet(sid, x); });
  }).catch(function () { go(then); });
}
var _lsOpenX = null;
function _lsOpenSheet(sid, x) {
  lsOpenClose();
  _lsOpenX = x;
  var nm = x.scorer.name || t("lsTkNoName"), ago = Math.max(0, Math.round((Date.now() - (x.hbMs || Date.now())) / 1000));
  var teams = byNameAZ(x.a || []).map(getUserName).join(" & ") + " " + x.sa + "–" + x.sb + " " + byNameAZ(x.b || []).map(getUserName).join(" & ");
  var el = document.createElement("div");
  el.id = "lsOpenSheet"; el.className = "sheet-wrap";
  el.onclick = function (e) { if (e.target === el) lsOpenClose(); };
  el.innerHTML = '<div class="sheet ask ask-ask" role="alertdialog" aria-modal="true" aria-labelledby="lsOpenT"><div class="sheet-grab"></div>' +
    '<div class="ask-ico">' + icon("scoreboard", 28) + '</div>' +
    '<div class="sheet-title" id="lsOpenT">' + escapeHtml(t("lsTkOther").replace("{name}", nm)) + '</div>' +
    '<div class="sheet-body">' + escapeHtml(teams) + ' · ' + escapeHtml(t("lsTkAgo").replace("{s}", ago)) + '</div>' +
    '<div class="ask-btns"><button type="button" class="btn-primary ask-yes" onclick="lsOpenWatch(\'' + jsq(sid) + '\')">' + icon("scoreboard", 16) + ' ' + escapeHtml(t("lsWatch")) + '</button>' +
    (_lsCanTake(sid) ? '<button type="button" class="btn-secondary" onclick="lsOpenTake(\'' + jsq(sid) + '\')">' + escapeHtml(t("lsTkBtn")) + '</button>' : '') +
    '<button type="button" class="ask-no" onclick="lsOpenClose()">' + escapeHtml(t("cancel")) + '</button></div></div>';
  document.body.appendChild(el);
}
function lsOpenClose() { var el = document.getElementById("lsOpenSheet"); if (el && el.parentNode) el.parentNode.removeChild(el); }
function lsOpenWatch(sid) {
  var x = _lsOpenX; lsOpenClose();
  if (!x || x.sid !== sid) return;
  var sv = lsLoad();
  if (sv && sv.sid === sid) { try { localStorage.removeItem(LS_KEY); } catch (e) {} if (live && live.sid === sid) live = null; }   // a stale count must not resume
  lsWatch(x.id, x);
}
function lsOpenTake(sid) { var x = _lsOpenX; lsOpenClose(); if (x && x.sid === sid) lsTakeOver(sid, x); }
/** Take over scoring: ask (unless the scorer is gone), then the transaction */
function lsTakeOver(sid, x) {
  if (!x || !x.scorer) return;
  if (_lsStale(x) || _liveEnded(x)) { _lsTakeDo(sid, x, null); return; }
  var nm = x.scorer.name || t("lsTkNoName");
  askConfirm({ title: t("lsTkAsk").replace("{name}", nm), body: t("lsTkAskBody").replace("{sa}", x.sa).replace("{sb}", x.sb), kind: "warn", yes: t("lsTkYes") }, function () { _lsTakeDo(sid, x, null); });
}
/** The transaction: read the board, name this phone the scorer, copy the board into `live`. `fallback` runs when the board is gone (start as today) or the phone is offline. */
function _lsTakeDo(sid, x0, fallback, fresh) {
  var ref = fsdb.collection("liveGames").doc(_lsBid(sid));
  var fail = function (e) {
    if (fallback && e && (e.code === "unavailable" || (typeof navigator !== "undefined" && navigator.onLine === false))) { fallback(); return; }
    showToast(t("lsTkFail"));
  };
  fsdb.runTransaction(function (tx) {
    return tx.get(ref).then(function (doc) {
      if (!doc.exists) return null;
      var x = doc.data(), me = _lsMe();
      var nd = Object.assign({}, x, { scorer: me, hostId: me.uid, dev: me.dev, tkFrom: (x.scorer && x.scorer.dev) || "", hb: Date.now(), updatedAt: Date.now(), hbAt: _lsTs() });
      if (fresh) nd.phase = "setup";   // v285: the board is only claimed; its old content is not adopted
      tx.set(ref, nd);
      return nd;
    });
  }).then(function (nd) {
    if (!nd) { if (fallback) fallback(); else { showToast(t("lsEnded")); } return; }
    if (fresh) { if (fallback) fallback(); return; }
    if (liveMode === "watch") lsWatchStop(true);
    _lsAdopt(nd);
    _lsBoardLast = nd; _lsBoardId = _lsBid(sid); _lsLostSid = "";
    liveMode = "count";
    lsSave();
    showToast(t("lsTkDone"));
    _lsShow();
  }).catch(fail);
}
/** Copy a session board into this phone's running game (score, serve, Undo list, series, tournament data, game id, ends) */
function _lsAdopt(x) {
  var c = _lsClean(JSON.parse(JSON.stringify(x)));
  var hist = (Array.isArray(x.hist) ? x.hist : []).slice(-300).map(function (h) { h = h || {}; return { s: h.s === "B" ? "B" : "A", serve: h.serve === "B" ? "B" : "A" }; });
  live = { sid: c.sid, type: c.type, a: c.a, b: c.b, sa: c.sa, sb: c.sb, serve: c.serve, hist: hist, over: c.over, startedAt: +x.startedAt || Date.now(), saved: Math.max(0, Math.floor(+x.saved) || 0),
    bo: c.bo, sw: c.sw, gl: c.gl, gid: typeof x.gid === "string" && x.gid ? x.gid : lsNewGid(), firstAt: +x.firstAt || null, changes: Array.isArray(x.changes) ? x.changes.slice(0, 20) : [] };
  if (x.tour && typeof x.tour === "object") live.tour = JSON.parse(JSON.stringify(x.tour));
  _lsSwapMem.s = { k: String(c.sid), on: !!x.swap };
  try { localStorage.setItem(LS_SWAP_KEY + "_s", JSON.stringify({ k: String(c.sid), v: x.swap ? 1 : 0 })); } catch (e) {}
  _lsSharedSid = c.sid;
}

/** The small badge at the top: on the counting phone only a warning ("Not synced"), on the watching screen "Live" or "Delayed" */
function lsSyncUpdate() {
  var el = document.getElementById("lsSync");
  if (!el) return;
  var cls = "", txt = "";
  if (liveMode === "watch") {
    var ago = _watchSeenAt ? Date.now() - _watchSeenAt : 0;
    if (typeof navigator !== "undefined" && navigator.onLine === false) { cls = "bad"; txt = t("lsSyncOffline"); }
    else if (_watchWait) { txt = ""; }   // v265: waiting for the next game: the phone is not writing, that is normal
    else if (ago > LS_DELAY_MS) { cls = "warn"; txt = t("lsSyncDelayed").replace("{s}", Math.round(ago / 1000)); }
    else { cls = "ok"; txt = t("lsSyncLive"); }
  } else if (live && _shared) {
    var stuck = _syncPendingSince && Date.now() - _syncPendingSince > 3000;
    if (_syncFailed || stuck || (typeof navigator !== "undefined" && navigator.onLine === false)) { cls = "bad"; txt = t("lsSyncNot"); }
  }
  el.hidden = !txt;
  el.className = "ls-sync" + (cls ? " " + cls : "");
  el.textContent = txt;
  if ((txt || liveMode === "watch") && !_syncTick) _syncTick = setInterval(lsSyncUpdate, 3000);
  if (!txt && liveMode !== "watch" && _syncTick) { clearInterval(_syncTick); _syncTick = null; }
}
["online", "offline"].forEach(function (n) { window.addEventListener(n, function () { if (document.body.classList.contains("live-on")) lsSyncUpdate(); }); });
document.addEventListener("visibilitychange", function () {
  // Back on the screen: push the current score so the watchers catch up at once
  if (!document.hidden && live && _shared && document.body.classList.contains("live-on")) _lsSend();
});

/** The game (session) this board belongs to was ended or cancelled: the board must go too (practice boards have no session) */
function _liveEnded(x) {
  var ses = x.test ? null : _lsSession(x.sid);
  return !!ses && (ses.status === "completed" || ses.status === "cancelled" || sessionStep(ses) === 3);
}

/** A running game written by another phone is data from the network: only plain numbers, ids and the known words get through (v211) */
function _lsClean(x) {
  var n = function (v, hi) { v = Math.floor(+v); return isFinite(v) && v > 0 ? Math.min(v, hi || 99) : 0; };
  var ids = function (l) { return (Array.isArray(l) ? l : []).slice(0, 4).map(jsq).filter(Boolean); };
  var sw = x.sw && typeof x.sw === "object" ? x.sw : {};
  x.sa = n(x.sa); x.sb = n(x.sb); x.bo = Math.max(1, Math.min(5, n(x.bo, 5) || 1));
  x.a = ids(x.a); x.b = ids(x.b); x.sw = { A: n(sw.A, 5), B: n(sw.B, 5) };
  x.gl = (Array.isArray(x.gl) ? x.gl : []).slice(0, 9).map(function (g) { g = g || {}; return { a: n(g.a), b: n(g.b) }; });
  x.serve = x.serve === "B" ? "B" : "A"; x.over = x.over === "A" || x.over === "B" ? x.over : null;
  x.theme = n(x.theme, 99);
  var tcs = Array.isArray(x.tc) ? x.tc.slice(0, 4).map(String) : [];   // v287: the scorer's four team colours (older phones send only theme)
  x.tc = tcs.length === 4 && tcs.every(function (c) { return /^#[0-9a-fA-F]{6}$/.test(c); }) ? tcs : null; x.test = !!x.test; x.swap = x.swap === true;
  var sc = x.scorer && typeof x.scorer === "object" ? x.scorer : null;   // v283: session board: who counts it, and when the phone last said it is alive
  x.scorer = sc ? { uid: jsq(String(sc.uid || "")), dev: String(sc.dev || "").slice(0, 20), name: String(sc.name || "").slice(0, 60) } : null;
  var hb = x.hbAt;
  x.hbMs = hb && typeof hb.toMillis === "function" ? hb.toMillis() : typeof hb === "number" ? hb : (+x.hb || +x.updatedAt || 0);
  x.phase = x.phase === "setup" || x.phase === "count" || x.phase === "over" ? x.phase : "";   // v285 ("" = a board of an older version)
  return x;
}
/** v285: THE one test for "this board is a game being played now", used by every reader (Home banner, Playing-now card, group list, entry check).
    Active = both teams filled, the scorer is counting or on the game-over screen (phase count/over; an older board without phase counts as counting),
    and the heartbeat is fresh: hbAt (session board) or hb / updatedAt (older uid board) younger than LS_ACTIVE_MS. `g` may be raw or cleaned. */
var LS_ACTIVE_MS = 90000;
function liveBoardActive(g, now) {
  if (!g || !Array.isArray(g.a) || !Array.isArray(g.b) || !g.a.length || !g.b.length) return false;
  if (g.phase === "setup") return false;
  var hb = g.hbMs;
  if (hb == null) { var h = g.hbAt; hb = h && typeof h.toMillis === "function" ? h.toMillis() : typeof h === "number" ? h : (+g.hb || +g.updatedAt || 0); }
  return hb > 0 && (now == null ? Date.now() : now) - hb < LS_ACTIVE_MS;
}
/** Which games are being counted now by others in my group (for the Home banner) */
function liveWatchStart() {
  if (_liveListUnsub || !currentUser || !currentGroupId) return;
  _liveListUnsub = groupScoped(fsdb.collection("liveGames")).onSnapshot(function (snap) {
    var list = [], boards = {};
    snap.forEach(function (d) { var x = d.data(); if (d.id.indexOf("s_") === 0 && x && x.sid) boards[x.sid] = 1; });   // v282: sessions that have a session board
    snap.forEach(function (d) {
      var x = _lsClean(d.data()); x.id = d.id;
      var ended = _liveEnded(x), sess = d.id.indexOf("s_") === 0;
      if (ended && x.hostId === currentUser.uid && !live) d.ref.delete().catch(function () {});
      if (!sess && !x.test && boards[x.sid]) return;   // an older phone's board of a session that has a session board: the session board wins
      if (sess && !_liveCleaned[d.id] && x.hbAt && x.hbMs && Date.now() - x.hbMs > LS_CLEAN_MS && !(live && live.sid === x.sid)) { _liveCleaned[d.id] = 1; d.ref.delete().catch(function () {}); }   // v285: a dead session board (10 min, the rules allow any member): once per board per run
      if (_lsBoardDev(x) !== _lsDev() && !ended && liveBoardActive(x)) list.push(x);   // v285: one predicate
    });
    liveNow = list;
    clearTimeout(_liveExpiryT);   // a board whose phone died sends no more snapshots: look again when its heartbeat would be too old
    if (list.length) _liveExpiryT = setTimeout(function () { liveNow = liveNow.filter(function (g) { return liveBoardActive(g); }); if (typeof refreshCurrentPage === "function" && currentPage === "home") refreshCurrentPage("live"); }, LS_ACTIVE_MS + 2000);
    if (_watchWait) lsFollowFromList();   // v265: the watching screen is waiting for the next game: this listener sees it start (no extra read)
    if (typeof refreshCurrentPage === "function" && currentPage === "home") refreshCurrentPage("live");
  }, function (e) { dbOnError(e, "liveGames"); });
}
function liveWatchStop() {
  if (_liveListUnsub) { _liveListUnsub(); _liveListUnsub = null; }
  liveNow = [];
  lsWatchStop(true);
}

/** Home banner: one tap on a running game of the group */
function liveNowHtml() {
  return liveNow.filter(function (g) { return !_liveEnded(g) && liveBoardActive(g); }).map(function (g) {
    return '<div class="home-live-wrap"><button type="button" class="home-live" onclick="lsWatch(\'' + jsq(g.id) + '\')">' + icon("scoreboard", 22) +
      '<span><b>' + t("lsLiveNow") + (g.test ? ' \u00B7 ' + t("lsTestBadge") : '') + '</b><small>' + g.sa + ' \u2013 ' + g.sb + ' \u00B7 ' + (g.a || []).concat(g.b || []).map(getUserName).join(", ") + '</small></span><i>' + t("lsWatch") + '</i></button></div>';
  }).join("");
}

function lsWatch(id, g0) {
  var g = g0 || liveNow.filter(function (x) { return x.id === id; })[0];
  if (!g) return;
  _watch = g; live = null; liveMode = "watch"; _watchSeenAt = Date.now(); _lsFollowWaitStop();
  if (_watchUnsub) _watchUnsub();
  _watchUnsub = fsdb.collection("liveGames").doc(id).onSnapshot(function (doc) {
    if (!doc.exists) {
      // v265: the scorer saved the finished game (the board is removed): stay on the result and wait for the next game of this session
      if (_watch && _watch.over && liveMode === "watch") { _lsFollowWaitStart(); return; }
      showToast(t("lsEnded")); lsWatchStop(); return;
    }
    if (!doc.metadata.fromCache) _watchSeenAt = Date.now();
    var nd = _lsClean(doc.data());
    if (nd.phase === "setup") {   // v285: the scorer is picking the next pair: stay on the result and wait, like a removed board (the next Start flips it to count)
      if (_watch && _watch.over && liveMode === "watch") { if (!_watchWait) _lsFollowWaitStart(); return; }
      showToast(t("lsEnded")); lsWatchStop(); return;
    }
    // An older update that arrives late must not roll the score back
    if (_watch && _watch.id === doc.id && (nd.updatedAt || 0) < (_watch.updatedAt || 0)) { lsSyncUpdate(); return; }
    var kind = lsFollowKind(_watch, nd);
    if (kind === "other") { showToast(t("lsEnded")); lsWatchStop(); return; }   // the phone moved on to another session: do not follow it
    if (kind === "next") { nd.id = doc.id; _lsFollowGo(nd); return; }
    var changed = !_watch || nd.updatedAt !== _watch.updatedAt;
    var sideMoved = !!_watch && _watch.id === doc.id && !!_watch.swap !== !!nd.swap;   // v269: the scorer changed ends
    _watch = nd; _watch.id = doc.id;
    if (liveMode === "watch") {
      if (changed) lsRender(); else lsSyncUpdate();
      if (sideMoved) { _lsSwapAnim(); showToast(t("lsSidesChanged")); }
    }
  }, function () { if (_watchWait) return; lsWatchStop(); });   // while waiting, the group list listener still sees the next game
  _lsShow();
}

/* ---- v265: the watching screen follows the next game of the same session ----
   One phone counts a whole session (liveGames/{hostUid}). When a game ends the board is rewritten (Save and next match) or removed and
   written again (a tournament game: the phone goes back to the tournament screen and starts the next one). The screen that watches keeps
   the doc listener it already has and the group list listener of Home; no new listener and no polling. */
/** What a new board state means for the screen that shows `prev`: "next" = a new game of the same session began, "other" = another session,
    "update" = the same game moved on, "keep" = nothing to compare */
function lsFollowKind(prev, nd) {
  if (!prev || !nd) return "keep";
  if (prev.sid !== nd.sid) return "other";
  if (prev.over && !nd.over) return "next";
  return "update";
}
/** "A + B vs C + D" for the toast */
function lsFollowTeams(g) {
  var nm = function (u) { return lsMockName(u) || plainUserName(findUser(u)); };
  return byNameAZ(g.a || []).map(nm).join(" + ") + " vs " + byNameAZ(g.b || []).map(nm).join(" + ");
}
function _lsFollowWaitStart() {
  if (_watchWaitTimer) clearTimeout(_watchWaitTimer);
  _watchWait = { sid: _watch.sid, id: _watch.id };
  _watchWaitTimer = setTimeout(function () { _watchWaitTimer = null; if (!_watchWait) return; _watchWait = null; showToast(t("lsEnded")); lsWatchStop(); }, LS_FOLLOW_MS);
  if (liveMode === "watch") lsRender();
}
function _lsFollowWaitStop() {
  if (_watchWaitTimer) { clearTimeout(_watchWaitTimer); _watchWaitTimer = null; }
  _watchWait = null;
}
/** Switch the watching screen to the new game: short slide-in and a toast */
function _lsFollowGo(nd) {
  var id = _watch && _watch.id;
  _lsFollowWaitStop();
  _watch = nd; _watch.id = nd.id || id; _watchSeenAt = Date.now();
  if (liveMode === "watch") {
    var el = document.getElementById("liveScreen");
    if (el) { el.classList.add("ls-follow"); setTimeout(function () { el.classList.remove("ls-follow"); }, 800); }
    lsRender();
  }
  showToast(t("lsNextUp").replace("{teams}", lsFollowTeams(nd)));
}
/** The group list shows the board of the game being watched again: switch to it when it is a new game of the same session */
function lsFollowFromList() {
  if (!_watchWait || !_watch) return;
  var nd = null;
  liveNow.forEach(function (x) { if (x.id === _watch.id) nd = x; });
  if (!nd || (nd.updatedAt || 0) < (_watch.updatedAt || 0)) return;
  var kind = lsFollowKind(_watch, nd);
  if (kind === "next") _lsFollowGo(nd);
  else if (kind === "other") { showToast(t("lsEnded")); lsWatchStop(); }
}
function lsWatchStop(quiet) {
  _lsFollowWaitStop();
  if (_watchUnsub) { _watchUnsub(); _watchUnsub = null; }
  if (_syncTick) { clearInterval(_syncTick); _syncTick = null; }
  _watch = null;
  if (liveMode === "watch") { liveMode = "count"; if (!quiet) lsClose(); else { var el = document.getElementById("liveScreen"); if (el) { el.classList.remove("on"); el.innerHTML = ""; } document.body.classList.remove("live-on"); _lsWake(false); } }
}

function _lsWatchHtml() {
  var g = _watch;
  if (!g) return "";
  var th = g.tc && g.tc.length === 4 ? [""].concat(g.tc) : LS_THEMES[g.theme >= 0 && g.theme < LS_THEMES.length ? g.theme : 0];
  var cap = maxPoints(), gp = lsGamePoint(g.sa, g.sb, cap);
  var bo = g.bo || 1, need = Math.ceil(bo / 2), sw = g.sw || { A: 0, B: 0 };
  var won = function (side) { return bo > 1 ? flipBoardHtml(side, _lsShown(g).sw, _lsShown(g).gl) : ''; };
  var half = function (side) {
    var score = side === "A" ? g.sa : g.sb, from = side === "A" ? th[1] : th[3], to = side === "A" ? th[2] : th[4];
    var ids = byNameAZ(side === "A" ? g.a : g.b);
    return '<div class="ls-half ls-watch' + _lsWinCls(side, g) + '" style="background:linear-gradient(160deg,' + from + ',' + to + ')">' + _lsConfetti(side, g) +
      '<div class="ls-info">' + _lsCrown(side, g) + '<div class="ls-serve-slot">' + (g.serve === side && !g.over ? serveShuttleHtml(64, "ls-serve-big") : '') + '</div>' +
      '<div class="ls-head"><div class="ls-team">' + t("lsTeam") + ' ' + side + '</div>' +
      '<div class="ls-chips">' + _lsTeam(side, ids) + '</div></div><div class="ls-score" data-d="' + String(score).length + '">' + score + '</div>' + won(side) + '</div></div>';
  };
  var ord = _lsOrder("w");
  var html = half(ord[0]) + half(ord[1]) + '<div id="lsSync" class="ls-sync" hidden></div>';
  html += '<button type="button" class="ls-exit" onclick="lsWatchStop()">' + icon("back", 18) + ' ' + t("lsExit") + '</button>';
  if (g.scorer && !g.test && _lsCanTake(g.sid)) html += '<button type="button" class="ls-take" onclick="lsTakeOver(_watch.sid, _watch)">' + icon("scoreboard", 16) + ' ' + t(_lsLostSid === g.sid ? "lsTkBack" : "lsTkBtn") + '</button>';   // v283
  html += '<div class="ls-mid"><span class="ls-pill">' + icon("scoreboard", 14) + ' ' + (_watchWait ? t("lsWaitNext") : t("lsWatching") + (g.test ? ' \u00B7 ' + t("lsTestBadge") : '') + ' \u00B7 ' + t("lsGameN").replace("{n}", bo > 1 ? sw.A + sw.B + 1 : (g.saved || 0) + 1) + (bo > 1 ? ' \u00B7 ' + _boLabel(bo) : '')) + '</span>' + _lsSwapBtn() + '</div>';
  if (gp && !g.over) html += '<div class="ls-gp"><span>' + t("lsGamePoint") + ' \u00B7 ' + t("lsTeam") + ' ' + gp + '</span></div>';
  if (g.over) {
    var aft = { A: sw.A + (g.over === "A" ? 1 : 0), B: sw.B + (g.over === "B" ? 1 : 0) }, done = bo > 1 && (aft[g.over] >= (bo === 2 ? 2 : need) || aft.A + aft.B >= bo), drawn = done && aft.A === aft.B;
    html += '<div class="ls-gp"><span>' + icon("medal", 14) + ' ' + (drawn ? t("lsMatchDraw").replace("{a}", aft.A).replace("{b}", aft.B) : done ? t("lsMatchWins").replace("{team}", t("lsTeam") + " " + g.over).replace("{a}", aft.A).replace("{b}", aft.B) : t("lsWins").replace("{team}", t("lsTeam") + " " + g.over)) + '</span></div>';
  }
  return html;
}

/* iOS Safari can still start a pinch zoom while the live screen is open: stop it (taps are not touched, so spamming + / - still counts every tap) */
["gesturestart", "gesturechange"].forEach(function (n) {
  document.addEventListener(n, function (e) { if (document.body.classList.contains("live-on")) e.preventDefault(); });
});
