/* Restore a backup.json into the TEST Firebase project, then compare counts.
   Env: FIREBASE_SERVICE_ACCOUNT_TEST (target, written), FIREBASE_SERVICE_ACCOUNT (live, count() only),
        BACKUP_FILE (default backup.json).
   Guards: aborts if the target is godsmash-badminton, if either key is missing,
   or if both keys name the same project. Live is never written to: the only
   function that touches the live client is liveCount(), which calls count().
   Documents are written like restore.js: same ids, { __ts: ms } -> Timestamp,
   nested maps/arrays revived recursively, batches of 400. The backup format
   (backup.js) holds top-level collections only, so there are no subcollections. */
const fs = require("fs");
const admin = require("firebase-admin");

const LIVE_ID = "godsmash-badminton";

function die(msg) { console.error("ERROR: " + msg); process.exit(1); }

function parseKey(name) {
  const raw = process.env[name];
  if (!raw || !raw.trim()) die(`${name} is missing or empty.`);
  let k;
  try { k = JSON.parse(raw); } catch (e) { die(`${name} is not valid JSON.`); }
  if (!k.project_id) die(`${name} has no project_id.`);
  return k;
}

function revive(v) {
  if (Array.isArray(v)) return v.map(revive);
  if (v && typeof v === "object") {
    if (Object.keys(v).length === 1 && typeof v.__ts === "number") return admin.firestore.Timestamp.fromMillis(v.__ts);
    const o = {}; Object.keys(v).forEach((k) => (o[k] = revive(v[k]))); return o;
  }
  return v;
}

async function main() {
  const testKey = parseKey("FIREBASE_SERVICE_ACCOUNT_TEST");
  const liveKey = parseKey("FIREBASE_SERVICE_ACCOUNT");
  if (testKey.project_id === LIVE_ID) die(`TEST key names the live project (${LIVE_ID}). Refusing.`);
  if (testKey.project_id === liveKey.project_id) die("TEST and live keys name the same project. Refusing.");
  if (liveKey.project_id !== LIVE_ID) console.log(`Note: live key project is ${liveKey.project_id}, not ${LIVE_ID}.`);
  console.log(`Target (write): ${testKey.project_id}   Live (count only): ${liveKey.project_id}`);

  const testApp = admin.initializeApp({ credential: admin.credential.cert(testKey) }, "test");
  const liveApp = admin.initializeApp({ credential: admin.credential.cert(liveKey) }, "live");
  const testDb = testApp.firestore();
  const liveDb = liveApp.firestore();
  if (testApp.options.credential === liveApp.options.credential) die("Internal: apps share a credential.");

  // The ONLY place the live client is used. Read-only count() aggregation.
  async function liveCount(col) {
    if (typeof col !== "string" || !col) throw new Error("liveCount: bad collection name");
    const q = liveDb.collection(col);
    if (typeof q.count !== "function") throw new Error("liveCount: count() unavailable; refusing to touch live");
    const snap = await q.count().get();
    return snap.data().count;
  }

  const data = JSON.parse(fs.readFileSync(process.env.BACKUP_FILE || "backup.json", "utf8"));
  const names = Object.keys(data.collections);
  console.log(`Backup from ${new Date(data.exportedAt).toISOString()}: ${names.length} collection(s)`);

  let written = 0;
  for (const c of names) {
    const docs = data.collections[c];
    const ids = Object.keys(docs);
    for (let i = 0; i < ids.length; i += 400) {
      const batch = testDb.batch();
      ids.slice(i, i + 400).forEach((id) => batch.set(testDb.collection(c).doc(id), revive(docs[id])));
      await batch.commit();
    }
    written += ids.length;
    console.log(`  wrote ${c}: ${ids.length}`);
  }
  console.log(`Done: ${written} document(s) written to ${testKey.project_id}.`);

  // Compare. Include collections that exist in test but not in the backup.
  const testCols = (await testDb.listCollections()).map((c) => c.id);
  const all = Array.from(new Set(names.concat(testCols))).sort();
  const rows = [];
  let bad = 0;
  for (const c of all) {
    const b = data.collections[c] ? Object.keys(data.collections[c]).length : 0;
    const t = (await testDb.collection(c).count().get()).data().count;
    const l = await liveCount(c);
    const ok = b === t;
    if (!ok) bad++;
    rows.push({ collection: c, backup: b, test: t, live: l, "live-backup": (l - b >= 0 ? "+" : "") + (l - b), "backup=test": ok ? "OK" : "MISMATCH" });
  }
  console.table(rows);
  const sum = (k) => rows.reduce((a, r) => a + r[k], 0);
  console.log(`Totals: backup ${sum("backup")}, test ${sum("test")}, live ${sum("live")}`);
  if (bad) die(`${bad} collection(s) where backup != test.`);
  console.log("PASS: every collection backup == test. (live differences are informational only.)");
}

main().catch((e) => { console.error("ERROR:", e.message); process.exit(1); });
