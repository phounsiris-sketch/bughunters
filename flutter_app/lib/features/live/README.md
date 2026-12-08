# P3 `live` - live score, add/correct score, Games tab

Port of `js/livescore.js` (v288) and the Games tab of `js/stats.js`. All writes go through `services/live_write_gate.dart`
(`liveWrite`), which refuses unless the build is `GS_ENV=test`, and then through the core `GuardedWriter`.

## Folders

| Folder | What |
|---|---|
| `logic/` | pure rules: `live_rules.dart` (lsOver, lsGamePoint, lsApply, lsUndoLast, scoreProblem, series, ends code, game window, fair next pair, change rank, add lists, board active/follow/clean), `live_game.dart` (the `live` object), `game_form.dart` (Add score form) |
| `engine/live_engine.dart` | `LiveEngine`: the state machine (modes pick / setup / count / menu / settings / players / watch) |
| `services/` | `live_backend.dart` (boards + match save through core repos), `live_store.dart` (phone copy, device id, swap, saved ids), `board_data.dart` (exact board fields), `live_write_gate.dart` |
| `ui/` | `LiveScreen`, count / setup / watch / pick / settings views, add-player sheet, `SessionGamesTab` |
| `_contracts.dart` | TEMP until P0: `LiveResult`, `TourneyLiveBridge` |
| `routes.dart` | `routes()` -> `Routes.live` (`/live/:sid`, `/live/_` = pick a session) |

## For P4 (tournament): start a game and get the result

```dart
// 1. Push the screen yourself and pass onFinish (the route alone has no callback):
context.push('/live-tour', ...)           // your own route
LiveScreen(
  sid: sessionId,
  preset: LivePreset(a: [...], b: [...], type: 'md', bo: 1, tour: tourMap),   // pair already set, opens on the count screen
  onFinish: (LiveResult r) { /* r.tour, r.teamA, r.teamB, r.scoreA, r.scoreB, r.startAt, r.endAt, r.minutes, r.changes, r.matchId */ },
)

// 2. Or drive an engine yourself:
final e = createLiveEngine(ref, onFinish: handler);          // ui/live_support.dart
await e.startFromPair(sid, a, b, type: 'md', bo: 1, tour: tourMap);   // both teams full -> count screen
await e.startFromSlots(sid, a: ['u1'], b: []);                         // half filled -> setup screen with them in place
```

- A game with `tour != null` is saved as a normal match (`matches/{sid}_{gid}_{n}`, `live: true`), then the screen closes and
  `onFinish` fires with `LiveResult.tour` (the map you passed, untouched: P3 never reads it). The web `tourFromLive(tour, a, b, la, lb, win)`
  = `r.tour, r.scoreA, r.scoreB, r.teamA, r.teamB, (r.startAt, r.endAt, r.minutes)`.
- Player changes during a tournament game use the same Players editor as any game. Each change is in `r.changes`
  (`{out, in, at, sa, sb, swap?}`) so the tournament can write its stand-ins (the web `tourLiveChange` / `live.tour.subs` is P4's part).
- `onFinish` also fires for every non-tournament game saved (tour == null), so a caller can refresh.
- `TourneyLiveBridge` (in `_contracts.dart`) is the shape P4 can implement for `preset(sid)` and `onGameSaved`.

## For P2 (session detail): the Games tab

`SessionGamesTab(sessionId, tournamentCard: <P4 TournamentPanel>)` is the whole body of the Games tab: tournament slot, play mode,
Live score + Add score buttons, add/edit form, summary, list. It reads the session, matches and users from the core providers.
The Live score button pushes `Routes.livePath(sid)`; pass `openLive:` to change that.

## Live board (liveGames) fields

Session board `liveGames/s_{sid}` (written by the scorer's device only):
`hostId dev groupId sid type a b test swap bo sw gl sa sb serve over saved theme tc startedAt updatedAt hb phase scorer{uid,dev,name} hist(<=300) firstAt tour gid hbAt changes(<=20)`.
`hbAt` is `FieldOp.serverTimestamp` (rules: `hbAt == request.time`). A takeover writes the whole board with the new scorer and
`tkFrom` = the old device (rules compare it). Practice boards are `liveGames/{uid}` with `test: true` and no scorer/hist/gid/hbAt.
`test/features/live/live_engine_test.dart` checks the exact key set and runs the core `RuleKeys` check on it.

## Offline

- The running game lives on the phone (`godsmash_live_v1`) after every tap, so a restart or a call does not lose it.
- Firestore queues board writes while offline; a write that has not finished after 3 s shows the red "Not synced" pill. Counting never waits for the network.
- Saving a finished game uses a create-if-free transaction; offline it falls back to a plain write of the SAME fixed id
  (`{sid}_{gid}_{n}`), which Firestore queues. A second save of the same game is the same document.

## Tests

`test/features/live/`: golden answers of the real JS (`fixtures/live_golden.json` from `fixtures/gen_live_fixtures.js`),
engine tests with an in-memory backend, widget tests of the screens and of the Games tab, the Add score form.
