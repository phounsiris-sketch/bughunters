/// js/settings.js merge of a manual player into my account (app owner only): pure rewriting of uids.
library;

import 'dart:convert';

/// js _swapUid: replace oldId by newId in a value (strings, "a__b" keys, lists without duplicates, maps)
Object? swapUid(Object? value, String oldId, String newId) {
  if (value == oldId) return newId;
  if (value is String) return value.split('__').map((p) => p == oldId ? newId : p).join('__');
  if (value is List) {
    final arr = value.map((v) => swapUid(v, oldId, newId)).toList();
    final out = <Object?>[];
    for (var i = 0; i < arr.length; i++) {
      final v = arr[i];
      if (v is String && arr.indexOf(v) != i) continue;
      out.add(v);
    }
    return out;
  }
  if (value is Map) return {for (final e in value.entries) swapUid(e.key.toString(), oldId, newId).toString(): swapUid(e.value, oldId, newId)};
  return value;
}

/// js mergeFieldUpdates: the fields of one doc that mention oldId rewritten; null when none does
Map<String, dynamic>? mergeFieldUpdates(Map<String, dynamic> data, List<String> fields, String oldId, String newId) {
  Map<String, dynamic>? update;
  for (final f in fields) {
    final v = data[f];
    if (v == null || !jsonEncode(v).contains(oldId)) continue;
    (update ??= {})[f] = swapUid(v, oldId, newId);
  }
  return update;
}

const sessionMergeFields = ['players', 'courtPayer', 'shuttlePayer', 'otherCosts', 'dinner', 'dinnerPoll', 'settled', 'settledAt', 'createdBy'];
const pollMergeFields = ['responses', 'votes', 'voteLog', 'createdBy', 'cancelledBy', 'confirmedPlayers'];
const matchMergeFields = ['teamA', 'teamB', 'createdBy', 'updatedBy', 'confirmedBy'];
