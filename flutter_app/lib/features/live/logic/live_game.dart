import 'dart:math';

/// One point in the Undo list: who scored (`s`) and who served before it (`serve`). Web: `hist[i] = {s, serve}`.
class HistPoint {
  const HistPoint(this.s, this.serve);
  final String s;
  final String serve;

  Map<String, dynamic> toJson() => {'s': s, 'serve': serve};

  /// Board data comes from the network: only "A" or "B" get through (web _lsAdopt)
  factory HistPoint.fromJson(Object? v) {
    final m = v is Map ? v : const {};
    return HistPoint(m['s'] == 'B' ? 'B' : 'A', m['serve'] == 'B' ? 'B' : 'A');
  }
}

/// Points of one finished game of a match (web `gl[i] = {a, b}`)
class GameScore {
  const GameScore(this.a, this.b);
  final int a;
  final int b;

  Map<String, dynamic> toJson() => {'a': a, 'b': b};
  factory GameScore.fromJson(Object? v) {
    final m = v is Map ? v : const {};
    return GameScore(_int(m['a']), _int(m['b']));
  }

  @override
  bool operator ==(Object other) => other is GameScore && other.a == a && other.b == b;
  @override
  int get hashCode => Object.hash(a, b);
  @override
  String toString() => '$a-$b';
}

int _int(Object? v) => v is num ? v.toInt() : 0;

/// A random id for one game of the session (web lsNewGid). It names the saved match `{sid}_{gid}_{n}`, so a game
/// saved twice (two phones, a retry) is one match.
String newGameId([Random? rnd, int? nowMs]) {
  final r = rnd ?? Random();
  final base = StringBuffer();
  for (var i = 0; i < 8; i++) {
    base.write(r.nextInt(36).toRadixString(36));
  }
  final t = (nowMs ?? DateTime.now().millisecondsSinceEpoch).toRadixString(36);
  return base.toString() + t.substring(t.length - 4);
}

/// The running game, the web `live` object. A plain mutable class that keeps exactly the web's field names in
/// [toJson], so the phone copy (shared_preferences `godsmash_live_v1`) and the board doc stay the same shape.
class LiveGame {
  LiveGame({
    required this.sid,
    this.type = 'md',
    List<String>? a,
    List<String>? b,
    this.sa = 0,
    this.sb = 0,
    this.serve = 'A',
    List<HistPoint>? hist,
    this.over,
    int? startedAt,
    this.saved = 0,
    this.bo = 1,
    Map<String, int>? sw,
    List<GameScore>? gl,
    String? gid,
    this.firstAt,
    List<Map<String, dynamic>>? changes,
    this.tour,
    this.test = false,
    this.np = false,
  })  : a = a ?? <String>[],
        b = b ?? <String>[],
        hist = hist ?? <HistPoint>[],
        startedAt = startedAt ?? DateTime.now().millisecondsSinceEpoch,
        sw = sw ?? {'A': 0, 'B': 0},
        gl = gl ?? <GameScore>[],
        gid = gid ?? newGameId(),
        changes = changes ?? <Map<String, dynamic>>[];

  /// Session id (`__test__` for a practice game)
  String sid;

  /// md | wd | xd | singles
  String type;
  List<String> a;
  List<String> b;
  int sa;
  int sb;

  /// "A" or "B": the team that scored last serves
  String serve;
  List<HistPoint> hist;

  /// "A" / "B" once the game is won, else null
  String? over;
  int startedAt;

  /// Games already saved from this board (the n of `{sid}_{gid}_{n}`)
  int saved;

  /// 1 = single game, 2 = rematch (win both), 3 = best of 3
  int bo;

  /// Games won in the match so far {A, B}
  Map<String, int> sw;

  /// Points of the finished games of this match
  List<GameScore> gl;
  String gid;

  /// Time of the first point (the clock for the minutes played starts here)
  int? firstAt;

  /// Who changed during the match (max 20, newest last)
  List<Map<String, dynamic>> changes;

  /// Tournament stand-in data. Opaque for P3: it is read and written by the tournament package.
  Map<String, dynamic>? tour;

  /// Practice game: fake players, never saved
  bool test;

  /// New-pair hint row on the setup screen (web `live.np`)
  bool np;

  int get size => type == 'singles' ? 1 : 2;
  bool get isReady => test || (a.length == size && b.length == size);
  bool get hasScore => sa > 0 || sb > 0 || gl.isNotEmpty || (sw['A'] ?? 0) > 0 || (sw['B'] ?? 0) > 0;
  int get swA => sw['A'] ?? 0;
  int get swB => sw['B'] ?? 0;

  LiveGame copy() => LiveGame(
        sid: sid,
        type: type,
        a: [...a],
        b: [...b],
        sa: sa,
        sb: sb,
        serve: serve,
        hist: [...hist],
        over: over,
        startedAt: startedAt,
        saved: saved,
        bo: bo,
        sw: {...sw},
        gl: [...gl],
        gid: gid,
        firstAt: firstAt,
        changes: [for (final c in changes) {...c}],
        tour: tour == null ? null : _deep(tour!) as Map<String, dynamic>,
        test: test,
        np: np,
      );

  /// The web JSON (localStorage `godsmash_live_v1`). Keys with no value are left out like in the web.
  Map<String, dynamic> toJson() => {
        'sid': sid,
        'type': type,
        'a': [...a],
        'b': [...b],
        'sa': sa,
        'sb': sb,
        'serve': serve,
        'hist': [for (final h in hist) h.toJson()],
        'over': over,
        'startedAt': startedAt,
        'saved': saved,
        'bo': bo,
        'sw': {'A': swA, 'B': swB},
        'gl': [for (final g in gl) g.toJson()],
        'gid': gid,
        if (firstAt != null) 'firstAt': firstAt,
        'changes': [for (final c in changes) {...c}],
        if (tour != null) 'tour': _deep(tour!),
        if (test) 'test': true,
        if (np) 'np': 1,
      };

  /// Reads the phone copy (web lsLoad: bo is capped at 3; a copy without sid is ignored by the caller)
  factory LiveGame.fromJson(Map<String, dynamic> j) {
    final bo = _int(j['bo']);
    return LiveGame(
      sid: j['sid'] is String ? j['sid'] as String : '',
      type: j['type'] is String ? j['type'] as String : 'md',
      a: _strs(j['a']),
      b: _strs(j['b']),
      sa: _int(j['sa']),
      sb: _int(j['sb']),
      serve: j['serve'] == 'B' ? 'B' : 'A',
      hist: [for (final h in (j['hist'] is List ? j['hist'] as List : const [])) HistPoint.fromJson(h)],
      over: j['over'] == 'A' || j['over'] == 'B' ? j['over'] as String : null,
      startedAt: _int(j['startedAt']) > 0 ? _int(j['startedAt']) : null,
      saved: _int(j['saved']),
      bo: bo <= 0 ? 1 : (bo > 3 ? 3 : bo),
      sw: {
        'A': _int((j['sw'] is Map ? j['sw'] as Map : const {})['A']),
        'B': _int((j['sw'] is Map ? j['sw'] as Map : const {})['B']),
      },
      gl: [for (final g in (j['gl'] is List ? j['gl'] as List : const [])) GameScore.fromJson(g)],
      gid: j['gid'] is String && (j['gid'] as String).isNotEmpty ? j['gid'] as String : null,
      firstAt: _int(j['firstAt']) > 0 ? _int(j['firstAt']) : null,
      changes: [
        for (final c in (j['changes'] is List ? j['changes'] as List : const []))
          if (c is Map) _deep(c) as Map<String, dynamic>
      ],
      tour: j['tour'] is Map ? _deep(j['tour']) as Map<String, dynamic> : null,
      test: j['test'] == true,
      np: j['np'] == 1 || j['np'] == true,
    );
  }

  @override
  String toString() => 'LiveGame($sid $type $a $sa-$sb $b serve $serve over $over bo $bo sw $sw gl $gl)';
}

List<String> _strs(Object? v) => v is List ? v.whereType<String>().toList() : <String>[];

Object? _deep(Object? v) {
  if (v is Map) return <String, dynamic>{for (final e in v.entries) e.key.toString(): _deep(e.value)};
  if (v is List) return v.map(_deep).toList();
  return v;
}
