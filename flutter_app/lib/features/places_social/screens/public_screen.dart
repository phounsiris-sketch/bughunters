import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../_contracts.dart';
import '../logic/dates.dart';
import '../logic/geo.dart';
import '../logic/public_rules.dart';
import '../providers.dart';
import '../services/location.dart';
import '../widgets/calendar_strip.dart';
import '../widgets/court_ui.dart';
import '../widgets/person_menu.dart';
import '../widgets/ps_ui.dart';
import 'buddies_tab.dart';
import 'directory_tab.dart';
import 'market_tab.dart';

const List<String> publicTabs = ['games', 'buddies', 'market', 'groups', 'courts', 'restaurants'];
const Map<String, String> _tabLabel = {
  'games': 'openGames',
  'buddies': 'playBuddies',
  'market': 'market',
  'groups': 'publicGroups',
  'courts': 'courtDirectory',
  'restaurants': 'tabRestaurants',
};

/// Where I am, asked once for "nearest first" and distances (the web asks on the Public tab too)
final hereProvider = FutureProvider<LatLngPoint?>((ref) => locateMe());

/// Public zone (js public.js): open games with a calendar, play buddies, gear market, public groups, court directory
/// map, restaurants map. Route /public?tab=...
class PublicScreen extends ConsumerStatefulWidget {
  const PublicScreen({super.key, this.initialTab = 'games'});
  final String initialTab;
  @override
  ConsumerState<PublicScreen> createState() => _PublicScreenState();
}

class _PublicScreenState extends ConsumerState<PublicScreen> {
  late String tab = publicTabs.contains(widget.initialTab) ? widget.initialTab : 'games';

  @override
  void didUpdateWidget(PublicScreen old) {
    super.didUpdateWidget(old);
    if (publicTabs.contains(widget.initialTab) && widget.initialTab != old.initialTab && widget.initialTab != tab) tab = widget.initialTab;
  }

  /// js page-public head: the pink banner, the Community title and the scrolling tab strip. Every tab puts it first in its
  /// own list so the whole page scrolls together.
  Widget _head() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PsBanner(t('publicBanner')),
        PsTitle(t('navCommunity'), icon: 'globe'),
        PsTabStrip<String>(tabs: {for (final k in publicTabs) k: t(_tabLabel[k]!)}, value: tab, onChanged: (v) => setState(() => tab = v)),
      ]);

  @override
  Widget build(BuildContext context) {
    final head = _head();
    return switch (tab) {
      'buddies' => BuddiesTab(header: head),
      'market' => MarketTab(header: head),
      'groups' => _GroupsTab(header: head),
      'courts' => DirectoryTab(kind: DirectoryKind.court, header: head),
      'restaurants' => DirectoryTab(kind: DirectoryKind.restaurant, header: head),
      _ => _GamesTab(header: head),
    };
  }
}

/// Page padding of the web `.page`
const EdgeInsets kPagePad = EdgeInsets.fromLTRB(Gs.s4, Gs.s3, Gs.s4, 110);

/// The province filter on top of games, buddies, groups and market (js _cityFilterHtml)
class CityFilter extends ConsumerWidget {
  const CityFilter({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final city = ref.watch(publicCityProvider);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gs.s2),
      child: PsSelect<String>(
        pill: true,
        value: city,
        items: {'all': t('allCities'), for (final c in City.all) c: t(City.i18nKey(c))},
        onChanged: (v) => ref.read(publicCityProvider.notifier).set(v),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------- open games

class _GamesTab extends ConsumerStatefulWidget {
  const _GamesTab({this.header});
  final Widget? header;
  @override
  ConsumerState<_GamesTab> createState() => _GamesTabState();
}

class _GamesTabState extends ConsumerState<_GamesTab> {
  CalState cal = const CalState();

  @override
  Widget build(BuildContext context) {
    final today = todayIso();
    final c = cal.init(today);
    final me = ref.watch(currentUidProvider) ?? '';
    final meDoc = ref.watch(myUserDocProvider);
    final users = ref.watch(usersByIdProvider);
    final async = ref.watch(openGamesProvider);
    final city = ref.watch(publicCityProvider);
    final now = nowMs();
    final all = async.value ?? const <OpenGameDoc>[];
    // js _keepGame: the host's phone removes a game nobody confirmed 24 h after posting
    for (final g in all) {
      if (g.hostId == me && gameExpired(g, now)) {
        ref.read(reposProvider).openGames.remove(g.id).then((_) {
          if (context.mounted) showToast(context, t('gameExpiredToast', {'game': g.title.isEmpty ? g.courtName : g.title}));
        }).catchError((_) {});
      }
    }
    final games = visibleGames(all, city: city, me: me, nowMs: now, isBlocked: (u) => isBlockedPair(meDoc, u, users[u]));
    final shown = c.sel.isEmpty ? games : games.where((g) => g.date == c.sel).toList();
    return ListView(padding: kPagePad, children: [
      ?widget.header,
      const CityFilter(),
      CalendarStrip(
        month: c.month,
        anchor: c.anchor,
        expanded: c.exp,
        counts: gameCountsByDate(games),
        selected: c.sel,
        onPick: (d) => setState(() => cal = c.pick(d)),
        onNav: (d) => setState(() => cal = c.nav(d, today)),
        onToggle: () => setState(() => cal = c.toggle(today)),
      ),
      if (c.sel.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(fmtDate(c.sel), style: GsText.body.copyWith(fontWeight: FontWeight.w700, color: AppTokens.of(context).text)),
            GsPressable(
              onTap: () => setState(() => cal = c.pick(c.sel)),
              child: Padding(padding: const EdgeInsets.all(4), child: Text(t('clear'), style: GsText.btnSm.copyWith(color: AppTokens.of(context).accentText(Theme.of(context).brightness)))),
            ),
          ]),
        ),
      if (async.isLoading && all.isEmpty) const PsSpinner(),
      if (async.hasError) EmptyBox(errorText(async.error!), icon: 'warning'),
      if (!async.isLoading && shown.isEmpty)
        EmptyBox(t('noOpenGames'), icon: 'globe', action: GsButton(label: '+ ${t('newPublicGame')}', onPressed: () => context.push('/game-create'))),
      for (final g in shown) OpenGameCard(g),
    ]);
  }
}

/// js gameCardHtml
class OpenGameCard extends ConsumerWidget {
  const OpenGameCard(this.g, {super.key});
  final OpenGameDoc g;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUidProvider) ?? '';
    final here = ref.watch(hereProvider).value;
    final courts = ref.watch(courtsProvider).value ?? const <CourtDoc>[];
    CourtDoc? court;
    for (final x in courts) {
      if (x.id == g.courtId) court = x;
    }
    final inGame = g.players.contains(me), onWait = g.waitlist.contains(me), host = g.hostId == me;
    final left = (g.slots - g.players.length).clamp(0, 99);
    final closes = g.closesAtMs;
    final closed = closes != null && nowMs() >= closes;
    final tk = AppTokens.of(context);
    final dist = here != null && court != null && hasPin(court.lat, court.lng) ? fmtKm(distanceKm(here, LatLngPoint(court.lat!, court.lng!))) : '';
    final lv = g.levelMin != null || g.levelMax != null
        ? '${(g.levelMin ?? Level.bg).short}${g.levelMax != null && g.levelMax != g.levelMin ? '–${g.levelMax!.short}' : ''}'
        : '';
    final status = inGame
        ? GsPill(t('youreIn'), tone: GsPillTone.green)
        : left > 0
            ? GsPill(t('slotsLeft', {'n': left}), tone: GsPillTone.blue)
            : GsPill('${t('gameFull')}${g.waitlist.isNotEmpty ? ' · ${t('waitlistN', {'n': g.waitlist.length})}' : ''}', tone: GsPillTone.orange);
    final wd = g.date.length >= 10 ? weekdayShort(jsWeekdayOf(g.date)) : '';
    final facts = GsText.small.copyWith(fontSize: 13, color: tk.textSecondary);
    return GsCard(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (g.photo != null) Padding(padding: const EdgeInsets.only(right: 10), child: GsImage(g.photo, size: 56)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$wd ${fmtDate(g.date)} · ${g.time}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700).copyWith(color: tk.text)),
              const SizedBox(height: 6),
              Row(children: [
                GsIcon('court', size: 13, color: tk.textSecondary),
                const SizedBox(width: 4),
                Expanded(child: Text('${g.courtName.isNotEmpty ? g.courtName : court?.name ?? ''}${dist.isEmpty ? '' : ' · $dist'}', style: facts)),
              ]),
              const SizedBox(height: 2),
              Text('${fmtMoneyIn(g.price, g.currency)} ${t('each')}${lv.isEmpty ? '' : ' · ${t('levelShort')} $lv'}', style: facts.copyWith(fontWeight: FontWeight.w600)),
            ]),
          ),
          const SizedBox(width: 10),
          status,
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          PsTag(t('gameType_${g.gameType.wire}')),
          PsTag(t('mode_${g.mode.wire}'), accent: g.mode.wire == 'competition'),
          if (g.dinner) PsTag(t('dinnerAfterTag'), icon: 'dinner'),
          if (g.seriesId != null) PsTag(t('repeatWeekly'), icon: 'history'),
        ]),
        if (g.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(g.note, style: GsText.small.copyWith(fontSize: 13, color: tk.text))),
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          PersonLine(g.hostId, size: 22, suffix: t('hostWord')),
          for (final p in g.players.where((u) => u != g.hostId).take(4)) PersonLine(p, size: 22),
          if (left > 0)
            Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < (left > 6 ? 6 : left); i++)
                Container(width: 26, height: 26, margin: const EdgeInsets.only(right: 4), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: tk.border, width: Gs.bwStrong))),
              if (left > 6) Text('+${left - 6}', style: GsText.small.copyWith(color: tk.textMuted)),
            ]),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          if (host) ...[
            Expanded(child: GsButton(label: t('edit'), icon: 'edit', kind: GsButtonKind.secondary, onPressed: () => context.push('/game-create', extra: g))),
            const SizedBox(width: 12),
            PopupMenuButton<String>(
              tooltip: t('pollManage'),
              onSelected: (v) => v == 'cancel' ? _cancel(context, ref) : _delete(context, ref),
              itemBuilder: (_) => [PopupMenuItem(value: 'cancel', child: Text(t('cancelGame'))), PopupMenuItem(value: 'delete', child: Text(t('delete')))],
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  GsIcon('settings', size: 14, color: tk.accentText(Theme.of(context).brightness)),
                  const SizedBox(width: 4),
                  Text(t('pollManage'), style: GsText.btnSm.copyWith(color: tk.accentText(Theme.of(context).brightness))),
                ]),
              ),
            ),
          ] else if (inGame || onWait)
            Expanded(child: GsButton(label: t(onWait ? 'leaveWaitlist' : 'leaveGame'), kind: GsButtonKind.secondary, onPressed: closed ? null : () => _toggle(context, ref)))
          else
            Expanded(child: GsButton(label: t(left > 0 ? 'joinGame' : 'joinWaitlist'), onPressed: closed ? null : () => _toggle(context, ref))),
          if (court != null && hasPin(court.lat, court.lng)) ...[
            const SizedBox(width: 12),
            GsPressable(
              onTap: () => launchUrl(Uri.parse(mapsUrl(court!.lat!, court.lng!)), mode: LaunchMode.externalApplication),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  GsIcon('pin', size: 16, color: tk.accentText(Theme.of(context).brightness)),
                  const SizedBox(width: 4),
                  Text(t('directions'), style: GsText.btnSm.copyWith(color: tk.accentText(Theme.of(context).brightness))),
                ]),
              ),
            ),
          ],
        ]),
        if (closed && !host) PsHint(t('joinClosed'), top: 6),
      ]),
    );
  }

  /// js toggleGame: read the game fresh, compute the change, write only the rule-allowed keys
  Future<void> _toggle(BuildContext context, WidgetRef ref) async {
    final repos = ref.read(reposProvider);
    final me = ref.read(currentUidProvider) ?? '';
    try {
      final fresh = await repos.openGames.getDoc(g.id);
      if (fresh == null) throw Exception(t('noData'));
      final r = toggleJoin(fresh, me, nowMs());
      await repos.openGames.patch(g.id, r.update);
      if (context.mounted) showToast(context, '${t(r.toastKey)} ✔');
    } on GameClosed catch (e) {
      if (context.mounted) showToast(context, t(e.i18nKey));
    } catch (e) {
      if (context.mounted) showToast(context, '$e'.contains('permission-denied') ? t('joinClosed') : errorText(e));
    }
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    if (!await askSheet(context, t('cancelGameConfirm'), danger: true, yes: t('confirm'))) return;
    if (!context.mounted) return;
    final repos = ref.read(reposProvider);
    await runWrite(context, () => repos.openGames.patch(g.id, {'status': 'cancelled', 'cancelledAt': nowMs()}), ok: '${t('cancelGame')} ✔');
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    if (!await askSheet(context, t('deleteGameConfirm'), danger: true, yes: t('delete'))) return;
    if (!context.mounted) return;
    final repos = ref.read(reposProvider);
    await runWrite(context, () => repos.openGames.remove(g.id), ok: '${t('delete')} ✔');
  }
}

int jsWeekdayOf(String iso) {
  final p = iso.split('-').map(int.parse).toList();
  return DateTime.utc(p[0], p[1], p[2]).weekday % 7;
}

String fmtMoneyIn(num n, Currency c) => fmtMoney(n, c.symbol);

// ---------------------------------------------------------------------------------------------- public groups

final publicGroupsProvider = FutureProvider.autoDispose<List<GroupDoc>>((ref) async {
  final repos = ref.watch(reposProvider);
  return repos.groups.getWhere({'type': 'public'});
});

class _GroupsTab extends ConsumerWidget {
  const _GroupsTab({this.header});
  final Widget? header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final city = ref.watch(publicCityProvider);
    final mems = ref.watch(myMembershipsProvider).value ?? const <MemberDoc>[];
    final async = ref.watch(publicGroupsProvider);
    final tk = AppTokens.of(context);
    return ListView(padding: kPagePad, children: [
      ?header,
      const CityFilter(),
      async.when(
        loading: () => const PsSpinner(),
        error: (e, _) => EmptyBox(errorText(e), icon: 'warning'),
        data: (all) {
          final list = all.where((g) => city == 'all' || g.city == city).toList();
          if (list.isEmpty) {
            return EmptyBox(t('noPublicGroups'), icon: 'users', action: GsButton(label: '+ ${t('createGroup')}', onPressed: () => context.push('/group-create')));
          }
          return Column(children: [
            for (final g in list)
              Builder(builder: (_) {
                MemberDoc? m;
                for (final x in mems) {
                  if (x.gid == g.id) m = x;
                }
                final days = g.usualDays.map((d) => weekdayShort(int.tryParse(d) ?? 0)).join(', ');
                return GsCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(g.name, style: const TextStyle(fontSize: Gs.tMd, fontWeight: FontWeight.w700).copyWith(color: tk.text))),
                      GsPill(t(g.joinMode == 'open' ? 'joinOpen' : 'joinAsk'), tone: g.joinMode == 'open' ? GsPillTone.green : GsPillTone.orange),
                    ]),
                    const SizedBox(height: 4),
                    Text('${t(City.i18nKey(g.city))}${days.isEmpty ? '' : ' · $days'}${g.usualTime.isEmpty ? '' : ' ${fmtTimeRangeText(g.usualTime, g.usualTimeTo)}'}', style: GsText.small.copyWith(fontSize: 13, color: tk.textSecondary)),
                    if (g.description.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(g.description, style: GsText.small.copyWith(fontSize: 13, color: tk.text))),
                    const SizedBox(height: 12),
                    if (m != null && m.isActive)
                      GsButton(label: t('open'), kind: GsButtonKind.secondary, onPressed: () {
                        ref.read(selectedGroupIdProvider.notifier).select(g.id);
                        context.go(Routes.homePath());
                      })
                    else if (m != null)
                      GsPill(t('requestPending'), tone: GsPillTone.orange)
                    else
                      GsButton(label: t(g.joinMode == 'open' ? 'joinGroup' : 'askToJoinShort'), onPressed: () => _join(context, ref, g)),
                  ]),
                );
              }),
          ]);
        },
      ),
    ]);
  }

  /// js joinGroup for a public group (open = active, ask = pending with a message to the admins)
  Future<void> _join(BuildContext context, WidgetRef ref, GroupDoc g) async {
    final ask = g.joinMode == 'ask';
    final msg = TextEditingController();
    final go = await showGsSheet<bool>(
      context,
      builder: (c) => GsSheet(
        title: t(ask ? 'askToJoin' : 'joinGroupQ', {'name': g.name}),
        body: ask ? null : g.description,
        actions: [
          GsButton(label: t('cancel'), kind: GsButtonKind.secondary, onPressed: () => Navigator.pop(c, false)),
          GsButton(label: t('confirm'), onPressed: () => Navigator.pop(c, true)),
        ],
        child: ask
            ? Padding(
                padding: const EdgeInsets.only(top: Gs.s3),
                child: GsInput(controller: msg, hint: t('messageToAdminHint'), maxLines: 3, group: false, inputFormatters: [LengthLimitingTextInputFormatter(200)]),
              )
            : null,
      ),
    );
    if (go != true || !context.mounted) return;
    final uid = ref.read(currentUidProvider) ?? '';
    final repos = ref.read(reposProvider);
    final ok = await runWrite(
      context,
      () => repos.members.putMap('${g.id}_$uid', {
        'gid': g.id,
        'uid': uid,
        'role': 'member',
        'perms': <String, dynamic>{},
        'status': ask ? 'pending' : 'active',
        'joinedAt': nowMs(),
        'level': null,
        if (msg.text.trim().isNotEmpty) 'message': msg.text.trim(),
      }),
      ok: ask ? '${t('requestSent')} ✔' : '${t('joinedGroup', {'name': g.name})} ✔',
    );
    if (ok && !ask) ref.read(selectedGroupIdProvider.notifier).select(g.id);
  }
}
