// TEMP until P0 core / P3 live: small contracts that other packages will own. Everything here is replaced by the real
// thing when it lands; the tournament package only talks to these interfaces.
library;

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/painting.dart';

import 'package:godsmash/core/core.dart';

import 'engine.dart';

/// What the tournament asks P3 (LiveEngine) to start: the up-next game with its players (user ids).
/// Mirrors the web `live.tour = { sid, gi, lab, a, b }` (js/tournament.js tourStartLive).
class LiveRequest {
  const LiveRequest({required this.sid, required this.gi, required this.lab, required this.a, required this.b});
  final String sid;
  final int gi;
  final String lab;
  final List<String> a;
  final List<String> b;

  /// The map the engine expects as `tour` (tourLiveApply)
  J toTour({List<J> subs = const []}) => {'sid': sid, 'gi': gi, 'lab': lab, 'a': a, 'b': b, 'subs': subs};
}

/// What P3 hands back when the live game is saved (web `tourFromLive(tour, sa, sb, la, lb, win)`)
class LiveResult {
  const LiveResult({required this.sa, required this.sb, required this.a, required this.b, this.subs = const [], this.startAt, this.endAt});
  final int sa;
  final int sb;

  /// The two teams as they ended on the live board (user ids; may differ from the request after a stand-in)
  final List<String> a;
  final List<String> b;

  /// Stand-ins made in live score: [{from, to, why, note, all}] (user ids)
  final List<J> subs;
  final int? startAt;
  final int? endAt;
}

/// P3 implements this (LiveEngine). Until then [NoLiveBridge] says "not available" and the screen offers Add score.
abstract class LiveBridge {
  bool get available;
  Future<LiveResult?> startLive(LiveRequest request);
}

class NoLiveBridge implements LiveBridge {
  const NoLiveBridge();
  @override
  bool get available => false;
  @override
  Future<LiveResult?> startLive(LiveRequest request) async => null;
}

final liveBridgeProvider = Provider<LiveBridge>((ref) => const NoLiveBridge());

/// Text that is new in Flutter (no web key yet). P0 will move these into assets/i18n/fl_*.json with the `fl_` prefix.
const Map<String, String> _flEn = {
  'fl_tnLiveSoon': 'Live score is not available in this build yet. Use Add score.',
  'fl_tnNoSession': 'Session not found.',
  'fl_tnReadOnly': 'This build cannot save to the live database.',
};
String flt(String key) => I18n.instance.has(key) ? t(key) : (_flEn[key] ?? key);

/// Photo of a player: `img:ID` refs live in images/{id} as a data URL (js/storage.js); https and data URLs pass through.
final tnImageProvider = FutureProvider.family<ImageProvider?, String>((ref, url) async {
  if (url.startsWith('data:')) return _fromDataUrl(url);
  if (url.startsWith('http')) return NetworkImage(url);
  if (ImageDoc.isRef(url)) {
    final doc = await ref.watch(reposProvider).images.getDoc(url.substring(4));
    return doc == null ? null : _fromDataUrl(doc.data);
  }
  return null;
});

ImageProvider? _fromDataUrl(String d) {
  final i = d.indexOf('base64,');
  if (i < 0) return null;
  try {
    return MemoryImage(base64Decode(d.substring(i + 7)));
  } catch (_) {
    return null;
  }
}
