import 'dart:ui' show Color;

import '../../../core/data/write_ops.dart' show FieldOp;
import '../logic/live_game.dart';

/// "#rrggbb" of a colour (the board stores the team colours as hex text)
String hexOf(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// The scorer of a board: {uid, dev, name}. These are the ONLY keys the rules allow in `scorer` (hasOnly).
Map<String, dynamic> scorerMap({required String uid, required String dev, required String name}) =>
    {'uid': uid, 'dev': dev, 'name': name.length > 60 ? name.substring(0, 60) : name};

/// The document the scorer's phone writes, exactly the fields web _lsSend writes.
///  - session board (`s_{sid}`): adds scorer, hist (last 300), firstAt, tour, gid, changes (max 20) and hbAt = the SERVER time
///    (rules: hbAt == request.time, so it must be the server timestamp, never a client time)
///  - practice board (`liveGames/{uid}`): no scorer, hist, gid or hbAt
Map<String, dynamic> buildBoardData({
  required LiveGame game,
  required String uid,
  required String dev,
  required String groupId,
  required String scorerName,
  required bool swap,
  required int themeIdx,
  required List<String> teamColorsHex,
  required String phase,
  required int now,
}) {
  final d = <String, dynamic>{
    'hostId': uid,
    'dev': dev,
    'groupId': groupId,
    'sid': game.sid,
    'type': game.type,
    'a': [...game.a],
    'b': [...game.b],
    'test': game.test,
    'swap': swap,
    'bo': game.bo,
    'sw': {'A': game.swA, 'B': game.swB},
    'gl': [for (final g in game.gl) g.toJson()],
    'sa': game.sa,
    'sb': game.sb,
    'serve': game.serve,
    'over': game.over,
    'saved': game.saved,
    'theme': themeIdx,
    'tc': teamColorsHex,
    'startedAt': game.startedAt,
    'updatedAt': now,
    'hb': now,
    'phase': phase,
  };
  if (!game.test) {
    final hist = game.hist.length > 300 ? game.hist.sublist(game.hist.length - 300) : game.hist;
    d['scorer'] = scorerMap(uid: uid, dev: dev, name: scorerName);
    d['hist'] = [for (final h in hist) h.toJson()];
    d['firstAt'] = game.firstAt;
    d['tour'] = game.tour;
    d['gid'] = game.gid;
    d['hbAt'] = FieldOp.serverTimestamp;
    d['changes'] = game.changes.length > 20 ? game.changes.sublist(0, 20) : [...game.changes];
  }
  return d;
}

/// The board a takeover writes: the old board with a new scorer (web _lsTakeDo). `tkFrom` names the device it takes from
/// (the rules refuse a takeover without it, so an old scorer that did not hear of it cannot take the board back silently).
Map<String, dynamic> takeoverData({
  required Map<String, dynamic> old,
  required String uid,
  required String dev,
  required String name,
  required int now,
  bool fresh = false,
}) {
  final prev = old['scorer'] is Map ? (old['scorer'] as Map)['dev'] : null;
  final nd = <String, dynamic>{
    ...old,
    'scorer': scorerMap(uid: uid, dev: dev, name: name),
    'hostId': uid,
    'dev': dev,
    'tkFrom': prev is String ? prev : '',
    'hb': now,
    'updatedAt': now,
    'hbAt': FieldOp.serverTimestamp,
  };
  if (fresh) nd['phase'] = 'setup';
  return nd;
}

/// Copy a (cleaned) session board into a running game (web _lsAdopt): score, serve, Undo list, series, tournament data, game id
LiveGame adoptBoard(Map<String, dynamic> cleaned, Map<String, dynamic> raw, {String Function()? newGid}) {
  final hist = [for (final h in (raw['hist'] is List ? raw['hist'] as List : const [])) HistPoint.fromJson(h)];
  final h300 = hist.length > 300 ? hist.sublist(hist.length - 300) : hist;
  num? numOf(Object? v) => v is num ? v : null;
  final startedAt = numOf(raw['startedAt'])?.toInt();
  final firstAt = numOf(raw['firstAt'])?.toInt();
  final gid = raw['gid'];
  return LiveGame(
    sid: cleaned['sid'] as String,
    type: cleaned['type'] as String? ?? 'md',
    a: List<String>.from(cleaned['a'] as List),
    b: List<String>.from(cleaned['b'] as List),
    sa: cleaned['sa'] as int,
    sb: cleaned['sb'] as int,
    serve: cleaned['serve'] as String,
    hist: h300,
    over: cleaned['over'] as String?,
    startedAt: startedAt != null && startedAt > 0 ? startedAt : null,
    saved: (numOf(raw['saved'])?.floor() ?? 0).clamp(0, 1 << 30),
    bo: cleaned['bo'] as int,
    sw: Map<String, int>.from(cleaned['sw'] as Map),
    gl: [for (final g in cleaned['gl'] as List) GameScore.fromJson(g)],
    gid: gid is String && gid.isNotEmpty ? gid : (newGid ?? newGameId)(),
    firstAt: firstAt != null && firstAt > 0 ? firstAt : null,
    changes: [
      for (final c in (raw['changes'] is List ? raw['changes'] as List : const []).take(20))
        if (c is Map) {for (final e in c.entries) e.key.toString(): e.value}
    ],
    tour: raw['tour'] is Map ? {for (final e in (raw['tour'] as Map).entries) e.key.toString(): e.value} : null,
  );
}
