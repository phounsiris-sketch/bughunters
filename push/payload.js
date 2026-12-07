/* v289 native push: pure payload builders for the sender (no Firebase here, tests load this file).
   Token contract: push/NATIVE-TOKENS.md. Web tokens (no `platform` field) keep the exact payload used before. */

const ANDROID_CHANNEL = "godsmash_default";

/** "web" | "android" | "ios". Anything unknown or old (no platform, or the legacy value 1) is web. */
function tokenPlatform(entry) {
  const p = entry && typeof entry === "object" ? entry.platform : null;
  return p === "android" || p === "ios" ? p : "web";
}

/** Link of a push ("https://app/#session=ID") -> { route, id } for the native app's notification tap */
function routeOf(link) {
  const h = String(link || "").replace(/^[^#]*/, "");
  let m = h.match(/^#session=([\w-]+)/);
  if (m) return { route: "session", id: m[1] };
  m = h.match(/^#group=([\w-]+)/);
  if (m) return { route: "group", id: m[1] };
  const named = { "#polls": "polls", "#payments": "payments", "#public": "public", "#buddies": "buddies", "#settings": "settings" };
  return { route: named[h] || "home", id: "" };
}

/** Per user: split the user's token list into web tokens and native [{token, platform}] using the stored token map */
function splitTokens(list, meta) {
  const web = [], native = [];
  (list || []).forEach((tk) => {
    const p = tokenPlatform(meta && meta[tk]);
    if (p === "web") web.push(tk); else native.push({ token: tk, platform: p });
  });
  return { web, native };
}

/** UNCHANGED web payload (for sendEachForMulticast) */
function webMulticast(tokens, m) {
  return {
    tokens,
    notification: { title: m.title, body: m.body },
    // Same tag = the new banner replaces the previous one for that poll
    data: { tag: m.tag || m.link },
    webpush: { fcmOptions: { link: m.link }, notification: { tag: m.tag || m.link } }
  };
}

/** One message for messaging().send / sendEach, for an android or ios token */
function nativeMessage(token, platform, m) {
  const tag = String(m.tag || m.link || "");
  const r = routeOf(m.link);
  const msg = {
    token,
    notification: { title: m.title, body: m.body },
    data: { tag, route: r.route, id: r.id }   // FCM data values must be strings
  };
  if (platform === "android") {
    msg.android = { priority: "high", notification: { channelId: ANDROID_CHANNEL, tag: tag.slice(0, 200) } };
  } else {
    msg.apns = {
      headers: { "apns-priority": "10" },
      payload: { aps: { sound: "default", "thread-id": tag.slice(0, 200) } }
    };
  }
  return msg;
}

const DEAD = ["messaging/registration-token-not-registered", "messaging/invalid-registration-token"];
const isDeadCode = (code) => DEAD.includes(code);

module.exports = { ANDROID_CHANNEL, tokenPlatform, routeOf, splitTokens, webMulticast, nativeMessage, isDeadCode };
