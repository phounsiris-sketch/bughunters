/// Port of js/notify.js computeNotifications and its local state (seen time, deleted items). Pure Dart.
library;

import 'dart:convert';

import '../../../core/core.dart';
import '../_contracts.dart';
import 'poll_util.dart';

typedef Tr = String Function(String key, [Map<String, Object?>? vars]);

/// One bell item. [cat] is `notif` (blue) or `remind` (amber). [route] is a go_router location.
class NotifEvent {
  const NotifEvent({required this.id, required this.cat, required this.type, required this.time, required this.icon, required this.text, required this.route});
  final String id;
  final String cat;
  final String type;
  final int time;
  final String icon;
  final String text;
  final String route;
}

/// Deleted items of this device (js notifHidden_UID)
class NotifHidden {
  const NotifHidden({this.ids = const [], this.before = 0});
  final List<String> ids;
  final int before;

  bool hides(NotifEvent e) => e.time <= before || ids.contains(e.id);

  NotifHidden withId(String id) => ids.contains(id) ? this : NotifHidden(ids: [...ids, id].reversed.take(300).toList().reversed.toList(), before: before);
  NotifHidden clearedAt(int ms) => NotifHidden(ids: const [], before: ms);

  String toJson() => jsonEncode({'ids': ids, 'before': before});
  static NotifHidden parse(String? s) {
    try {
      final m = jsonDecode(s ?? '') as Map<String, dynamic>;
      return NotifHidden(ids: asStrList(m['ids']), before: asInt(m['before']));
    } catch (_) {
      return const NotifHidden();
    }
  }
}

/// js _today9: today 9:00 Bangkok, in ms
int today9(int nowMs) {
  final l = DateTime.fromMillisecondsSinceEpoch(nowMs + bkkMs, isUtc: true);
  return DateTime.utc(l.year, l.month, l.day, 9).millisecondsSinceEpoch - bkkMs;
}

class NotifInput {
  const NotifInput({
    required this.me,
    required this.nowMs,
    required this.polls,
    required this.sessions,
    this.invitesIn = const [],
    this.members = const [],
    this.groupName = '',
    this.isGroupAdmin = false,
    required this.nameOf,
    required this.t,
    this.minPlayers = 4,
    this.hidden = const NotifHidden(),
    this.roundTo = roundTo_,
    this.currencySymbol = '₭',
  });
  final String me;
  final int nowMs;
  final List<PollDoc> polls;
  final List<SessionDoc> sessions;
  final List<InviteDoc> invitesIn;
  final List<MemberDoc> members;
  final String groupName;
  final bool isGroupAdmin;
  final String Function(String uid) nameOf;
  final Tr t;
  final int minPlayers;
  final NotifHidden hidden;
  final int roundTo;
  final String currencySymbol;
  static const roundTo_ = 1000;
}

String _money(num n, String sym) => '${groupThousands(n)} $sym';

/// js computeNotifications: all events for me (not deleted), newest first, at most 100
List<NotifEvent> computeNotifications(NotifInput x) {
  final me = x.me, now = x.nowMs, t = x.t;
  final today = todayIsoBkk(now);
  final events = <NotifEvent>[];
  String d(String iso) => fmtDateIso(iso);

  for (final p in x.polls) {
    final np = NormPoll.of(p);
    final answered = np.responses.containsKey(me);
    final isOpenStatus = p.status == 'draft' || p.status == 'open';
    final archived = isPollArchived(p, today);
    if (isOpenStatus && !archived && !answered) {
      events.add(NotifEvent(id: 'poll_${p.id}', cat: 'notif', type: 'newPoll', time: p.createdAtMs ?? 0, icon: 'polls',
          text: t('nNewPoll', {'name': x.nameOf(p.createdBy), 'date': d(np.date)}), route: '/polls'));
    }
    final open = isOpenStatus && !archived;
    final min = int.tryParse('${p.raw['minPlayers']}') ?? x.minPlayers;
    final joins = np.responses.values.where((v) => v == 0).length;
    for (final e in p.voteLog.entries) {
      final voter = e.key;
      final v = e.value;
      if (v is! Map) continue;
      final by = asStr(v['by']);
      final at = asIntOrNull(v['at']);
      if (voter == me || by == me || at == null || at == 0) continue;
      final a = v['a'];
      final String what;
      if (a == 0) {
        what = t('nVotedJoin');
      } else if (a == -1) {
        what = t('nVoteCleared');
      } else {
        final raw = a is num && a.toInt() < np.answers.length && a.toInt() >= 0 ? np.answers[a.toInt()] : '';
        final label = (raw == 'Join' || raw == 'ມາ') ? t('answerJoin') : (raw == 'Skip' || raw == 'ບໍ່ມາ') ? t('answerSkip') : raw;
        what = t('nVotedSkip', {'answer': label});
      }
      final base = by.isNotEmpty && by != voter
          ? t('nVotedFor', {'by': x.nameOf(by), 'name': x.nameOf(voter), 'what': what})
          : t('nVoted', {'name': x.nameOf(voter), 'what': what});
      final text = '$base · ${d(np.date)}${open ? ' · $joins/$min' : ''}';
      events.add(NotifEvent(id: 'vote_${p.id}_${voter}_$at', cat: 'notif', type: a == 0 ? 'voteJoin' : 'voteOther', time: at, icon: 'vote', text: text, route: '/polls'));
    }
    final reached = p.reachedAtMs;
    if (reached != null && reached != 0) {
      events.add(NotifEvent(id: 'full_${p.id}', cat: 'notif', type: 'pollFull', time: reached, icon: 'users',
          text: t(p.createdBy == me && open ? 'nPollFullCreator' : 'nPollFull', {'date': d(np.date), 'n': joins, 'min': min}), route: '/polls'));
    }
    final closesAt = pollClosesAt(p);
    if (open && closesAt != 0) {
      if (!np.responses.containsKey(me) && now >= closesAt - 3 * 3600000 && now < closesAt) {
        events.add(NotifEvent(id: 'closing_${p.id}', cat: 'remind', type: 'closeSoon', time: closesAt - 3 * 3600000, icon: 'clock',
            text: t('nCloseSoon', {'left': fmtTimeLeft(closesAt - now, (k) => t(k)), 'date': d(np.date), 'court': np.courtName}), route: '/polls'));
      }
      if (now >= closesAt && (p.createdBy == me || np.responses.containsKey(me))) {
        events.add(NotifEvent(id: 'closed_${p.id}', cat: 'notif', type: 'closed', time: closesAt, icon: 'lock',
            text: t(p.createdBy == me ? 'nClosedCreator' : 'nClosed', {'date': d(np.date), 'n': joins, 'min': min}), route: '/polls'));
      }
    }
    if (p.status == 'confirmed' && np.responses[me] == 0) {
      final conf = flexMillis(p.raw['confirmedAt']) ?? 0;
      events.add(NotifEvent(id: 'conf_${p.id}', cat: 'notif', type: 'confirmed', time: conf != 0 ? conf : (p.createdAtMs ?? 0), icon: 'check',
          text: t('nConfirmed', {'date': d(np.date), 'court': np.courtName}),
          route: p.sessionId != null && p.sessionId!.isNotEmpty ? Routes.sessionPath(p.sessionId!) : '/polls'));
    }
    final cancelledAt = flexMillis(p.raw['cancelledAt']) ?? 0;
    final cancelledBy = asStr(p.raw['cancelledBy']).isNotEmpty ? asStr(p.raw['cancelledBy']) : p.createdBy;
    if (p.status == 'cancelled' && cancelledAt != 0 && np.responses.containsKey(me) && cancelledBy != me) {
      events.add(NotifEvent(id: 'cancel_${p.id}', cat: 'notif', type: 'cancelled', time: cancelledAt, icon: 'close',
          text: t('nCancelled', {'name': x.nameOf(cancelledBy), 'date': d(np.date), 'court': np.courtName}), route: '/polls'));
    }
  }

  for (final i in x.invitesIn) {
    if (i.status != 'pending') continue;
    events.add(NotifEvent(id: 'inv_${i.id}', cat: 'notif', type: 'invite', time: i.createdAtMs ?? now, icon: 'users',
        text: t('nInvite', {'name': x.nameOf(i.from), 'date': d(i.date)}), route: Routes.publicPath(tab: 'buddies')));
  }

  if (x.isGroupAdmin) {
    for (final m in x.members) {
      if (m.status != 'pending') continue;
      events.add(NotifEvent(id: 'req_${m.id}', cat: 'notif', type: 'joinRequest', time: m.joinedAtMs ?? now, icon: 'users',
          text: t('nJoinRequest', {'name': x.nameOf(m.uid), 'group': x.groupName}), route: '/group-members'));
    }
  }

  final owe = <String, double>{};
  var oweLatest = 0;
  for (final s in x.sessions) {
    final start = sessionStartMs(s);
    if (start != 0 && s.players.contains(me) && now >= start - 3600000 && now < start) {
      events.add(NotifEvent(id: 'soon_${s.id}', cat: 'remind', type: 'gameSoon', time: start - 3600000, icon: 'clock',
          text: t('nGameSoon', {'time': s.time, 'court': s.courtName}), route: Routes.sessionPath(s.id)));
    }
    if (!s.calculated) continue;
    final L = computeLedger(s.raw, roundTo: x.roundTo);
    final involved = s.players.contains(me) || L.shares.containsKey(me);
    final billAt = flexMillis(s.raw['billAt']);
    if (involved && billAt != null && billAt != 0) {
      final mine = L.transfers.where((tr) => tr.from == me).fold<double>(0, (a, tr) => a + tr.amount);
      events.add(NotifEvent(id: 'bill_${s.id}', cat: 'notif', type: 'billReady', time: billAt, icon: 'sessions',
          text: '${mine != 0 ? t('nBillOwe', {'amount': _money(mine, x.currencySymbol)}) : t('nBillNothing')} • ${d(s.date)}',
          route: Routes.sessionPath(s.id, tab: 'bill')));
    }
    final at = asMap(s.raw['settledAt']);
    final settled = s.settled;
    for (final tr in L.transfers) {
      final atMs = flexMillis(at[tr.key]) ?? 0;
      if (tr.to == me && settled[tr.key] == true && atMs != 0) {
        events.add(NotifEvent(id: 'paid_${s.id}_${tr.key}', cat: 'notif', type: 'paidToYou', time: atMs, icon: 'wallet',
            text: t('nPaidToYou', {'name': x.nameOf(tr.from), 'amount': _money(tr.amount, x.currencySymbol)}), route: Routes.sessionPath(s.id, tab: 'bill')));
      }
      if (tr.from == me && settled[tr.key] != true) {
        owe[tr.to] = (owe[tr.to] ?? 0) + tr.amount;
        if ((billAt ?? 0) > oweLatest) oweLatest = billAt ?? 0;
      }
    }
  }

  final nine = today9(now);
  final day = DateTime.fromMillisecondsSinceEpoch(nine + bkkMs, isUtc: true).toIso8601String().substring(0, 10);
  final remindAt = now >= nine ? nine : nine - 86400000;
  for (final e in owe.entries) {
    events.add(NotifEvent(id: 'owe_${e.key}_$day', cat: 'remind', type: 'payReminder', time: remindAt > oweLatest ? remindAt : oweLatest, icon: 'wallet',
        text: t('nOweReminder', {'name': x.nameOf(e.key), 'amount': _money(e.value, x.currencySymbol)}), route: '/payments'));
  }

  final out = stableSorted<NotifEvent>(events.where((e) => !x.hidden.hides(e)), (a, b) => b.time - a.time);
  return out.take(100).toList();
}

/// js updateNotifications badge: how many events are newer than the last time the bell was opened
int unreadCount(List<NotifEvent> events, int seenMs) => events.where((e) => e.time > seenMs).length;

/// js pbBellDot: the small dot on the bell (the red count wins, so no dot while the count shows)
bool bellDot(int unread, String pushState, bool unseenLog) {
  if (unread > 0) return false;
  return pushState == 'off' || pushState == 'blocked' || unseenLog;
}

/// js _timeAgo
String timeAgo(int ms, int nowMs, Tr t) {
  if (ms == 0) return '';
  final s = jsRound((nowMs - ms) / 1000).toInt().clamp(1, 1 << 40);
  if (s < 60) return t('justNow');
  if (s < 3600) return '${jsRound(s / 60).toInt()} ${t('minAgo')}';
  if (s < 86400) return '${jsRound(s / 3600).toInt()} ${t('hAgo')}';
  return '${jsRound(s / 86400).toInt()} ${t('dAgo')}';
}

/// What waits for me, for the tab badges (js updateNotifications)
class TabBadges {
  const TabBadges(this.toAnswer, this.toPay);
  final int toAnswer;
  final int toPay;
  int get games => toAnswer + toPay;
}

TabBadges tabBadges(String me, List<PollDoc> polls, List<SessionDoc> sessions, String today) {
  final toAnswer = polls.where((p) => (p.status == 'draft' || p.status == 'open') && !isPollArchived(p, today) && !NormPoll.of(p).responses.containsKey(me)).length;
  var toPay = 0;
  for (final s in sessions) {
    toPay += openTransfers(s.raw).where((tr) => tr.from == me).length;
  }
  return TabBadges(toAnswer, toPay);
}

/// "9+" above 9
String badgeText(int n) => n > 9 ? '9+' : '$n';
