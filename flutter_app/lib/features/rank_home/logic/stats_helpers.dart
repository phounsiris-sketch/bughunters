/// Port of the logic part of js/stats.js 229-742 and 1028-1066: rank slices, head to head, tips, badges, progress buckets.
library;

import '../../../core/core.dart';
import 'matches_all.dart';
import 'stat_match.dart';
import 'stats_core.dart';

/// js RANK_FULL_MAX
const int rankFullMax = 10;

/// One item of a sliced ranking: a row index, or a gap of [gap] hidden rows
class RankSlice {
  const RankSlice.row(this.i) : gap = 0;
  const RankSlice.gap(this.gap) : i = -1;
  final int i;
  final int gap;
  bool get isGap => i < 0;
  @override
  bool operator ==(Object other) => other is RankSlice && other.i == i && other.gap == gap;
  @override
  int get hashCode => Object.hash(i, gap);
  @override
  String toString() => isGap ? 'gap($gap)' : 'row($i)';
}

/// js rankSliceIdx: everything when n <= 10, else the top 3 and the last 3; my row in the hidden middle stays visible
List<RankSlice> rankSliceIdx(int n, int meIdx) {
  final out = <RankSlice>[];
  if (n <= rankFullMax) {
    for (var i = 0; i < n; i++) {
      out.add(RankSlice.row(i));
    }
    return out;
  }
  for (var i = 0; i < 3; i++) {
    out.add(RankSlice.row(i));
  }
  final mid = meIdx >= 3 && meIdx < n - 3 ? meIdx : -1;
  final before = (mid >= 0 ? mid : n - 3) - 3;
  if (before > 0) out.add(RankSlice.gap(before));
  if (mid >= 0) {
    out.add(RankSlice.row(mid));
    final after = n - 3 - mid - 1;
    if (after > 0) out.add(RankSlice.gap(after));
  }
  for (var i = n - 3; i < n; i++) {
    out.add(RankSlice.row(i));
  }
  return out;
}

/// js _trend / _rankTrend: rating change since [start] (null start = no marker). Returns null when there is no start.
int? trendDelta(double now, double? start) => start == null ? null : jsRound(now - start).toInt();

// ---------------------------------------------------------------------------------------- head to head

const int h2hMin = 2;
const int h2hTop = 3;

class H2hRow {
  H2hRow(this.k);
  final String k;
  int n = 0;
  int w = 0;
  int l = 0;
  int pts = 0;
  double get rate => w / n;
}

class H2hResult {
  const H2hResult(this.n, this.partners, this.toughest, this.easiest, this.singles);
  final int n;
  final List<H2hRow> partners;
  final List<H2hRow> toughest;
  final List<H2hRow> easiest;
  final List<H2hRow> singles;
}

/// js h2hAggregate: partners, toughest and easiest opposing pairs, singles opponents for [uid] in [period] (month | 30d | 1y | all)
H2hResult h2hAggregate(StatsEngine e, String uid, String period) {
  final partners = <String, H2hRow>{}, vs = <String, H2hRow>{}, singles = <String, H2hRow>{};
  final games = e.myGames(uid, maPeriodFrom(period, e.today));
  void add(Map<String, H2hRow> map, String k, MyGame x) {
    final g = map.putIfAbsent(k, () => H2hRow(k));
    g.n++;
    if (x.won) {
      g.w++;
    } else {
      g.l++;
    }
    g.pts += x.pts;
  }

  for (final x in games) {
    if (x.mine.length == 2 && x.them.length == 2) {
      add(vs, pairKey(x.them), x);
      add(partners, x.mine.firstWhere((u) => u != uid, orElse: () => ''), x);
    } else if (x.mine.length == 1 && x.them.length == 1) {
      add(singles, x.them[0], x);
    }
  }
  bool enough(H2hRow g) => g.n >= h2hMin;
  int best(H2hRow a, H2hRow b) {
    final r = signOf(b.rate - a.rate);
    if (r != 0) return r;
    return b.n != a.n ? b.n - a.n : b.pts - a.pts;
  }

  return H2hResult(
    games.length,
    stableSorted(partners.values.where(enough), best),
    stableSorted(vs.values.where((g) => enough(g) && g.w * 2 < g.n), (a, b) {
      final r = signOf(a.rate - b.rate);
      if (r != 0) return r;
      if (b.l != a.l) return b.l - a.l;
      return b.n != a.n ? b.n - a.n : a.pts - b.pts;
    }),
    stableSorted(vs.values.where((g) => enough(g) && g.w * 2 > g.n), best),
    stableSorted(singles.values, (a, b) {
      if (b.n != a.n) return b.n - a.n;
      final r = signOf(b.rate - a.rate);
      return r != 0 ? r : b.pts - a.pts;
    }),
  );
}

/// What an h2h row opens in All matches (js h2hGoParams)
({String partner, String oppPair, String opp, String type}) h2hGoParams(String kind, String key) => (
      partner: kind == 'partner' ? key : '',
      oppPair: kind == 'pair' ? key : '',
      opp: kind == 'single' ? key : '',
      type: kind == 'single' ? 'singles' : 'all',
    );

// ---------------------------------------------------------------------------------------- best score

class BestScore {
  const BestScore(this.match, this.winnerIsA, this.margin);
  final StatMatch match;
  final bool winnerIsA;
  final int margin;
}

/// js _highlightsHtml (the data part): the biggest win margin of the period
BestScore? bestScoreOf(StatsEngine e, String scope) {
  final byId = {for (final m in e.matches) m.id: m};
  final f = e.from(scope);
  ({StatMatch m, String w, int margin})? bs;
  for (final x in e.elo.h2h) {
    final m = byId[x.matchId];
    if (m == null) continue;
    if (f.isNotEmpty && m.date.compareTo(f) < 0) continue;
    final g0 = m.games.isNotEmpty ? m.games.first : const MatchGame(null, null);
    final margin = ((g0.a ?? 0) - (g0.b ?? 0)).abs();
    if (bs == null || margin > bs.margin || (margin == bs.margin && m.date.compareTo(bs.m.date) > 0)) {
      bs = (m: m, w: x.winner, margin: margin);
    }
  }
  return bs == null ? null : BestScore(bs.m, bs.w == 'A', bs.margin);
}

// ---------------------------------------------------------------------------------------- tips

const Map<String, int> tipCount = {'best': 4, 'worst': 4, 'both': 3, 'rival': 4, 'easy': 3, 'close': 3, 'blowout': 3, 'rest': 3, 'streak': 3, 'great': 3, 'few': 2, 'mix': 3, 'gen': 8};
const int tipMax = 4;
const int insightMinGames = 2;

/// js _tipSeed
int tipSeed(String uid, List<MyGame> games) {
  final last = games.isNotEmpty ? games.last.m : null;
  final str = '$uid|${games.length}|${last != null ? (last.id.isNotEmpty ? last.id : last.date) : ''}';
  var h = 0;
  for (final c in str.codeUnits) {
    h = (h * 31 + c) & 0xFFFFFFFF;
  }
  return h;
}

/// A tip to show: translate `tip_<kind>_<index>` and put [uid]'s name in {name}
class TipLine {
  const TipLine(this.key, this.uid);
  final String key;
  final String? uid;
  @override
  String toString() => '$key|${uid ?? ''}';
}

class _Cand {
  _Cand(this.kind, this.p, this.uid, this.group, this.text);
  final String kind;
  final int p;
  final String? uid;
  final String group;
  final TipLine text;
}

class RivalRow {
  RivalRow(this.uid);
  final String uid;
  int n = 0;
  int w = 0;
  double get rate => w / n;
}

class PairInsights {
  const PairInsights(this.best, this.worst, this.tips);
  final PartnerRow? best;
  final PartnerRow? worst;
  final List<TipLine> tips;
}

/// js _pairInsightsHtml (the data part). [games] = my decided games of the scope.
PairInsights? pairInsights(StatsEngine e, String uid, List<MyGame> games, String scope) {
  if (games.isEmpty) return null;
  final rival = <String, RivalRow>{};
  for (final g in games) {
    for (final u in g.them) {
      final x = rival.putIfAbsent(u, () => RivalRow(u));
      x.n++;
      if (g.won) x.w++;
    }
  }
  final list = rival.values.where((x) => x.n >= insightMinGames).toList();
  final best = e.bestPartnerOf(uid, scope), worst = e.worstPartnerOf(uid, scope);
  RivalRow? hard = stableSorted(list, (a, b) {
    final r = signOf(a.rate - b.rate);
    return r != 0 ? r : b.n - a.n;
  }).firstOrNull;
  if (hard != null && hard.rate >= 0.5) hard = null;
  return PairInsights(best, worst, _pairTips(uid, games, best, worst, hard, list));
}

List<TipLine> _pairTips(String uid, List<MyGame> games, PartnerRow? best, PartnerRow? worst, RivalRow? hard, List<RivalRow> rivals) {
  final seed = tipSeed(uid, games);
  final cands = <_Cand>[];
  var salt = 0;
  void add(String kind, int p, [String? person, String? group]) {
    salt++;
    final i = (seed + salt * 7) % tipCount[kind]!;
    cands.add(_Cand(kind, p, person, group ?? kind, TipLine('tip_${kind}_${i + 1}', person)));
  }

  final w = games.where((x) => x.won).length;
  final avg = games.fold<int>(0, (s, x) => s + x.pts) / games.length;
  var lossRun = 0;
  for (var i = games.length - 1; i >= 0 && !games[i].won; i--) {
    lossRun++;
  }
  var winRun = 0;
  for (var j = games.length - 1; j >= 0 && games[j].won; j--) {
    winRun++;
  }
  if (worst != null && hard != null && worst.uid == hard.uid) {
    add('both', 1, worst.uid);
  } else {
    if (worst != null) add('worst', 1, worst.uid);
    if (hard != null) add('rival', 2, hard.uid);
  }
  if (best != null && best.rate >= 0.5) add('best', 3, best.uid);
  final easy = stableSorted(rivals.where((x) => x.n >= 3 && x.rate >= 0.75), (a, b) {
    final r = signOf(b.rate - a.rate);
    return r != 0 ? r : b.n - a.n;
  }).firstOrNull;
  if (easy != null) add('easy', 5, easy.uid);
  if (lossRun >= 2) {
    add('rest', 1);
  } else if (winRun >= 3) {
    add('streak', 4);
  }
  if (games.length >= 3 && avg <= -5) {
    add('blowout', 3);
  } else if (games.length >= 3 && avg < 0) {
    add('close', 4);
  }
  if (games.length >= 5 && w / games.length >= 0.7) add('great', 4);
  if (best == null) add(games.length < 3 ? 'few' : 'mix', 5);

  final out = <TipLine>[];
  final usedKind = <String>{}, usedUid = <String>{}, usedText = <String>{};
  for (final c in stableSorted(cands, (a, b) => a.p - b.p)) {
    final txt = c.text.toString();
    if (out.length >= tipMax || usedKind.contains(c.group) || (c.uid != null && usedUid.contains(c.uid)) || usedText.contains(txt)) continue;
    usedKind.add(c.group);
    usedUid.add(c.uid ?? '');
    usedText.add(txt);
    out.add(c.text);
  }
  var g = 0;
  while (out.length < 3 && g < tipCount['gen']!) {
    final tx = TipLine('tip_gen_${((seed + out.length * 3 + g) % tipCount['gen']!) + 1}', null);
    g++;
    if (!usedText.contains(tx.toString())) {
      usedText.add(tx.toString());
      out.add(tx);
    }
  }
  return out;
}

// ---------------------------------------------------------------------------------------- badges

class BadgeDef {
  const BadgeDef(this.key, this.icon, this.need, {this.best = false});
  final String key;
  final String icon;
  final int need;
  final bool best;
}

const List<BadgeDef> badgeDefs = [
  BadgeDef('first', 'shuttle', 1),
  BadgeDef('m50', 'medal', 50),
  BadgeDef('m100', 'crown', 100),
  BadgeDef('streak5', 'chart', 5, best: true),
  BadgeDef('streak10', 'ranking', 10, best: true),
  BadgeDef('courts5', 'court', 5),
  BadgeDef('min1000', 'clock', 1000),
  BadgeDef('scorer', 'scoreboard', 50),
];

class BadgeState {
  const BadgeState(this.key, this.icon, this.earned, this.value, this.need, this.best);
  final String key;
  final String icon;
  final bool earned;
  final int value;
  final int need;
  final bool best;

  /// js badgeProgText: a tick when earned, "best N" for streaks (caller translates), "62/100" for counts
  int get percent => earned ? 100 : (jsRound(value / need * 100).toInt()).clamp(0, 100);
}

/// js badgesFor
List<BadgeState> badgesFor(StatsEngine e, String uid, List<SessionDoc> sessions) {
  final p = e.elo.players[uid];
  final courts = <String>{for (final s in sessions) if (s.players.contains(uid) && s.courtId.isNotEmpty) s.courtId};
  final counted = e.matches.where((m) => m.createdBy == uid).length;
  int val(String key) {
    switch (key) {
      case 'first':
      case 'm50':
      case 'm100':
        return p?.played ?? 0;
      case 'streak5':
      case 'streak10':
        return p?.maxStreak ?? 0;
      case 'courts5':
        return courts.length;
      case 'min1000':
        return p?.minutes ?? 0;
      default:
        return counted;
    }
  }

  return [
    for (final b in badgeDefs)
      () {
        final v = val(b.key);
        return BadgeState(b.key, b.icon, v >= b.need, v < b.need ? v : b.need, b.need, b.best);
      }(),
  ];
}

// ---------------------------------------------------------------------------------------- progress

/// js _weekKey: the Monday of the week of an ISO date
String weekKey(String iso) {
  final d = DateTime.utc(int.parse(iso.substring(0, 4)), int.parse(iso.substring(5, 7)), int.parse(iso.substring(8, 10)));
  return isoOf(d.subtract(Duration(days: d.weekday - 1)));
}

class ProgressBucket {
  ProgressBucket(this.key);
  final String key;
  int n = 0, w = 0, l = 0, min = 0;
  double rating = 0;
  double prev = 0;
}

/// The progress sheet breakdown: by week for scope "month", else by month; rating after each bucket
List<ProgressBucket> progressBuckets(StatsEngine e, String uid, String scope) {
  final f = e.from(scope);
  final all = [for (final m in e.matches) if (m.has(uid) && (f.isEmpty || m.date.compareTo(f) >= 0)) m];
  final games = e.myGames(uid, f);
  final byWeek = scope == 'month';
  String kf(String date) => byWeek ? weekKey(date) : (date.length >= 7 ? date.substring(0, 7) : date);
  final buckets = <String, ProgressBucket>{};
  for (final m in all) {
    final b = buckets.putIfAbsent(kf(m.date), () => ProgressBucket(kf(m.date)));
    b.n++;
    b.min += m.minutes;
  }
  for (final x in games) {
    final b = buckets[kf(x.m.date)]!;
    if (x.won) {
      b.w++;
    } else {
      b.l++;
    }
  }
  final hist = e.elo.players[uid]?.history ?? const <RatingPoint>[];
  var startR = ratingStart;
  for (final h in hist) {
    if (h.at.compareTo(f) < 0) startR = h.r;
  }
  final inP = [for (final h in hist) if (h.at.compareTo(f) >= 0) h];
  var r = startR;
  final keys = buckets.keys.toList()..sort();
  final out = <ProgressBucket>[];
  for (final k in keys) {
    final b = buckets[k]!;
    b.prev = r;
    for (final h in inP) {
      if (kf(h.at) == k) r = h.r;
    }
    b.rating = r;
    out.add(b);
  }
  return out;
}
