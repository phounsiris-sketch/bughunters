// ignore_for_file: deprecated_member_use
// getToken / onTokenRefresh / deleteToken are deprecated in firebase_messaging 17 in favour of register() (a Firebase
// Installation ID). The push sender (push/send.js, NATIVE-TOKENS.md) sends to FCM registration tokens, so the
// token API is used on purpose until the sender moves to FIDs.
import 'dart:async';
import 'dart:io' show Platform;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/core.dart';
import '../logic/push_contract.dart';

/// The device side of push, behind a small interface so the save / tap logic is testable without Firebase.
abstract class PushGateway {
  /// true = granted (Android 13+ and iOS show the prompt)
  Future<bool> requestPermission();
  Future<String?> getToken();
  Stream<String> get onTokenRefresh;
  Future<void> deleteToken();

  /// Notification data (all strings) of the push that started the app, if any
  Future<Map<String, dynamic>?> initialMessageData();
  Stream<Map<String, dynamic>> get onOpenedData;
  Stream<Map<String, dynamic>> get onForegroundData;
  Future<String> appVersion();
  bool get isIos;
  Future<void> showLocal({required String title, required String body, required Map<String, dynamic> data});
}

/// firebase_messaging + flutter_local_notifications. Uses the FirebaseApp that main() initialised from the Dart-side
/// FirebaseOptions (AppEnv.firebaseOptions); no google-services.json is read by Dart.
class FirebasePushGateway implements PushGateway {
  final FirebaseMessaging _fm = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _local = FlutterLocalNotificationsPlugin();
  final StreamController<Map<String, dynamic>> _localTaps = StreamController.broadcast();
  bool _localReady = false;

  static const AndroidNotificationChannel channel = AndroidNotificationChannel(
    pushChannelId,
    'Godsmash',
    description: 'Game, poll and payment notifications',
    importance: Importance.high,
  );

  /// Create the Android channel (id godsmash_default, importance high). Without it Android 8+ drops the banner.
  Future<void> init() async {
    if (_localReady) return;
    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      ),
      onDidReceiveNotificationResponse: (r) => _localTaps.add(dataFromLocalPayload(r.payload)),
    );
    await _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.createNotificationChannel(channel);
    _localReady = true;
  }

  @override
  Future<bool> requestPermission() async {
    final s = await _fm.requestPermission();
    return s.authorizationStatus == AuthorizationStatus.authorized || s.authorizationStatus == AuthorizationStatus.provisional;
  }

  @override
  Future<String?> getToken() => _fm.getToken();
  @override
  Stream<String> get onTokenRefresh => _fm.onTokenRefresh;
  @override
  Future<void> deleteToken() => _fm.deleteToken();

  @override
  Future<Map<String, dynamic>?> initialMessageData() async => (await _fm.getInitialMessage())?.data;

  @override
  Stream<Map<String, dynamic>> get onOpenedData =>
      FirebaseMessaging.onMessageOpenedApp.map((m) => m.data).asBroadcastStream().mergeWith(_localTaps.stream);

  @override
  Stream<Map<String, dynamic>> get onForegroundData => FirebaseMessaging.onMessage.map((m) => m.data);

  @override
  Future<String> appVersion() async {
    final i = await PackageInfo.fromPlatform();
    return '${i.version}+${i.buildNumber}';
  }

  @override
  bool get isIos => Platform.isIOS;

  @override
  Future<void> showLocal({required String title, required String body, required Map<String, dynamic> data}) async {
    await init();
    await _local.show(
      id: data.hashCode & 0x7fffffff,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(pushChannelId, 'Godsmash', importance: Importance.high, priority: Priority.high),
        iOS: DarwinNotificationDetails(),
      ),
      payload: localPayload(data),
    );
  }
}

extension _Merge<T> on Stream<T> {
  Stream<T> mergeWith(Stream<T> other) {
    final c = StreamController<T>.broadcast();
    final a = listen(c.add, onError: c.addError);
    final b = other.listen(c.add, onError: c.addError);
    c.onCancel = () {
      a.cancel();
      b.cancel();
    };
    return c.stream;
  }
}

/// Enable / disable native push and route taps. Token writes go through the guarded repos (env=test only unless live
/// writes were switched on at build time).
class PushService {
  PushService({required this.repos, required this.gateway, int Function()? nowMs}) : _now = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);
  final GsRepos repos;
  final PushGateway gateway;
  final int Function() _now;
  StreamSubscription<String>? _refreshSub;
  String? _token;

  String? get token => _token;

  Future<void> _save(String uid, String lang, String token) async {
    final version = await gateway.appVersion();
    await repos.pushTokens.putMap(
      uid,
      pushTokenDoc(lang: lang, platform: pushPlatform(gateway.isIos), token: token, nowMs: _now(), appVersion: version),
      merge: true,
    );
    _token = token;
  }

  /// Ask permission, get the token, merge it into pushTokens/{uid}, keep it fresh. Returns false when refused.
  Future<bool> enable(String uid, String lang) async {
    if (!await gateway.requestPermission()) return false;
    final token = await gateway.getToken();
    if (token == null) return false;
    await _save(uid, lang, token);
    await _refreshSub?.cancel();
    _refreshSub = gateway.onTokenRefresh.listen((t) => _save(uid, lang, t));
    return true;
  }

  /// Sign-out / notifications off: remove this device's entry (the web "tokens.TOKEN" delete), then the FCM token.
  Future<void> disable(String uid) async {
    await _refreshSub?.cancel();
    _refreshSub = null;
    final token = _token ?? await gateway.getToken();
    if (token != null) {
      try {
        await repos.pushTokens.patch(uid, {tokenFieldPath(token): FieldOp.delete});
      } on LiveWriteBlocked {
        rethrow;
      } catch (_) {/* doc may not exist */}
    }
    await gateway.deleteToken();
    _token = null;
  }

  /// Call once after the router exists: killed-app tap, background tap, and foreground pushes shown as a local banner.
  /// [open] navigates (and switches group for `group`).
  Future<StreamSubscription<void>> attachTapRouting(void Function(PushTarget) open) async {
    final first = await gateway.initialMessageData();
    if (first != null) open(pushTargetFor(first));
    final tap = gateway.onOpenedData.listen((d) => open(pushTargetFor(d)));
    return tap;
  }
}
