# Godsmash Flutter app

Native rebuild of the Godsmash web app (`../js`, v288). Build happens in CI (`.github/workflows/flutter-apk.yml`), there is no local Flutter.

## P0 core package (`lib/core/`)

Feature packages (P1 to P6) import **only** `package:godsmash/core/core.dart` and put their code in `lib/features/<name>/`.

| What | Where | Use |
|---|---|---|
| Environment | `core/env/` | `AppEnv`, `appEnvProvider`, `envBannerBuilder` |
| Models (every Firestore collection) | `core/models/` | `SessionDoc.fromMap(id, map)`, `.toMap()`, typed getters, raw map kept whole |
| Repositories | `core/data/`, `reposProvider` | `ref.watch(reposProvider).sessions.watchGroup(gid)`, `.patch(id, {...})` |
| Providers | `core/state/providers.dart` | auth, current group, member, `can('editBill')`, shared streams |
| Router | `core/router/`, `lib/app_routes.dart` | route names = web page ids, placeholders for the rest |
| i18n | `core/i18n/`, `assets/i18n/` | `context.t('key', {'n': 3})`, `t('key')` |
| Theme tokens | `core/theme/` | `AppTokens.of(context)`, `themeChoiceProvider`, `Specials`, `LiveColors`, `Gs` |
| Logic with web parity | `core/logic/` | `computeLedger`, `computeStats` (Elo), `jsRound`, `stableSorted`, `localeCompare` |

### Environment switch

```
flutter build apk --dart-define=GS_ENV=test|live
```

* `GS_ENV=test` is the **default**. Project `godsmash-test`. Needs its web config: `GS_TEST_API_KEY`, `GS_TEST_APP_ID`, `GS_TEST_SENDER_ID` (a missing one opens a "Build configuration missing" screen that names it).
* `GS_ENV=live` is the public config of `godsmash-badminton` (same as the web app). **Read only** unless `--dart-define=GS_ALLOW_LIVE_WRITES=true`.
* Every screen shows the environment: an orange `TEST DATA` strip on test builds, `LIVE - read only` or red `LIVE - writes ON` on live builds.
* One rule decides writes: `WriteGuard.allowed` (env=test, or live with GS_ALLOW_LIVE_WRITES). Every write goes through `GuardedWriter`, and `test/core/no_raw_writes_test.dart` fails if a Firestore write call appears anywhere else.

CI (`workflow_dispatch`) has inputs `env` (test, live) and `allow_live_writes`; a push builds the test APK. Repository variables (or secrets) `GS_TEST_API_KEY`, `GS_TEST_APP_ID`, `GS_TEST_SENDER_ID` carry the test web config.

### Writing to Firestore

Models keep the raw map, so a read-modify-write never drops a field the web added later. `firestore.rules` use strict `hasOnly` key lists for `userPrivate.health`, `userPrivate.mine`, `groups/{gid}/hallOfFame` and `liveGames/s_{sid}.scorer`; `RuleKeys` checks them before the write. Prefer `repo.patch(id, {...})` (only the changed fields) over `repo.put(doc)` where the rules say `changed().hasOnly([...])`. `FieldOp.serverTimestamp` is the marker for `FieldValue.serverTimestamp()` (needed for `liveGames.hbAt`).

Data model differences found while reading the rules (the inventory said otherwise): `health` lives in `userPrivate/{uid}`, not in `users`; an invite is answered with `accepted` or `ignored`; the review fields are `stars`, `comment`, `sessionId`, `restaurantId`.

### Golden fixtures

`node flutter_app/tool/make_fixtures.js` (repo root) runs the web's own `computeLedger`, `computeStats`, stats-core and the tournament engine and writes `test/fixtures/*.json`. CI runs it before `flutter test`. `ledger_parity_test.dart` and `elo_parity_test.dart` compare the Dart ports against them.

### i18n

`python3 flutter_app/tool/extract_i18n.py` pulls the EN and LA strings from `origin/main:js/i18n.js` into `assets/i18n/en.json` and `la.json` (2,055 keys each, same key names as the web). Flutter-only strings go in `fl_en.json` / `fl_la.json` with the prefix `fl_`.

**The Lao text has never been reviewed by a native speaker.** The owner reviews it later; that never blocks a build.

### Theme tokens

`python3 flutter_app/tool/gen_tokens.py` regenerates `core/theme/app_tokens.dart` and `app_palettes.dart` from `css/styles.css`: 10 palettes (navy, violet, court, clean, midnight; mint, lilac, sky, paper, sunrise) and 8 specials (colours only; the canvas effects are P1). The running app keeps the simple Material look from `lib/theme.dart` and attaches the navy / mint tokens as a theme extension.
