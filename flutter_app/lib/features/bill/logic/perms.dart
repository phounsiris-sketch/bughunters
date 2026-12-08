/// js/perms.js ownership helpers. firestore.rules enforce these for real; the UI only hides what a user may not do.
/// [can] is `ref.watch(canProvider(key))` resolved by the caller (core `memberCan`).
library;

import 'package:godsmash/core/core.dart';

/// Who is acting: their uid and the group permission check
class Actor {
  const Actor({required this.uid, required this.can});
  final String? uid;

  /// createPoll | editSession | editBill | editConfig
  final bool Function(String key) can;

  bool isMine(String? createdBy) => uid != null && createdBy == uid;

  /// Confirm / cancel / answer-for-others on a poll
  bool canManagePoll(PollDoc p) => can('createPoll') || isMine(p.createdBy);

  /// Date, time, court, players of a session
  bool canEditSessionDetails(SessionDoc s) => can('editSession') || isMine(s.createdBy);

  /// Costs, payers, dinner, payments of a session
  bool canEditBill(SessionDoc s) => can('editBill') || isMine(s.createdBy);

  bool canDeleteSession(SessionDoc s) => can('editSession') || isMine(s.createdBy);

  /// js _canMarkTransfer (same as the rules, v231): the payer, the receiver, whoever edits the bill, the organiser,
  /// or any player when a manual player (no account) is part of the payment.
  bool canMarkTransfer(SessionDoc s, LedgerTransfer tr, Map<String, UserDoc> users) {
    final me = uid;
    if (me == null) return false;
    if (canEditBill(s) || s.createdBy == me) return true;
    if (!s.players.contains(me) && s.courtPayer != me && s.shuttlePayer != me) return false;
    if (me == tr.from || me == tr.to) return true;
    return (users[tr.from]?.manual ?? false) || (users[tr.to]?.manual ?? false);
  }
}
