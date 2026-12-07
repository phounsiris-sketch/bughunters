# Godsmash photo storage (design, not deployed)

Rules (owner): profile 1 per user; gadgets max 10; stories max 5 (kept until removed/replaced). Replace/remove deletes the old file (no history, no orphans). Compress on the phone: <= 1080 px long side, WebP/JPEG q~75, 200 px thumb, EXIF/GPS stripped, <= 1 MB/file. Free first.

## Today (web app, origin/main 2c642df)
- No Cloud Storage use at all: no firebase-storage SDK is loaded; `firebase-config.js` only names a `storageBucket`.
- Every photo is a base64 data URL inside Firestore: avatar = `users/{uid}.avatarUrl` (data URL), gadget/story/receipt/group photos = `images/{id}.data` referenced as `img:<id>`, court photos inline. Resized in the browser (`resizeImageToDataUrl`, 256-1000 px, JPEG q0.8).
- Story = `users/{uid}.story[{img,at}]` (max 5, app-enforced), gadgets = `gear/{id}` (max 10, UI-enforced only), story visibility = `vis.story` (app-side).
- Old photo deletion exists for story (`images/{id}` delete) but not as a rule-level guarantee.

## Options
A. Cloud Storage (this folder: `storage.rules`, `photo_service.dart`). Real 1080 px photos. Needs the default bucket = Blaze plan on this project (see report). Cost: Blaze with the free allowance (5 GB stored, 1 GB/day download, US regions) is 0 USD at this scale; set a budget alert.
B. Free fallback (`inline_thumb_backend.dart`): thumbnail-only base64 in Firestore, one doc per photo, <= 100 KB (~400 px). No full-size photo; reads count against Spark 50k/day. Works today with no console change except rules.

## Data model
`photoIndex/{uid}` = `{ profile, gadgets[<=10], stories[<=5], updatedAt }`, entry = `{id: slot, v: a|b, at, w, h}`. Slots are fixed ids (g0-g9, s0-s4); a/b alternates on replace. Files: `users/{uid}/{profile|gadgets/{slot}|stories/{slot}}/{main|thumb}_{a|b}`.
Max files per user: 4 + 40 + 20 = 64 (rules enforce this because slot ids are fixed). Typical use ~150 KB main + ~8 KB thumb.

## Flow (safe order)
compress -> upload new version -> transaction switches index (limits re-checked) -> delete old files. Any failure before the switch deletes the new files; after it, `sweep()` removes leftovers (files not in the index and older than 10 min).
App side: deleting a gear doc or a story must call `removePhoto`. Existing base64 photos need a one-off migration (not written).

## Caveats
- Storage rules cannot count files; the slot scheme does it. Content-type is client-supplied; size caps hold regardless.
- Download URLs carry a token: anyone with a URL can read it. `vis.story = me` is enforced for direct reads; `groups` stays app-level.
- Code was written without a Dart/Flutter toolchain here: not compiled, tests not run.
