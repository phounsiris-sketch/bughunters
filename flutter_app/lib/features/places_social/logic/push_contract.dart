import '../../../core/core.dart';

/// push/NATIVE-TOKENS.md (branch push-native), followed exactly. Pure parts: the token entry, the doc to merge, the
/// notification tap payload -> in-app target.

/// FCM channel id every Android push uses (the sender sets android.notification.channelId = this)
const String pushChannelId = 'godsmash_default';

/// Platform words the sender understands
String pushPlatform(bool isIos) => isIos ? 'ios' : 'android';

/// `tokens.<token>` entry: {platform, token, updatedAt, appVersion, at}. `at` equals updatedAt (old readers).
Map<String, dynamic> nativeTokenEntry({required String platform, required String token, required int nowMs, required String appVersion}) => {
      'platform': platform,
      'token': token,
      'updatedAt': nowMs,
      'at': nowMs,
      'appVersion': appVersion,
    };

/// The pushTokens/{uid} doc written with merge:true so the user's other (web) tokens are never touched.
Map<String, dynamic> pushTokenDoc({
  required String lang,
  required String platform,
  required String token,
  required int nowMs,
  required String appVersion,
}) =>
    {
      'lang': lang,
      'updatedAt': nowMs,
      'tokens': {token: nativeTokenEntry(platform: platform, token: token, nowMs: nowMs, appVersion: appVersion)},
    };

/// Dotted update key that removes this device's entry (token characters are A-Z a-z 0-9 _ - : so dots are safe)
String tokenFieldPath(String token) => 'tokens.$token';

/// Where a notification tap goes. [path] is a router location; [switchGroupId] set for route `group`.
class PushTarget {
  const PushTarget(this.path, {this.switchGroupId});
  final String path;
  final String? switchGroupId;

  @override
  bool operator ==(Object other) => other is PushTarget && other.path == path && other.switchGroupId == switchGroupId;
  @override
  int get hashCode => Object.hash(path, switchGroupId);
  @override
  String toString() => 'PushTarget($path, group: $switchGroupId)';
}

/// Payload `data`: route session|group|polls|payments|public|buddies|settings|home, id (session id / group id), tag.
/// Unknown or missing route = home. A `session` without an id = games.
PushTarget pushTargetFor(Map<String, dynamic> data) {
  final route = '${data['route'] ?? 'home'}';
  final id = '${data['id'] ?? ''}';
  switch (route) {
    case 'session':
      return id.isEmpty ? PushTarget(Routes.gamesPath()) : PushTarget(Routes.sessionPath(id));
    case 'group':
      return PushTarget(Routes.homePath(), switchGroupId: id.isEmpty ? null : id);
    case 'polls':
      return const PushTarget('/polls');
    case 'payments':
      return const PushTarget('/payments');
    case 'public':
      return PushTarget(Routes.publicPath());
    case 'buddies':
      return PushTarget(Routes.publicPath(tab: 'buddies'));
    case 'settings':
      return const PushTarget('/settings');
    default:
      return PushTarget(Routes.homePath());
  }
}

/// Local (foreground) notification payload "route|id" and back
String localPayload(Map<String, dynamic> data) => '${data['route'] ?? 'home'}|${data['id'] ?? ''}';
Map<String, dynamic> dataFromLocalPayload(String? p) {
  final parts = (p ?? '').split('|');
  return {'route': parts.first.isEmpty ? 'home' : parts.first, 'id': parts.length > 1 ? parts.sublist(1).join('|') : ''};
}
