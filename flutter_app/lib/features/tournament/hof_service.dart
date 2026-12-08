/// Hall of Fame saving, the screen-less part of js/hallfame.js: write once per result, keep a copy on this phone when the
/// database refuses, take the record with a cleared tournament and put it back on Undo.
library;

import 'dart:convert';

import 'engine.dart';
import 'hof.dart';
import 'store.dart';

class HofService {
  HofService({required this.store, required this.gid, required this.me, this.local});
  final TournamentStore store;
  final String gid;
  final String me;
  final HofLocal? local;

  /// Last records read from the database (to keep the createdBy of a record that is saved again)
  List<J> stored = const [];

  /// true after a refused read or write: the screen shows the quiet "not saved for everyone yet" note
  bool denied = false;
  final Map<String, String> _saved = {};

  static String sigOf(J rec) => jsonEncode([rec['champion'], rec['runnerUp'], rec['third'], rec['finalScore'], rec['finalGames'], rec['outs'], rec['date']]);

  /// A tournament has just finished (or its result changed): keep the winners. A refused write is kept on this phone.
  Future<void> save(J session, String Function(String uid) nameOf) async {
    if (gid.isEmpty) return;
    final rec = hofRecord(session, gid, nameOf, me);
    if (rec == null) return;
    final sid = rec['sid'] as String, sig = sigOf(rec);
    if (_saved[sid] == sig) return;
    _saved[sid] = sig;
    final prev = stored.where((r) => r['sid'] == sid).toList();
    if (prev.isNotEmpty && (prev.first['createdBy'] ?? '') != '') rec['createdBy'] = prev.first['createdBy'];
    try {
      await store.saveHof(gid, rec);
      await local?.drop(gid, sid);
    } catch (_) {
      _saved.remove(sid);
      denied = true;
      await local?.put(gid, rec);
    }
  }

  /// Clearing a tournament takes its record with it. Returns the record (for Undo) or null; throws when the delete is refused.
  Future<J?> take(String sid) async {
    if (gid.isEmpty) return null;
    await local?.drop(gid, sid);
    _saved.remove(sid);
    final rec = await store.getHof(gid, sid);
    if (rec == null) return null;
    await store.deleteHof(gid, sid);
    return rec;
  }

  /// Undo of a clear: write the record back with the same id and data. Never throws; true when it is back.
  Future<bool> restore(J rec) async {
    if (gid.isEmpty || (rec['sid'] ?? '') == '') return false;
    try {
      final w = <String, dynamic>{for (final e in rec.entries) e.key: e.value};
      await store.saveHof(gid, w);
      _saved[rec['sid'] as String] = sigOf(rec);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> remove(String sid) async {
    await store.deleteHof(gid, sid);
    await local?.drop(gid, sid);
  }
}
