import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Firebase web config of the live project (public by design: it is the same
/// config the web app ships in js/firebase-config.js). No service-account key,
/// no google-services.json: the app starts Firebase from Dart with these.
///
/// A native app id (Firebase console > Add app > Android / iOS) can replace the
/// web app id at build time without code changes:
///   --dart-define=FIREBASE_ANDROID_APP_ID=1:433540643983:android:xxxx
///   --dart-define=FIREBASE_IOS_APP_ID=1:433540643983:ios:xxxx
class AppFirebaseOptions {
  AppFirebaseOptions._();

  static const String _webAppId = '1:433540643983:web:7447507a2075f7838204fa';
  static const String _androidAppId = String.fromEnvironment(
    'FIREBASE_ANDROID_APP_ID',
    defaultValue: _webAppId,
  );
  static const String _iosAppId = String.fromEnvironment(
    'FIREBASE_IOS_APP_ID',
    defaultValue: _webAppId,
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyC09Xv4oCPmQ4YLOFx7GW_FUDYJ7Qis5nI',
    appId: _androidAppId,
    messagingSenderId: '433540643983',
    projectId: 'godsmash-badminton',
    storageBucket: 'godsmash-badminton.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyC09Xv4oCPmQ4YLOFx7GW_FUDYJ7Qis5nI',
    appId: _iosAppId,
    messagingSenderId: '433540643983',
    projectId: 'godsmash-badminton',
    storageBucket: 'godsmash-badminton.firebasestorage.app',
    iosBundleId: 'app.godsmash.badminton',
  );

  static FirebaseOptions get current =>
      defaultTargetPlatform == TargetPlatform.iOS ? ios : android;
}
