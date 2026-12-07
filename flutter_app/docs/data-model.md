# Godsmash data model (read from the web app, 2026-12-07)

Sources: `js/db.js`, `js/auth.js`, `js/groups.js`, `js/sessions.js`, `js/stats.js`, `js/stats-core.js`, `js/tournament.js`, `firestore.rules`.
Firebase project `godsmash-badminton`. The F0 prototype only reads.

## Auth
Firebase Auth, email + password. The uid is the key of everything. Email verification is asked for by the web app,
but the rules for groups, sessions and matches only need membership (`isMember`), not a verified email.
Owner (super user): verified `phounsiri.s@aidctech.com.la`, can read everything.

## How a user's groups and sessions are found
1. `members` where `uid == me` -> docs `{gid, uid, role owner|admin|member, perms{}, status active|pending}`. Doc id is `{gid}_{uid}`.
2. Active ones only. `groups/{gid}` gives `{name, type, ownerId, maxPoints, minPlayers, ...}` (readable by any signed-in user).
3. Current group = the one saved on the phone, else `main`, else the first by name (the app copies this rule).
4. Every group-scoped read adds `where("groupId", "==", gid)`: `sessions`, `matches`, `polls`, `shuttlecocks`.
   The rules decide with `isMember(resource.data.groupId)`, so a list query WITHOUT the groupId filter is refused.

## Collections used by F0
| Collection | Key fields |
|---|---|
| `users/{uid}` | `displayName`, `email`, `avatarUrl`, `manual` (true = friend without an account, then `groupId`). Any signed-in user may read all. |
| `groups/{gid}` | `name`, `ownerId`, `type`, `maxPoints` (30 or 31) |
| `members/{gid_uid}` | `gid`, `uid`, `role`, `perms`, `status` |
| `sessions/{id}` | `groupId`, `date` "YYYY-MM-DD", `time` "HH:mm", `duration` (hours, default 2), `courtId`, `courtName`, `players` [uid], `status` ("", cancelled, completed), `calculated` (bill done), `createdBy`, `createdAt` (server timestamp), `pollId`, `tourney` (tournament state, a map), bill fields |
| `matches/{id}` | `groupId`, `sessionId`, `date`, `type` md/wd/xd/singles, `teamA` [uid], `teamB` [uid], `games` [{a,b}], `minutes`, `mode` fun/exercise/competition, `createdBy`, `createdAt` (ms number), `confirmed`, `confirmedBy` |

Not read yet: `polls`, `courts`, `liveGames` (live score boards `s_{sid}`), `qrcodes`, `restaurants`, `groups/{gid}/hallOfFame`, push tokens, health data.

## Rules that matter
- Times are Bangkok (UTC+7) wall clock, stored as text. Session window = date + time, length = `duration` hours; no time = the whole day.
- A session phase is soon / live / over; cancelled and completed are over (web `_sesPhase`).
- Home "recent" = the last 30 days plus everything not over (web `renderSessionsList`).
- Match result = games won per side (`matchScore`); a game counts if `a` or `b` is set; draw = no winner.
- Rating: Elo-like, start 1500, K 32 (`stats.js`). Not ported in F0.
- Tournament games live inside `sessions/{id}.tourney` (`games`, `po`) and are turned into match records on the client
  (`tourMatches` / `tourMergeMatches`). F0 shows only saved `matches/` records and says so on screen.
