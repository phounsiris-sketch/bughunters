/* Run: node tests/push-native-v289.test.js — native push payloads (push/payload.js) and the runner hand-over. */
const assert = require("assert");
const path = require("path");
const P = require(path.join(__dirname, "..", "push", "payload.js"));
const { loadData } = require(path.join(__dirname, "..", "push", "runner.js"));

// platform: old/unknown = web
assert.strictEqual(P.tokenPlatform({ at: 1, ua: "x" }), "web");
assert.strictEqual(P.tokenPlatform(1), "web");
assert.strictEqual(P.tokenPlatform(undefined), "web");
assert.strictEqual(P.tokenPlatform({ platform: "web" }), "web");
assert.strictEqual(P.tokenPlatform({ platform: "weird" }), "web");
assert.strictEqual(P.tokenPlatform({ platform: "android" }), "android");
assert.strictEqual(P.tokenPlatform({ platform: "ios" }), "ios");

// routes
const A = "https://x.github.io/bughunters/";
assert.deepStrictEqual(P.routeOf(A + "#session=abc-1"), { route: "session", id: "abc-1" });
assert.deepStrictEqual(P.routeOf(A + "#group=g_9"), { route: "group", id: "g_9" });
["polls", "payments", "public", "buddies", "settings"].forEach((r) => assert.deepStrictEqual(P.routeOf(A + "#" + r), { route: r, id: "" }));
assert.deepStrictEqual(P.routeOf(A), { route: "home", id: "" });
assert.deepStrictEqual(P.routeOf(undefined), { route: "home", id: "" });

// split: legacy tokens (value 1, or {at,ua}) all go to web, order kept
const meta = { w1: { at: 1, ua: "u" }, w2: 1, a1: { platform: "android" }, i1: { platform: "ios" } };
const sp = P.splitTokens(["w1", "a1", "w2", "i1", "gone"], meta);
assert.deepStrictEqual(sp.web, ["w1", "w2", "gone"]);
assert.deepStrictEqual(sp.native, [{ token: "a1", platform: "android" }, { token: "i1", platform: "ios" }]);
assert.deepStrictEqual(P.splitTokens(["t"], undefined), { web: ["t"], native: [] });

// web payload is byte-for-byte the old one
const m = { uid: "u", title: "T", body: "B", link: A + "#session=s1" };
assert.deepStrictEqual(P.webMulticast(["t1"], m), {
  tokens: ["t1"], notification: { title: "T", body: "B" }, data: { tag: m.link },
  webpush: { fcmOptions: { link: m.link }, notification: { tag: m.link } }
});
assert.strictEqual(P.webMulticast(["t"], Object.assign({ tag: "poll-1" }, m)).data.tag, "poll-1");

// android
const an = P.nativeMessage("tok", "android", Object.assign({ tag: "poll-1" }, m));
assert.strictEqual(an.token, "tok");
assert.strictEqual(an.android.priority, "high");
assert.strictEqual(an.android.notification.channelId, "godsmash_default");
assert.deepStrictEqual(an.data, { tag: "poll-1", route: "session", id: "s1" });
assert.ok(!an.apns && !an.webpush);
Object.values(an.data).forEach((v) => assert.strictEqual(typeof v, "string"));
// ios
const io = P.nativeMessage("tok", "ios", m);
assert.strictEqual(io.apns.headers["apns-priority"], "10");
assert.strictEqual(io.apns.payload.aps.sound, "default");
assert.ok(!io.android && !io.webpush);
assert.deepStrictEqual(io.notification, { title: "T", body: "B" });

// dead codes
assert.ok(P.isDeadCode("messaging/registration-token-not-registered"));
assert.ok(P.isDeadCode("messaging/invalid-registration-token"));
assert.ok(!P.isDeadCode("messaging/internal-error"));

// runner: tokens list unchanged, platform map added, same number of reads
(async () => {
  const docs = { pushTokens: [{ id: "u1", data: { lang: "en", tokens: { w: { at: 1 }, n: { platform: "android" } } } }] };
  const store = { async all(c) { return docs[c] || []; }, async query() { return []; } };
  const d = await loadData(store, Date.now());
  assert.deepStrictEqual(d.tokens, { u1: ["w", "n"] });
  assert.strictEqual(d.platforms.u1.n.platform, "android");
  assert.strictEqual(d.reads, 1);
  console.log("push-native-v289: all passed");
})().catch((e) => { console.error(e); process.exit(1); });
