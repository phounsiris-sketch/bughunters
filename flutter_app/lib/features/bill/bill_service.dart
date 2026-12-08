/// Every write of the bill package goes through [BillService]. The single refusal point is [billWriteGuard]: it
/// refuses unless `GS_ENV` is `test` (the project rule for the rebuild). Underneath, the core `GuardedWriter` applies
/// its own env check as well, so a live read-only build is blocked twice.
///
/// Writes use exactly the fields the web writes (js/sessions.js, polls.js, payments.js, trash.js); firestore.rules
/// check strict key sets on some of them.
library;

import 'package:godsmash/core/core.dart';

import '_contracts.dart';
import 'logic/poll_logic.dart';
import 'logic/session_logic.dart';

const String _gsEnv = buildWriteEnv; // 'test' = this build may write (core/data/write_guard.dart)

class BillWriteRefused implements Exception {
  const BillWriteRefused(this.what);
  final String what;
  @override
  String toString() => 'BillWriteRefused: $what refused, GS_ENV is not "test".';
}

/// The one function every write calls first. [env] is only for tests.
void billWriteGuard(String what, {String env = _gsEnv}) {
  if (env != 'test') throw BillWriteRefused(what);
}

/// A problem the UI shows as a toast: [key] is an i18n key
class BillError implements Exception {
  const BillError(this.key, [this.args]);
  final String key;
  final Map<String, Object?>? args;
  @override
  String toString() => 'BillError($key)';
}

/// Reads the service needs right before a write (fresh documents). Small on purpose so tests can fake it.
abstract class BillReads {
  Future<PollDoc?> poll(String id);
  Future<SessionDoc?> session(String id);

  /// Raw data of a document to move to the trash (collection may be a path like groups/g1/hallOfFame)
  Future<Map<String, dynamic>?> docData(String collection, String id);
  Future<List<({String id, Map<String, dynamic> data})>> matchesOfSession(String gid, String sid);
  Future<bool> hofExists(String gid, String sid);
  Future<Map<String, dynamic>?> trashEntry(String id);
}

class RepoBillReads implements BillReads {
  RepoBillReads(this.repos);
  final GsRepos repos;

  @override
  Future<PollDoc?> poll(String id) => repos.polls.getDoc(id);
  @override
  Future<SessionDoc?> session(String id) => repos.sessions.getDoc(id);

  @override
  Future<Map<String, dynamic>?> docData(String collection, String id) async {
    if (collection == 'sessions') return (await repos.sessions.getDoc(id))?.toMap();
    if (collection == 'polls') return (await repos.polls.getDoc(id))?.toMap();
    final p = collection.split('/');
    if (p.length == 3 && p[0] == 'groups' && p[2] == 'hallOfFame') return (await repos.hallOfFame(p[1]).getDoc(id))?.toMap();
    throw ArgumentError('docData: $collection is not a collection of the bill package');
  }

  @override
  Future<List<({String id, Map<String, dynamic> data})>> matchesOfSession(String gid, String sid) async {
    final list = await repos.matches.getWhere({'groupId': gid, 'sessionId': sid});
    return [for (final m in list) (id: m.id, data: m.toMap())];
  }

  @override
  Future<bool> hofExists(String gid, String sid) async => (await repos.hallOfFame(gid).getDoc(sid)) != null;

  @override
  Future<Map<String, dynamic>?> trashEntry(String id) async => (await repos.trash.getDoc(id))?.toMap();
}

/// How a player edit changes the tournament and the poll (js sessionPlayersGate's `ex`)
class PlayersEx {
  const PlayersEx({this.swapFrom, this.swapTo, this.tourney, this.cancelTournament = false});
  final String? swapFrom;
  final String? swapTo;

  /// The tournament after the swap (written together with the players)
  final Map<String, dynamic>? tourney;
  final bool cancelTournament;
  bool get hasSwap => swapFrom != null && swapTo != null;
}

/// What the gate decided
class PlayersDecision {
  const PlayersDecision.go(this.players, this.ex) : ask = false;
  const PlayersDecision.ask(this.players) : ask = true, ex = null;
  final bool ask;

  /// The players to save (for `ask`: the new list; the UI may also keep the old one)
  final List<String> players;
  final PlayersEx? ex;
}

/// js sessionPlayersGate, without the UI: what to do when the players of [s] become [newPlayers].
PlayersDecision decidePlayers(SessionDoc s, List<String> newPlayers, TournamentPort port) {
  final running = port.isRunning(s.raw);
  final cur = running ? port.currentIds(s.raw) : s.players;
  final out = [for (final u in cur) if (!newPlayers.contains(u)) u];
  final inn = [for (final u in newPlayers) if (!cur.contains(u)) u];
  if (out.isEmpty && inn.isEmpty) return PlayersDecision.go(newPlayers, null);
  if (out.length == 1 && inn.length == 1) {
    if (running) {
      final t2 = port.swap(s.raw, out.first, inn.first);
      if (t2 != null) return PlayersDecision.go(newPlayers, PlayersEx(swapFrom: out.first, swapTo: inn.first, tourney: t2));
    } else {
      return PlayersDecision.go(newPlayers, PlayersEx(swapFrom: out.first, swapTo: inn.first));
    }
  }
  if (!running) return PlayersDecision.go(newPlayers, null);
  return PlayersDecision.ask(newPlayers);
}

class BillService {
  BillService({required this.repos, required this.reads, this.env = _gsEnv});
  final GsRepos repos;
  final BillReads reads;
  final String env;

  int _now() => DateTime.now().millisecondsSinceEpoch;

  void _w(String what) => billWriteGuard(what, env: env);

  // ------------------------------------------------------------------ polls

  /// js submitPoll / dbCreatePoll: one poll per week of the series
  Future<void> createPolls(String gid, List<Map<String, dynamic>> docs) async {
    _w('createPolls');
    for (final d in docs) {
      await repos.polls.create({...GsRepos.withGroup(d, gid), 'createdAt': FieldOp.serverTimestamp});
    }
  }

  Future<void> updatePoll(String id, Map<String, dynamic> fields) {
    _w('updatePoll');
    return repos.polls.patch(id, fields);
  }

  /// js respondPoll: tap an answer (tap again clears it). Older rules refused the vote log: retry with the vote only.
  Future<void> vote(PollDoc poll, String uid, int idx, {required int groupMin, required bool canManage}) async {
    _w('vote');
    if (!isPollOpenStatus(poll)) throw const BillError('pollClosed');
    if (!pollVotingOpen(poll, _now())) throw const BillError('votingClosed');
    if (poll.raw['answers'] is! List) {
      // old multi-option poll: only whoever manages it moves it to the current shape
      if (!canManage) throw const BillError('pollLegacyReadOnly');
      final mig = legacyPollMigration(poll);
      final next = mig.responses[uid] == idx ? -1 : idx;
      final resp = Map<String, int>.from(mig.responses);
      if (next == -1) {
        resp.remove(uid);
      } else {
        resp[uid] = next;
      }
      await repos.polls.patch(poll.id, {...mig.fields, 'responses': resp});
      return;
    }
    final f = voteFields(poll, uid, idx, groupMin, _now());
    try {
      await repos.polls.patch(poll.id, f.full);
    } catch (e) {
      if (e.toString().contains('permission-denied')) {
        await repos.polls.patch(poll.id, f.basic);
        return;
      }
      rethrow;
    }
  }

  /// js showVoteForOthers: the organiser's answers for people who replied in chat or have no account
  Future<void> voteForOthers(String pollId, Map<String, int> initial, Map<String, int> chosen, {required String byUid, required bool canManage, required int groupMin}) async {
    _w('voteForOthers');
    final fresh = await reads.poll(pollId);
    if (fresh == null) throw const BillError('noData');
    if (!canManage) throw const BillError('noPermission');
    if (!isPollOpenStatus(fresh)) throw const BillError('pollClosed');
    final changed = pollVoteChanges(initial, chosen);
    if (fresh.raw['answers'] is List) {
      final upd = proxyVoteFields(fresh, changed, byUid, groupMin, _now());
      if (upd.isNotEmpty) await repos.polls.patch(pollId, upd);
    } else {
      final mig = legacyPollMigration(fresh);
      changed.forEach((u, a) {
        if (a < 0) {
          mig.responses.remove(u);
        } else {
          mig.responses[u] = a;
        }
      });
      await repos.polls.patch(pollId, {...mig.fields, 'responses': mig.responses});
    }
  }

  /// js confirmPoll: the poll becomes a session with the players who said Join, in one batch. Returns the new session id.
  Future<String> confirmPoll(
    String pollId, {
    required String actingUid,
    required bool canManage,
    required int groupMin,
    required ({CourtDoc? court, double price}) Function(String courtId) courtOf,
  }) async {
    _w('confirmPoll');
    final poll = await reads.poll(pollId);
    if (poll == null) throw const BillError('noData');
    if (!canManage) throw const BillError('noPermission');
    if (!isPollOpenStatus(poll)) throw const BillError('pollClosed');
    final np = normalizePoll(poll);
    final min = pollMinPlayers(poll, groupMin);
    final players = np.uidsFor(0);
    if (players.length < min) throw BillError('needMinPlayers', {'n': min});
    final c = courtOf(np.courtId);
    final sid = repos.sessions.newId();
    final session = sessionFromPoll(poll, np, players, c.court, c.price, actingUid);
    await repos.writer.commitBatch([
      SetOp('sessions/$sid', {...GsRepos.withGroup(session, poll.groupId), 'createdAt': FieldOp.serverTimestamp}),
      UpdateOp('polls/$pollId', {'status': 'confirmed', 'confirmedPlayers': players, 'sessionId': sid, 'confirmedAt': _now()}),
    ]);
    return sid;
  }

  /// js showEditPoll save: the poll, and the session of a confirmed poll follows (one batch)
  Future<void> editPoll(String pollId, Map<String, dynamic> upd, {Map<String, dynamic>? sessionChanges, String? sessionId}) async {
    _w('editPoll');
    if (sessionId != null && sessionChanges != null && sessionChanges.isNotEmpty) {
      await repos.writer.commitBatch([UpdateOp('polls/$pollId', upd), UpdateOp('sessions/$sessionId', sessionChanges)]);
    } else {
      await repos.polls.patch(pollId, upd);
    }
  }

  Future<void> cancelPoll(String pollId, String uid) {
    _w('cancelPoll');
    return repos.polls.patch(pollId, {'status': 'cancelled', 'cancelledAt': _now(), 'cancelledBy': uid});
  }

  /// js deletePoll / deleteSessionAndPoll: the poll alone goes to the trash (30 days, Undo). Returns the trash id.
  Future<String> deletePoll(PollDoc poll, {required String label, required String uid}) {
    _w('deletePoll');
    return _trashOne('poll', 'polls', poll.id, label, uid, poll.groupId);
  }

  /// js pollApplySwap (v242): a swapped session player takes the old player's poll answer
  Future<bool> pollApplySwap(String pollId, String from, String to, String by) async {
    _w('pollApplySwap');
    final p = await reads.poll(pollId);
    if (p == null) return false;
    final upd = pollSwapFields(p, from, to, by);
    if (upd == null) return false;
    await repos.polls.patch(pollId, upd);
    return true;
  }

  // ------------------------------------------------------------------ sessions

  /// js submitNewSession / dbCreateSession. Returns the new ids.
  Future<List<String>> createSessions(String gid, List<Map<String, dynamic>> docs) async {
    _w('createSessions');
    final ids = <String>[];
    for (final d in docs) {
      ids.add(await repos.sessions.create({...GsRepos.withGroup(d, gid), 'createdAt': FieldOp.serverTimestamp}));
    }
    return ids;
  }

  Map<String, dynamic> _withEx(Map<String, dynamic> data, PlayersEx? ex) {
    final w = {...data};
    if (ex != null && ex.cancelTournament) {
      w['tourney'] = FieldOp.delete;
    } else if (ex != null && ex.tourney != null) {
      w['tourney'] = ex.tourney;
    }
    return w;
  }

  /// js dbUpdateSession(id, sessionWriteEx(data, ex)): details (date, time, court, players...) together with the tournament
  Future<void> updateSession(String id, Map<String, dynamic> data, {PlayersEx? ex}) {
    _w('updateSession');
    return repos.sessions.patch(id, _withEx(data, ex));
  }

  /// js sessionAfterPlayers: after the save the same swap goes to the poll. A failure is returned, not thrown.
  Future<bool> afterPlayers(SessionDoc s, PlayersEx? ex, String by) async {
    if (ex == null || !ex.hasSwap || s.pollId == null) return true;
    try {
      await pollApplySwap(s.pollId!, ex.swapFrom!, ex.swapTo!, by);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Someone else published the bill while I was editing (js billAt guard). True = changed under me.
  Future<bool> billChangedMeanwhile(String sessionId, int baseBillAt) async {
    final live = await reads.session(sessionId);
    if (live == null) return false;
    final at = live.raw['billAt'] is num ? (live.raw['billAt'] as num).toInt() : 0;
    return at != baseBillAt;
  }

  /// js _saveSessionCostsGo (bill part): publish the bill. [data] comes from [editToSessionData].
  /// Paid marks of unchanged payments stay (js _keepPaidMarks). Returns the saved fields.
  Future<Map<String, dynamic>> publishBill(SessionDoc old, Map<String, dynamic> data, {PlayersEx? ex, int roundTo = 1000}) async {
    _w('publishBill');
    final out = {...data, 'calculated': true, 'billAt': _now()};
    final keep = keepPaidMarks(old, out, roundTo: roundTo);
    out['settled'] = keep.settled;
    out['settledAt'] = keep.settledAt;
    out['status'] = billStatus(out, keep.settled, roundTo: roundTo);
    await repos.sessions.patch(old.id, _withEx(out, ex));
    return out;
  }

  /// js _saveSessionCostsGo for someone who may edit the details only: the bill stays untouched
  Future<Map<String, dynamic>> saveDetailsOnly(String id, Map<String, dynamic> data, {PlayersEx? ex}) async {
    _w('saveDetailsOnly');
    final details = {for (final k in ['date', 'time', 'duration', 'courtId', 'courtName', 'courtLocation', 'pricePerHour', 'players']) k: data[k]};
    await repos.sessions.patch(id, _withEx(details, ex));
    return details;
  }

  /// "Dinner after?" answer of the signed-in player
  Future<void> answerDinner(String sessionId, String uid, bool yes) {
    _w('answerDinner');
    return repos.sessions.patch(sessionId, {'dinnerPoll.$uid': yes});
  }

  /// js cancel: the session stays but is marked cancelled (status only, a detail edit)
  Future<void> cancelSession(String sessionId) {
    _w('cancelSession');
    return repos.sessions.patch(sessionId, {'status': 'cancelled'});
  }

  // ------------------------------------------------------------------ payments

  /// js settleTransfers: mark payments of one session paid / unpaid, on the fresh document
  Future<void> settleTransfers(String sessionId, List<String> keys, bool value, {int roundTo = 1000}) async {
    _w('settleTransfers');
    final fresh = await reads.session(sessionId);
    if (fresh == null) throw const BillError('noData');
    await repos.sessions.patch(sessionId, settleFields(fresh, keys, value, _now(), roundTo: roundTo));
  }

  // ------------------------------------------------------------------ trash and delete cascade (v241)

  Future<String> _trashOne(String kind, String collection, String docId, String label, String uid, String? gid) async {
    final data = await reads.docData(collection, docId);
    if (data == null) throw const BillError('noData');
    final trashId = repos.writer.newId('trash');
    final entry = <String, dynamic>{
      'kind': kind,
      'collection': collection,
      'docId': docId,
      'label': label,
      if (gid != null && gid.isNotEmpty) 'groupId': gid,
      'deletedBy': uid,
      'deletedAt': _now(),
      'data': data,
    };
    await repos.writer.commitBatch([SetOp('trash/$trashId', entry), DeleteOp('$collection/$docId')]);
    return trashId;
  }

  /// js trashSessionMatches: the games of the session go to the trash, 200 per entry
  Future<List<String>> _trashMatches(String sid, String gid, String label, String uid) async {
    final items = await reads.matchesOfSession(gid, sid);
    final out = <String>[];
    for (final part in trashChunk(items, trashMatchChunk)) {
      final tid = repos.writer.newId('trash');
      final entry = <String, dynamic>{
        'kind': 'matches',
        'collection': 'matches',
        'docId': sid,
        'label': t('trashGamesLabel', {'name': label, 'n': part.length}),
        'groupId': gid,
        'deletedBy': uid,
        'deletedAt': _now(),
        'items': [for (final m in part) {'id': m.id, 'data': m.data}],
      };
      await repos.writer.commitBatch([SetOp('trash/$tid', entry), for (final m in part) DeleteOp('matches/${m.id}')]);
      out.add(tid);
    }
    return out;
  }

  /// js _deleteSessionRun (v241, unchanged): everything of the session goes to the trash, ONE Undo brings it all back.
  /// Order: its games, its Hall of Fame record, the session, a confirmed poll (the games and the record first: the
  /// rules look at the session to see who may delete them). Returns the comma-separated trash ids for [undo].
  /// If something stops half way, what was moved is put back.
  Future<String> deleteSessionCascade(SessionDoc session, {required String uid, PollDoc? linkedPoll}) async {
    _w('deleteSessionCascade');
    final sid = session.id;
    final gid = session.groupId;
    final label = trashLabelSession(session);
    PollDoc? pl = linkedPoll;
    if (!(pl != null && pl.status == 'confirmed' && pl.sessionId == sid)) pl = null;
    String? sessionTrash, pollTrash, hofTrash;
    final matchTrash = <String>[];
    try {
      matchTrash.addAll(await _trashMatches(sid, gid, label, uid));
      if (gid.isNotEmpty && await reads.hofExists(gid, sid)) {
        hofTrash = await _trashOne('hof', 'groups/$gid/hallOfFame', sid, label, uid, gid);
      }
      sessionTrash = await _trashOne('session', 'sessions', sid, label, uid, gid);
      if (pl != null) {
        try {
          pollTrash = await _trashOne('poll', 'polls', pl.id, label, uid, gid);
        } catch (_) {
          pollTrash = null; // the session is gone already: a poll that stays is fine (as in the web)
        }
      }
    } catch (e) {
      if (sessionTrash == null) {
        final back = cascadeUndoIds(null, null, hofTrash, matchTrash);
        for (final id in back.split(',').where((x) => x.isNotEmpty)) {
          try {
            await restoreTrash(id);
          } catch (_) {}
        }
      }
      rethrow;
    }
    return cascadeUndoIds(sessionTrash, pollTrash, hofTrash, matchTrash);
  }

  /// js restoreTrash: put a trashed item back where it was. Returns (collection, docId) of what came back.
  Future<({String collection, String docId})> restoreTrash(String trashId) async {
    _w('restoreTrash');
    final e = await reads.trashEntry(trashId);
    if (e == null) throw const BillError('noData');
    final collection = asStr(e['collection']);
    final docId = asStr(e['docId']);
    final ops = <WriteOp>[];
    if (e['items'] is List) {
      for (final m in e['items'] as List) {
        if (m is Map) ops.add(SetOp('matches/${m['id']}', Map<String, dynamic>.from(m['data'] as Map)));
      }
    } else if (e['field'] != null) {
      ops.add(SetOp('$collection/$docId', {asStr(e['field']): e['value']}, merge: true));
    } else {
      ops.add(SetOp('$collection/$docId', Map<String, dynamic>.from(e['data'] as Map)));
    }
    ops.add(DeleteOp('trash/$trashId'));
    await repos.writer.commitBatch(ops);
    return (collection: collection, docId: docId);
  }

  /// js undoLast: the ids may be several, joined by commas (session first). Returns the id of a restored session, if any.
  Future<String?> undo(String trashIds) async {
    _w('undo');
    String? session;
    for (final id in trashIds.split(',').where((x) => x.isNotEmpty)) {
      final r = await restoreTrash(id);
      if (r.collection == 'sessions') session = r.docId;
    }
    return session;
  }
}
