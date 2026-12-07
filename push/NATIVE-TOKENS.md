# Push tokens: web + native (Android now, iOS later)

## Where tokens are stored today (web, unchanged)

Firestore document `pushTokens/{uid}` (one doc per user, written by `js/push.js` `enablePush`, removed by `disablePush`):

```
pushTokens/{uid} = {
  lang: "en" | "la",
  updatedAt: <ms number>,
  tokens: {
    "<fcm web token>": { at: <ms number>, ua: "<user agent, 120 chars>" }
  }
}
```

The token string is the map KEY (FCM tokens only contain `A-Z a-z 0-9 _ - :`, no dots, so dotted
field paths like `tokens.<token>` are safe; the sender already relies on this). Rules: `match /pushTokens/{uid} { allow read, write: if isOwner(uid); }`
(no field validation). The sender (Admin SDK) reads the whole collection only in phase 2 (a full run) and
deletes dead tokens with `update({"tokens.<token>": FieldValue.delete()})`.

## Contract for native (same doc, same map)

A native device adds one more entry to the same `tokens` map. No new collection, no migration.

```
tokens: {
  "<fcm token>": {
    platform: "android" | "ios" | "web",   // missing = "web"
    token: "<same string as the key>",
    updatedAt: <ms number>,
    appVersion: "1.0.3+12",
    at: <ms number>                          // same as updatedAt; keeps old readers happy
  }
}
```

Rules for the sender:
- An entry with no `platform`, an unknown platform, or the legacy value `1` is treated as `web` (old web tokens keep the exact old payload).
- `android` / `ios` entries are sent with `messaging().sendEach` (one HTTP v1 send per token); `web` entries with `sendEachForMulticast`, as before.
- On `messaging/registration-token-not-registered` or `messaging/invalid-registration-token` the entry is deleted, for every platform.
- The app should also remove its own entry on sign-out / notifications off.

## Dart (Flutter, `firebase_messaging` + `cloud_firestore`)

```dart
import 'dart:io' show Platform;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:package_info_plus/package_info_plus.dart';

Future<void> saveNativePushToken(String uid, String lang) async {
  final fm = FirebaseMessaging.instance;
  await fm.requestPermission(); // Android 13+ and iOS show the prompt

  Future<void> save(String token) async {
    final info = await PackageInfo.fromPlatform();
    final now = DateTime.now().millisecondsSinceEpoch;
    await FirebaseFirestore.instance.collection('pushTokens').doc(uid).set({
      'lang': lang,
      'updatedAt': now,
      'tokens': {
        token: {
          'platform': Platform.isIOS ? 'ios' : 'android',
          'token': token,
          'updatedAt': now,
          'at': now,
          'appVersion': '${info.version}+${info.buildNumber}',
        },
      },
    }, SetOptions(merge: true)); // merge: never touches the user's other (web) tokens
  }

  final token = await fm.getToken(); // iOS: needs the APNs key uploaded in Firebase console
  if (token != null) await save(token);
  fm.onTokenRefresh.listen(save);    // the old token is cleaned by the sender when FCM reports it dead
}

Future<void> removeNativePushToken(String uid) async {
  final fm = FirebaseMessaging.instance;
  final token = await fm.getToken();
  if (token != null) {
    await FirebaseFirestore.instance.collection('pushTokens').doc(uid)
        .update({'tokens.$token': FieldValue.delete()}).catchError((_) {});
  }
  await fm.deleteToken();
}
```

Android: create a notification channel with id `godsmash_default` (importance high) at app start
(`flutter_local_notifications` `AndroidNotificationChannel('godsmash_default', ...)`), otherwise Android 8+ drops the banner.

## Notification tap payload

Every native message carries `data` (all strings):

| key | value |
|---|---|
| `route` | `session` \| `group` \| `polls` \| `payments` \| `public` \| `buddies` \| `settings` \| `home` |
| `id` | session id for `session`, group id for `group`, otherwise `""` |
| `tag` | collapse tag (same poll = banner replaced) |

This mirrors the web hash links (`#session=ID`, `#group=ID`, `#polls`, `#payments`, `#public`, `#buddies`, `#settings`).
Handle three cases: `FirebaseMessaging.instance.getInitialMessage()` (app was killed), `FirebaseMessaging.onMessageOpenedApp`
(background), and, for foreground, show a local notification whose payload is the same `route|id`.

```dart
void handleTap(RemoteMessage m) {
  final route = m.data['route'] ?? 'home';
  final id = m.data['id'] ?? '';
  // navigate: session -> session detail(id); group -> switch group(id); polls/payments/public/buddies/settings -> that page
}
```

## Sender payload (reference)

- Android: `android.priority = "high"`, `android.notification.channelId = "godsmash_default"`, `android.notification.tag = tag`.
- iOS: `apns-priority: 10`, `aps.sound = "default"`, `aps.thread-id = tag`.
- Web: unchanged (`webpush.fcmOptions.link`, `webpush.notification.tag`, `data.tag`).

Cost: no extra Firestore reads. Tokens are read from the same `pushTokens` docs that phase 2 already reads;
an idle run still reads only the phase-1 queries.
