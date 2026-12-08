/// js/trash.js pure logic.
library;

import '../../../core/core.dart';

const int trashDays = 30;
const int trashMatchChunk = 200;

/// kind -> icon name (js TRASH_KINDS)
const Map<String, String> trashKindIcons = {
  'session': 'sessions',
  'poll': 'polls',
  'court': 'court',
  'shuttle': 'shuttle',
  'player': 'users',
  'qr': 'qr',
  'backup': 'history',
  'matches': 'scoreboard',
  'hof': 'trophy',
};

List<List<T>> trashChunk<T>(List<T> list, int n) => [for (var i = 0; i < list.length; i += n) list.sublist(i, i + n > list.length ? list.length : i + n)];

/// js cascadeUndoIds: the session first (the rules look at it), then its poll, record and games
String cascadeUndoIds(String? sessionId, String? pollId, String? hofId, [List<String>? matchIds]) =>
    [sessionId, pollId, hofId, ...?matchIds].where((e) => e != null && e.isNotEmpty).join(',');

/// The write ops that put a trash entry back (js restoreTrash). Returns ops for one atomic batch:
/// whole document, a single field, or the `items` of a deleted session's games; then the trash entry is deleted.
List<WriteOp> restoreOps(TrashDoc e) {
  final ops = <WriteOp>[];
  final items = e.raw['items'];
  if (items is List) {
    for (final m in items) {
      if (m is Map && m['id'] is String && m['data'] is Map) {
        ops.add(SetOp('matches/${m['id']}', Map<String, dynamic>.from(m['data'] as Map)));
      }
    }
  } else if (e.field != null) {
    ops.add(SetOp('${e.collection}/${e.docId}', {e.field!: e.value}, merge: true));
  } else {
    ops.add(SetOp('${e.collection}/${e.docId}', e.data ?? <String, dynamic>{}));
  }
  ops.add(DeleteOp('trash/${e.id}'));
  return ops;
}

/// Newest first
List<TrashDoc> sortTrash(List<TrashDoc> l) => [...l]..sort((a, b) => (b.deletedAtMs ?? 0).compareTo(a.deletedAtMs ?? 0));
