/// Pure logic behind Home and the Games list (js/home.js, js/games.js): session phase and step, next game,
/// moments, spending by month, payments summary, slide helper.
library;

import '../../../core/core.dart';
import '../_contracts.dart';
import 'notifications.dart';
import 'poll_util.dart';
import 'stat_match.dart';

/// js LS_ACTIVE_MS: a live board is active while its heartbeat is younger than this
const int lsActiveMs = 90000;

/// js liveBoardActive
bool liveBoardActive(LiveBoardDoc g, int nowMs) {
  if (g.a.isEmpty || g.b.isEmpty) return false;
  if (g.phase == 'setup') return false;
  final hb = g.hbAtMs ?? asIntOrNull(g.raw['hb']) ?? asIntOrNull(g.raw['updatedAt']) ?? 0;
  return hb > 0 && nowMs - hb < lsActiveMs;
}

/// js sessionStep: 0 plan (vote) · 1 play · 2 pay · 3 done
int sessionStep(SessionDoc s, {int roundTo = 1000}) {
  if (s.status == 'completed') return 3;
  if (!s.calculated) return 1;
  return openTransfers(s.raw, roundTo: roundTo).isNotEmpty ? 2 : 3;
}

/// What I still owe for a session (open transfers I pay) (js myOweOn)
double myOweOn(SessionDoc s, String me, {int roundTo = 1000}) =>
    openTransfers(s.raw, roundTo: roundTo).where((tr) => tr.from == me).fold<double>(0, (a, tr) => a + tr.amount);

class SesWindow {
  const SesWindow(this.start, this.end, this.timed);
  final int start;
  final int end;
  final bool timed;
}

/// js _sesWindow: when a session starts / ends (ms). No time set: the whole day.
SesWindow? sesWindow(SessionDoc s) {
  if (s.date.isEmpty) return null;
  final d = s.date.split('-').map((x) => int.tryParse(x) ?? 0).toList();
  if (d.length < 3) return null;
  final has = s.time.isNotEmpty;
  final tm = s.time.split(':').map((x) => int.tryParse(x) ?? 0).toList();
  final start = DateTime.utc(d[0], d[1], d[2], has ? (tm.isNotEmpty ? tm[0] : 0) : 0, has && tm.length > 1 ? tm[1] : 0).millisecondsSinceEpoch - bkkMs;
  final dur = s.raw['duration'] is num && (s.raw['duration'] as num) != 0 ? (s.raw['duration'] as num).toDouble() : 2.0;
  return SesWindow(start, has ? start + (dur * 3600e3).round() : start + 86400000, has);
}

/// js _sesPhase: live | soon | over. [liveSids] = sessions that have an active live board.
String sesPhase(SessionDoc s, int nowMs, Set<String> liveSids) {
  if (s.status == 'cancelled' || s.status == 'completed') return 'over';
  final w = sesWindow(s);
  if (w == null) return 'over';
  if (liveSids.contains(s.id)) return 'live';
  if (!w.timed) return nowMs < w.end ? 'soon' : 'over';
  return nowMs < w.start ? 'soon' : (nowMs < w.end ? 'live' : 'over');
}

/// The soonest thing I can act on (js _homeNextGame item)
class NextGame {
  const NextGame.poll(this.poll, this.date, this.time, this.court)
      : kind = 'poll',
        session = null,
        phase = '',
        window = null;
  const NextGame.session(this.session, this.date, this.time, this.court, this.phase, this.window)
      : kind = 'session',
        poll = null;
  final String kind;
  final PollDoc? poll;
  final SessionDoc? session;
  final String date;
  final String time;
  final String court;
  final String phase;
  final SesWindow? window;
  String get id => kind == 'poll' ? poll!.id : session!.id;
  bool get live => phase == 'live';

  /// Changes when the card must be rebuilt (js _homeNextKey)
  String get key => '$kind$id$phase';
}

/// js _homeNextGame
NextGame? homeNextGame(List<PollDoc> polls, List<SessionDoc> sessions, int nowMs, Set<String> liveSids) {
  final today = todayIsoBkk(nowMs);
  final list = <NextGame>[];
  for (final p in polls) {
    final np = NormPoll.of(p);
    if (np.date.isEmpty || np.date.compareTo(today) < 0 || !pollVotingOpen(p, nowMs)) continue;
    list.add(NextGame.poll(p, np.date, np.time, np.courtName));
  }
  for (final s in sessions) {
    if (s.date.isEmpty) continue;
    final ph = sesPhase(s, nowMs, liveSids);
    if (ph == 'over') continue;
    list.add(NextGame.session(s, s.date, s.time, s.courtName, ph, sesWindow(s)));
  }
  if (list.isEmpty) return null;
  final sorted = stableSorted<NextGame>(list, (a, b) {
    final la = a.phase == 'live' ? 0 : 1, lb = b.phase == 'live' ? 0 : 1;
    return la != lb ? la - lb : localeCompare(a.date + a.time, b.date + b.time);
  });
  return sorted.first;
}

/// A card of the Games tab (js gameItems)
class GameItem {
  const GameItem.poll(this.poll, this.step, this.date, this.time, this.court)
      : kind = 'poll',
        session = null;
  const GameItem.session(this.session, this.step, this.date, this.time, this.court)
      : kind = 'session',
        poll = null;
  final String kind;
  final PollDoc? poll;
  final SessionDoc? session;
  final int step;
  final String date;
  final String time;
  final String court;
  String get id => kind == 'poll' ? poll!.id : session!.id;
  bool get upcoming => step <= 1;
}

/// js gameItems
List<GameItem> gameItems(List<PollDoc> polls, List<SessionDoc> sessions, int nowMs, {int roundTo = 1000}) {
  final today = todayIsoBkk(nowMs);
  final items = <GameItem>[];
  for (final p in polls) {
    if (p.status != 'draft' && p.status != 'open') continue;
    final np = NormPoll.of(p);
    if (np.date.isEmpty) continue;
    final open = pollVotingOpen(p, nowMs) || np.date.compareTo(today) >= 0;
    if (!open || isPollArchived(p, today)) continue;
    items.add(GameItem.poll(p, 0, np.date, np.time, np.courtName));
  }
  for (final s in sessions) {
    if (s.status == 'cancelled' || s.date.isEmpty) continue;
    items.add(GameItem.session(s, sessionStep(s, roundTo: roundTo), s.date, s.time, s.courtName));
  }
  return items;
}

/// js renderGames: upcoming | past | all
List<GameItem> gamesShown(List<GameItem> all, String filter) {
  int asc(GameItem a, GameItem b) => localeCompare(a.date + a.time, b.date + b.time);
  final up = stableSorted(all.where((x) => x.upcoming), asc);
  final past = stableSorted(all.where((x) => !x.upcoming), (a, b) => asc(b, a));
  return filter == 'upcoming' ? up : (filter == 'past' ? past : [...up, ...past]);
}

/// js myPaymentSummary: what I owe and what is owed to me, per person
class PayGroup {
  PayGroup(this.uid);
  final String uid;
  double total = 0;
  int count = 0;
}

class PaySummary {
  final Map<String, PayGroup> owe = {};
  final Map<String, PayGroup> owed = {};
  double oweTotal = 0;
  double owedTotal = 0;

  /// js _groupsSorted: biggest first
  static List<PayGroup> sorted(Map<String, PayGroup> m) => stableSorted(m.values, (a, b) => signOf(b.total - a.total));
  int get oweCount => owe.values.fold(0, (a, g) => a + g.count);
  int get owedCount => owed.values.fold(0, (a, g) => a + g.count);
}

PaySummary myPaymentSummary(String me, List<SessionDoc> sessions, {int roundTo = 1000}) {
  final out = PaySummary();
  for (final s in sessions) {
    for (final tr in openTransfers(s.raw, roundTo: roundTo)) {
      final isOwe = tr.from == me;
      if (!isOwe && tr.to != me) continue;
      final other = isOwe ? tr.to : tr.from;
      final g = (isOwe ? out.owe : out.owed).putIfAbsent(other, () => PayGroup(other));
      g.total += tr.amount;
      g.count++;
      if (isOwe) {
        out.oweTotal += tr.amount;
      } else {
        out.owedTotal += tr.amount;
      }
    }
  }
  return out;
}

/// js _sumSessions for the Home spending card: grand total and my share of one month
class SpendSum {
  double grand = 0;
  double mine = 0;
}

/// Spending per month of the current year, January up to the current month (js _homeSpendCard)
List<SpendSum> spendByMonth(List<SessionDoc> sessions, String me, int year, int upToMonth0, {int roundTo = 1000}) {
  final sums = List.generate(upToMonth0 + 1, (_) => SpendSum());
  for (final s in sessions) {
    final d = s.date.length >= 7 ? DateTime.tryParse('${s.date}T00:00:00') : null;
    if (d == null || d.year != year || d.month - 1 > upToMonth0) continue;
    final L = computeLedger(s.raw, roundTo: roundTo);
    final sum = sums[d.month - 1];
    sum.grand += L.totals.grand;
    final sh = L.shares[me];
    if (sh != null) sum.mine += sh.total;
  }
  return sums;
}

/// js _moments: the latest events of the last 7 days, newest first (max 10)
class Moment {
  const Moment(this.id, this.at, this.kind, this.icon, this.text);
  final String id;
  final int at;
  final String kind;
  final String icon;
  final String text;
}

List<Moment> homeMoments({
  required int nowMs,
  required List<StatMatch> matches,
  required List<SessionDoc> sessions,
  required List<PollDoc> polls,
  required String Function(String) nameOf,
  required Tr t,
  int roundTo = 1000,
}) {
  final ev = <Moment>[];
  final cutoff = nowMs - 7 * 86400000;
  String names(List<String> u) => u.map(nameOf).join(' & ');
  for (final m in matches) {
    final at = m.createdAt;
    if (at == 0 || at < cutoff || !m.valid) continue;
    final w = m.winner;
    if (w == null) continue;
    final win = w == 'A' ? m.teamA : m.teamB, lose = w == 'A' ? m.teamB : m.teamA;
    final score = [
      for (final g in m.games)
        if (g.a != null || g.b != null) w == 'A' ? '${g.a ?? 0}–${g.b ?? 0}' : '${g.b ?? 0}–${g.a ?? 0}',
    ].join(', ');
    ev.add(Moment('m${m.id}', at, 'game', 'scoreboard', t('momGame', {'w': names(win), 'l': names(lose), 'score': score})));
  }
  for (final s in sessions) {
    final billAt = flexMillis(s.raw['billAt']) ?? 0;
    if (billAt != 0 && billAt >= cutoff && s.calculated) {
      ev.add(Moment('b${s.id}', billAt, 'bill', 'bill', t('momBill', {'court': s.courtName})));
    }
    final st = s.settled, sat = asMap(s.raw['settledAt']);
    Ledger? L;
    for (final k in st.keys) {
      final ms = flexMillis(sat[k]) ?? 0;
      if (st[k] != true || ms == 0 || ms < cutoff) continue;
      final parts = k.split('__');
      L ??= computeLedger(s.raw, roundTo: roundTo);
      final tr = L.transfers.where((x) => x.key == k).firstOrNull;
      ev.add(Moment('p${s.id}$k', ms, 'pay', 'wallet',
          t('momPay', {'from': nameOf(parts[0]), 'to': nameOf(parts.length > 1 ? parts[1] : ''), 'amount': tr != null ? fmtShortNum(tr.amount) : ''})));
    }
  }
  for (final p in polls) {
    final np = NormPoll.of(p);
    final date = np.date.isNotEmpty ? fmtDateIso(np.date) : '';
    final made = p.createdAtMs ?? 0;
    if (made != 0 && made >= cutoff) ev.add(Moment('c${p.id}', made, 'poll', 'vote', t('momPoll', {'name': nameOf(p.createdBy), 'date': date})));
    for (final e in p.voteLog.entries) {
      final x = e.value;
      if (x is Map && x['a'] == 0) {
        final at = asIntOrNull(x['at']) ?? 0;
        if (at != 0 && at >= cutoff) ev.add(Moment('v${p.id}${e.key}$at', at, 'join', 'check', t('momJoin', {'name': nameOf(e.key), 'date': date})));
      }
    }
  }
  return stableSorted<Moment>(ev, (a, b) => b.at - a.at).take(10).toList();
}

/// js _agoText
String agoText(int ms, int nowMs, Tr t) {
  final m = (nowMs - ms) ~/ 60000;
  if (m < 1) return t('momNow');
  if (m < 60) return t('momMin', {'n': m});
  if (m < 1440) return t('momHour', {'n': m ~/ 60});
  return t('momDay', {'n': m ~/ 1440});
}

/// js _elapsedText
String elapsedText(int ms, Tr t) {
  final m = (ms < 0 ? 0 : ms) ~/ 60000;
  return m < 60 ? '$m ${t('minShort')}' : '${m ~/ 60}${t('hShort')} ${(m % 60).toString().padLeft(2, '0')}';
}

/// js _homeNextSlide: which card shows and how far to scroll to reach the next one; loops back to the first.
/// [lefts] = each card's left edge relative to the strip.
({int from, int to, double delta})? homeNextSlide(List<double> lefts, bool atEnd) {
  if (lefts.length < 2) return null;
  var cur = 0;
  for (var i = 0; i < lefts.length; i++) {
    if (lefts[i].abs() < lefts[cur].abs()) cur = i;
  }
  final nxt = atEnd ? 0 : (cur + 1) % lefts.length;
  return (from: cur, to: nxt, delta: lefts[nxt]);
}
