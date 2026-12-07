import 'enums.dart';
import 'field_utils.dart';
import 'gs_doc.dart';

/// polls/{id}. Votes are `responses {uid: answerIndex}`; old polls had `votes` (nobody writes it any more).
class PollDoc extends GsDoc {
  PollDoc(super.id, super.raw);
  factory PollDoc.fromMap(String id, Map<String, dynamic> m) => PollDoc(id, m);

  String get groupId => asStr(raw['groupId']);
  String get createdBy => asStr(raw['createdBy']);

  /// draft | open | confirmed | cancelled (the web writes draft, then confirmed or cancelled)
  String get status => asStr(raw['status'], 'draft');
  String? get note => asStrOrNull(raw['note']);

  /// yyyy-mm-dd
  String get date => asStr(raw['date']);

  /// HH:mm
  String get time => asStr(raw['time']);

  /// Hours (web default 2)
  double get duration => asDouble(raw['duration'], 2);
  String get courtId => asStr(raw['courtId']);
  String get courtName => asStr(raw['courtName']);

  /// The answer labels (poll options)
  List<String> get answers => asStrList(raw['answers']);

  /// uid -> index of the chosen answer
  Map<String, dynamic> get responses => asMap(raw['responses']);

  /// uid -> log line of the vote (rules: a member writes only their own key)
  Map<String, dynamic> get voteLog => asMap(raw['voteLog']);

  /// Who an admin entered an answer for (proxy vote)
  Map<String, dynamic> get responseFor => asMap(raw['responseFor']);
  GameMode get mode => GameMode.parse(raw['mode']);
  GameType get gameType => GameType.parse(raw['gameType']);
  int get minPlayers => asInt(raw['minPlayers'], 4);

  /// Voting deadline, epoch ms (null = no deadline)
  int? get closesAtMs => flexMillis(raw['closesAt']);
  String? get sessionId => asStrOrNull(raw['sessionId']);

  /// Same id on every poll of a weekly repeat
  String? get seriesId => asStrOrNull(raw['seriesId']);
  int? get reachedAtMs => flexMillis(raw['reachedAt']);
  int? get createdAtMs => flexMillis(raw['createdAt']);
}

/// sessions/{id}. See js/sessions.js header. `tourney` holds the tournament state, see [TourneyState].
class SessionDoc extends GsDoc {
  SessionDoc(super.id, super.raw);
  factory SessionDoc.fromMap(String id, Map<String, dynamic> m) => SessionDoc(id, m);

  String get groupId => asStr(raw['groupId']);
  String? get pollId => asStrOrNull(raw['pollId']);

  /// yyyy-mm-dd (Bangkok wall clock)
  String get date => asStr(raw['date']);

  /// HH:mm, "" = whole day
  String get time => asStr(raw['time']);

  /// Hours (web default 2)
  double get duration => asDouble(raw['duration'], 2);
  String get courtId => asStr(raw['courtId']);
  List<dynamic> get courtNos => raw['courtNos'] is List ? List<dynamic>.from(raw['courtNos'] as List) : <dynamic>[];
  String get courtName => asStr(raw['courtName']);
  String get courtLocation => asStr(raw['courtLocation']);
  double get pricePerHour => asDouble(raw['pricePerHour']);

  /// "", cancelled or completed
  String get status => asStr(raw['status']);
  List<String> get players => asStrList(raw['players']);
  GameMode get mode => GameMode.parse(raw['mode']);
  GameType get gameType => GameType.parse(raw['gameType']);

  /// true = the bill was calculated and saved
  bool get calculated => raw['calculated'] == true;
  String get createdBy => asStr(raw['createdBy']);
  int? get createdAtMs => flexMillis(raw['createdAt']);
  String? get seriesId => asStrOrNull(raw['seriesId']);

  // ---- bill (fields the rules call billKeys) ----
  double get courtCost => asDouble(raw['courtCost']);
  String get courtPayer => asStr(raw['courtPayer']);

  /// [{brand, qty, price, cocksPerTube, total}]
  List<Map<String, dynamic>> get shuttlecocks => asMapList(raw['shuttlecocks']);
  double get shuttleTotal => asDouble(raw['shuttleTotal']);
  String get shuttlePayer => asStr(raw['shuttlePayer']);

  /// [{desc, amount, paidBy, forUid}]
  List<Map<String, dynamic>> get otherCosts => asMapList(raw['otherCosts']);
  double get otherTotal => asDouble(raw['otherTotal']);

  /// {totalBill, paidBy, diners[], receiptUrl, restaurantId, ...} or null
  Map<String, dynamic>? get dinner => asMapOrNull(raw['dinner']);

  /// {type: amount|percent, value}
  Map<String, dynamic>? get discount => asMapOrNull(raw['discount']);
  double get grandTotal => asDouble(raw['grandTotal']);

  /// "from__to" -> true once paid
  Map<String, dynamic> get settled => asMap(raw['settled']);
  int? get settledAtMs => flexMillis(raw['settledAt']);

  /// "Dinner after?" answers: uid -> answer
  Map<String, dynamic> get dinnerPoll => asMap(raw['dinnerPoll']);

  /// The tournament of this session, null when there is none
  TourneyState? get tourney {
    final t = raw['tourney'];
    return t is Map ? TourneyState.fromMap(t.cast<String, dynamic>()) : null;
  }

  bool get hasTournament => raw['tourney'] is Map;
}

/// sessions/{id}.tourney. Players are POSITIONS into [ids] (nested arrays are illegal in Firestore, keep it so).
/// The engine (P4) edits the map; this class is a typed read view plus [toMap] that keeps every field.
class TourneyState {
  TourneyState(Map<String, dynamic> raw) : _raw = deepCopy(raw) as Map<String, dynamic>;
  factory TourneyState.fromMap(Map<String, dynamic> m) => TourneyState(m);

  final Map<String, dynamic> _raw;

  Map<String, dynamic> toMap() => deepCopy(_raw) as Map<String, dynamic>;

  int get v => asInt(_raw['v'], 1);

  /// Format 1 (legacy 6 or 8 players) or 2 (4 to 20 players)
  int get fmt => _raw['fmt'] == 2 ? 2 : 1;

  /// Number of players
  int get n => asInt(_raw['n']);

  /// Players in the playoff (format 2)
  int? get q => asIntOrNull(_raw['q']);

  /// Player uids; every game refers to them by position
  List<String> get ids => asStrList(_raw['ids']);

  /// Tie-break shuffle of the positions
  List<int> get coin => asIntList(_raw['coin']);
  bool get drawn => _raw['drawn'] == true;

  /// Order of the semi-finals pairs (null until drawn)
  List<int>? get semi => _raw['semi'] is List ? asIntList(_raw['semi']) : null;

  /// Rotation games
  List<TourGame> get games => asMapList(_raw['games']).map(TourGame.new).toList();

  /// Playoff games
  List<TourGame> get po => asMapList(_raw['po']).map(TourGame.new).toList();

  /// [{p, why, note}] players who are out
  List<Map<String, dynamic>> get out => asMapList(_raw['out']);

  /// [{i, why, note}] players who are hurt
  List<Map<String, dynamic>> get hurt => asMapList(_raw['hurt']);

  /// [{i, from, to, at, old?}] players swapped in a session edit
  List<Map<String, dynamic>> get swaps => asMapList(_raw['swaps']);
}

/// One game of a tournament (rotation `ph: "rot"` or playoff `ph: "po"`). Sides are lists of positions.
class TourGame {
  TourGame(Map<String, dynamic> raw) : _raw = deepCopy(raw) as Map<String, dynamic>;
  final Map<String, dynamic> _raw;

  Map<String, dynamic> toMap() => deepCopy(_raw) as Map<String, dynamic>;

  String get ph => asStr(_raw['ph']);
  List<int> get a => asIntList(_raw['a']);
  List<int> get b => asIntList(_raw['b']);

  /// Scores; null = not played yet
  int? get sa => asIntOrNull(_raw['sa']);
  int? get sb => asIntOrNull(_raw['sb']);
  bool get done => sa != null;

  /// Playoff: label (S1, S2, F1, T1, R1...), final, third place, pair numbers
  String get lab => asStr(_raw['lab']);
  bool get fin => _raw['fin'] == true;
  bool get th => _raw['th'] == true;
  int? get pa => asIntOrNull(_raw['pa']);
  int? get pb => asIntOrNull(_raw['pb']);

  /// Walkover (21-0, never counted in stats) and void flags
  bool get wo => _raw['wo'] == true;
  bool get voided => _raw['v'] == true;

  /// Stand-ins [{from, to, why, note}]
  List<Map<String, dynamic>> get subs => asMapList(_raw['subs']);
  int? get woHurt => asIntOrNull(_raw['woHurt']);
}

/// matches/{id}: one saved match (best of N games). Live games use the id `{sid}_{gid}_{n}`.
class MatchDoc extends GsDoc {
  MatchDoc(super.id, super.raw);
  factory MatchDoc.fromMap(String id, Map<String, dynamic> m) => MatchDoc(id, m);

  /// Id of a live game: one id per game, so a game saved twice is one match
  static String liveId(String sessionId, String gid, int n) => '${sessionId}_${gid}_$n';

  String get groupId => asStr(raw['groupId']);
  String get sessionId => asStr(raw['sessionId']);

  /// yyyy-mm-dd
  String get date => asStr(raw['date']);
  GameType get type => GameType.parse(raw['type']);
  List<String> get teamA => asStrList(raw['teamA']);
  List<String> get teamB => asStrList(raw['teamB']);

  /// [{a, b}] points per game (a or b may be null for an empty game)
  List<MatchGame> get games => asMapList(raw['games']).map((g) => MatchGame(asIntOrNull(g['a']), asIntOrNull(g['b']))).toList();
  int get minutes => asInt(raw['minutes']);
  int? get startAtMs => flexMillis(raw['startAt']);
  int? get endAtMs => flexMillis(raw['endAt']);
  GameMode get mode => GameMode.parse(raw['mode']);
  String get createdBy => asStr(raw['createdBy']);
  int get createdAtMs => flexMillis(raw['createdAt']) ?? 0;
  bool get confirmed => raw['confirmed'] == true;
  String get confirmedBy => asStr(raw['confirmedBy']);
  int? get confirmedAtMs => flexMillis(raw['confirmedAt']);

  /// true = saved from the live score screen
  bool get live => raw['live'] == true;

  /// Who changed during the match (v281), up to 20 entries
  List<Map<String, dynamic>> get changes => asMapList(raw['changes']);
}

/// One game of a match
class MatchGame {
  const MatchGame(this.a, this.b);
  final int? a;
  final int? b;
}

/// liveGames/{uid} (old per-user board) and liveGames/s_{sid} (v283 session board: one scorer per session).
/// Strict rules: sa/sb 0..99, bo 1..5, a/b max 4, hist max 300, scorer {uid, dev, name} only, hbAt == request.time
/// (write it with the server timestamp sentinel, never a client time).
class LiveBoardDoc extends GsDoc {
  LiveBoardDoc(super.id, super.raw);
  factory LiveBoardDoc.fromMap(String id, Map<String, dynamic> m) => LiveBoardDoc(id, m);

  /// Board id of a session (rules boardId)
  static String boardId(String sid) => 's_$sid';

  String get hostId => asStr(raw['hostId']);

  /// Device id of the writing phone
  String get dev => asStr(raw['dev']);
  String get groupId => asStr(raw['groupId']);
  String get sid => asStr(raw['sid']);

  /// Id of this game inside the session (used in the saved match id)
  String get gid => asStr(raw['gid']);
  GameType get type => GameType.parse(raw['type']);
  List<String> get a => asStrList(raw['a']);
  List<String> get b => asStrList(raw['b']);
  int get sa => asInt(raw['sa']);
  int get sb => asInt(raw['sb']);

  /// Best of 1, 2 or 3 (1..5 allowed)
  int get bo => asInt(raw['bo'], 1);

  /// "A" or "B"
  String get serve => asStr(raw['serve'], 'A');

  /// Series wins {A, B}
  Map<String, dynamic> get sw => asMap(raw['sw']);

  /// Finished games of the series
  List<Map<String, dynamic>> get gl => asMapList(raw['gl']);

  /// Game over info (null while counting)
  Object? get over => raw['over'];

  /// Games already saved from this board
  int get saved => asInt(raw['saved']);

  /// Undo list, last 300 points
  List<dynamic> get hist => raw['hist'] is List ? List<dynamic>.from(raw['hist'] as List) : <dynamic>[];

  /// {uid, dev, name}
  Map<String, dynamic> get scorer => asMap(raw['scorer']);
  String get scorerUid => asStr(scorer['uid']);
  String get scorerDev => asStr(scorer['dev']);
  String get scorerName => asStr(scorer['name']);

  /// Server time of the last heartbeat (a server Timestamp)
  int? get hbAtMs => flexMillis(raw['hbAt']);

  /// Device a takeover takes the board from (rules tkFrom)
  String get tkFrom => asStr(raw['tkFrom']);

  /// Tournament stand-in data (map) or null
  Map<String, dynamic>? get tour => asMapOrNull(raw['tour']);
  int? get startedAtMs => flexMillis(raw['startedAt']);
  int? get firstAtMs => flexMillis(raw['firstAt']);

  /// setup | count | over
  String get phase => asStr(raw['phase']);
  bool get isTest => raw['test'] == true;

  /// The 10-minute rule: any member may delete a board whose heartbeat is this old (rules boardOk / delete)
  bool isDead(DateTime now, {Duration limit = const Duration(minutes: 10)}) {
    final h = hbAtMs ?? asIntOrNull(raw['hb']) ?? asIntOrNull(raw['updatedAt']);
    if (h == null) return true;
    return now.millisecondsSinceEpoch - h > limit.inMilliseconds;
  }
}
