# Avatar parity: web `avatarHtml` -> Flutter `GsPersonAvatar`

Web (origin/main, v288): ONE function `avatarHtml(uid, size, frame)` in `js/app.js:331`. It finds the person by uid itself.
Flutter: ONE widget `GsPersonAvatar(uid:, size:, frame:)` in `lib/core/ui/gs_person_avatar.dart` (the caller passes only the uid).
Photo -> coloured initial (`colorFor(uid)`); practice players `__p1__..__p6__` show their number; the person's own frame ring
(size >= 22; gold crown and court shuttle badge from size 56). Photo sources: https, data URL and `img:{id}` (images/{id}).
`GsPersonName(uid)` = avatar + name together (web `personHtml`).

The older per-feature widgets are now thin wrappers over `GsPersonAvatar`, so every call site gets the same behaviour:
`AccountAvatar`, `BillAvatar` (+ `PersonChip`), `RhAvatar` (+ `RhAvatarStack`), `RhAvatarSquare` (photo loader only), `TnAvatar` (+ `TnWho`),
`LiveAvatar` (+ `LivePerson`), `PersonLine`.

Web `avatarHtml(` calls found: 57 call sites (58 grep lines incl. the definition `app.js:331`). All 57 done, none skipped.
Two extra changes: `avatarZoomHtml` (app.js:398-399) = tap the big photo, done by `GestureDetector` + viewer on the profile screens.

| # | Web file:line | Size | Flutter file:line | Status |
|---|---|---|---|---|
| 1 | app.js:398-399 avatarZoomHtml | any | account/screens/profile_screens.dart:62, user_screen.dart:98 | done |
| 2 | dashboard.js:192 podium | 64/52 | bill/screens/dashboard_screen.dart:335 | done |
| 3 | dashboard.js:207 leader row | 30 | bill/screens/dashboard_screen.dart:210 | done |
| 4 | dashboard.js:272 pay-person head | 28 | bill/screens/dashboard_screen.dart:474 | done |
| 5 | dashboard.js:474 activity head | 30 | bill/screens/dashboard_screen.dart:364 | done |
| 6 | dashboard.js:515 profile hero | 56 | bill/screens/dashboard_screen.dart:519 | done |
| 7 | groups.js:818 join requests | 34 | account/screens/groups_screens.dart:492 | done (size 40 -> 34) |
| 8 | groups.js:829 members | 34 | account/screens/groups_screens.dart:543 | done (size 40 -> 34) |
| 9 | hallfame.js:183 team | 26 | tournament/hof_view.dart:77 | done |
| 10 | hallfame.js:199 players | 28 | tournament/hof_view.dart:77 | done |
| 11 | livescore.js:389 chip | 26 | live/ui/setup_view.dart:302 | done |
| 12 | livescore.js:391 pick chip | 26 | live/ui/setup_view.dart:205 | done |
| 13 | livescore.js:561 remove chip | 26 | live/ui/setup_view.dart:302 | done |
| 14 | livescore.js:662 chips | 26 | live/ui/count_view.dart:370 | done |
| 15 | livescore.js:750 change chip | 26 | live/ui/pick_settings_view.dart:132, add_player_sheet.dart:51 | done |
| 16 | matches-all.js:165 team avatars | 26 | rank_home/screens/matches_all_screen.dart:261 | done (28 -> 26) |
| 17 | matches-all.js:249 player select | 28 | rank_home/screens/matches_all_screen.dart:64 | done |
| 18 | payments.js:91 owe head | 44 | bill/screens/payments_screen.dart:99 | done |
| 19 | payments.js:105 owed head | 40 | bill/screens/payments_screen.dart:99 | done |
| 20 | people.js:107 userLink | 22 | places_social/_contracts.dart:113 (PersonLine), bill/widgets/common.dart:114 (PersonChip) | done |
| 21 | profile.js:199 frame chooser | 56 | account/screens/profile_screens.dart:218 | done (own frame override) |
| 22 | router.js:23 top bar me button | 30 | rank_home/shell/app_shell.dart:206 (RhAvatarSquare) | done: now loads `img:` photos too (it did not before) |
| 23 | sessions.js:361 created by | 18 | bill/screens/sessions_screen.dart:302 | done |
| 24 | sessions.js:389 edit pick chip | 22 | bill/screens/bill_edit_form.dart:180 (PersonChip) | done |
| 25 | sessions.js:597 new session chip | 22 | bill/widgets/fields.dart:313 (PersonChip) | done |
| 26 | sessions.js:798 players chip | 22 | bill/screens/session_detail_screen.dart:154 | done |
| 27 | sessions.js:808 players chip | 22 | bill/screens/sessions_screen.dart:292 | done |
| 28 | sessions.js:955 bill calc row | 36 | bill/screens/bill_result_view.dart:431 | done |
| 29 | sessions.js:1006 pay row | 30 | bill/screens/bill_result_view.dart:196 | done |
| 30 | sessions.js:1057 receiver | 40 | bill/screens/bill_result_view.dart:262 | done |
| 31 | sessions.js:1071 pay box | 26 | bill/screens/bill_result_view.dart:281 | done |
| 32 | sessions.js:1237 edit toggle chip | 22 | bill/screens/bill_edit_form.dart:426 | done |
| 33 | settings.js:372 player roster | 34 | account/screens/config_screens.dart:116 | done (40 -> 34) |
| 34 | social.js:292 buddy head | 44 | places_social/screens/buddies_tab.dart:273 | done (frame + img: photo now) |
| 35 | social.js:345 buddy request | 40 | places_social/screens/buddies_tab.dart:428 | done |
| 36 | social.js:392 dinner going | 26 | bill/screens/session_detail_screen.dart:285 | done |
| 37 | social.js:452 report about | 32 | places_social/screens/reports_screen.dart:58 | done |
| 38 | social.js:558 market seller | 24 | places_social/screens/market_tab.dart:97 | done |
| 39 | stats.js:252 my head | 56 | rank_home/screens/stats_screen.dart:379 | done |
| 40 | stats.js:346 pair rank | 30 | rank_home/screens/stats_screen.dart:151 | done |
| 41 | stats.js:354 player rank | 32 | rank_home/screens/stats_screen.dart:181 | done |
| 42 | stats.js:471 h2h pair | 26 | rank_home/screens/stats_screen.dart:601 | done (30 -> 26) |
| 43 | stats.js:474 h2h one | 30 | rank_home/screens/stats_screen.dart:601 | done |
| 44 | stats.js:499 h2h pick | 28 | rank_home/screens/stats_screen.dart:528 | done |
| 45 | stats.js:708 insight pair | 28 | rank_home/screens/stats_sheets.dart:185 | done |
| 46 | stats.js:839 game form chip | 20 | live/ui/session_games_tab.dart:135 | done (26 -> 20) |
| 47 | tournament.js:888 _tnWho | 22 | tournament/widgets.dart:59 (TnWho) | done |
| 48 | tournament.js:1421 from chip | 24 | tournament/sheets.dart:198 | done |
| 49 | tournament.js:1432 to pick | 28 | tournament/sheets.dart:242 | done |
| 50 | tournament.js:1708 table head | av | tournament/widgets.dart:715 | done |
| 51 | tournament.js:1711 table row | av | tournament/widgets.dart:715 | done |
| 52 | tournament.js:1728 rr row | 22 | tournament/widgets.dart:769 | done |
| 53 | tournament.js:1828 draw slot | 28 | tournament/tournament_screen.dart:622 | done |
| 54 | tournament.js:1857 podium | av | tournament/widgets.dart:1066 | done |
| 55 | tournament.js:1880 summary top | 22 | tournament/tournament_screen.dart:540 | done |
| 56 | ui.js:12 personHtml | 24 | bill/widgets/common.dart:106 (PersonChip), places_social/_contracts.dart (PersonLine), core/ui GsPersonName | done |
| 57 | app.js:331 definition | - | core/ui/gs_person_avatar.dart | done |

Not applicable by design: `_GroupBadge` (rank_home/shell/app_shell.dart) is a GROUP badge, the web draws it with `groupLogoHtml`, not `avatarHtml`.
