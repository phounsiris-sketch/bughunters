import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/core.dart';
import '../_contracts.dart';
import '../logic/dates.dart';
import '../logic/geo.dart';
import '../logic/public_rules.dart';
import '../providers.dart';
import '../services/location.dart';
import '../widgets/calendar_strip.dart';
import '../widgets/court_ui.dart';
import '../widgets/person_menu.dart';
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

class _PublicScreenState extends ConsumerState<PublicScreen> with SingleTickerProviderStateMixin {
  late final TabController _tc = TabController(length: publicTabs.length, vsync: this, initialIndex: publicTabs.indexOf(widget.initialTab).clamp(0, publicTabs.length - 1));

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(PublicScreen old) {
    super.didUpdateWidget(old);
    final i = publicTabs.indexOf(widget.initialTab);
    if (i >= 0 && i != _tc.index) _tc.animateTo(i);
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Material(
        color: Colors.transparent,
        child: TabBar(
          controller: _tc,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [for (final k in publicTabs) Tab(text: t(_tabLabel[k]!))],
        ),
      ),
      Expanded(
        child: TabBarView(
          controller: _tc,
          physics: const NeverScrollableScrollPhysics(),
          children: const [
            _GamesTab(),
            BuddiesTab(),
            MarketTab(),
            _GroupsTab(),
            DirectoryTab(kind: DirectoryKind.court),
            DirectoryTab(kind: DirectoryKind.restaurant),
          ],
        ),
      ),
    ]);
  }
}

/// The province filter on top of games, buddies, groups and market (js _cityFilterHtml)
class CityFilter extends ConsumerWidget {
  const CityFilter({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final city = ref.watch(publicCityProvider);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: DropdownButtonFormField<String>(
        initialValue: city,
        isDense: true,
        decoration: const InputDecoration(prefixIcon: Icon(Icons.place_outlined)),
        items: [
          DropdownMenuItem(value: 'all', child: Text(t('allCities'))),
          for (final c in City.all) DropdownMenuItem(value: c, child: Text(t(City.i18nKey(c)))),
        ],
        onChanged: (v) => ref.read(publicCityProvider.notifier).set(v ?? 'all'),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------- open games

class _GamesTab extends ConsumerStatefulWidget {
  const _GamesTab();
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
    return ListView(padding: const EdgeInsets.all(12), children: [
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
        Row(children: [Text(fmtDate(c.sel), style: const TextStyle(fontWeight: FontWeight.w700)), TextButton(onPressed: () => setState(() => cal = c.pick(c.sel)), child: Text(t('clear')))]),
      if (async.isLoading && all.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
      if (async.hasError) EmptyBox(errorText(async.error!), icon: Icons.error_outline),
      if (!async.isLoading && shown.isEmpty)
        EmptyBox(t('noOpenGames'), icon: Icons.public, action: FilledButton(onPressed: () => context.push('/game-create'), child: Text('+ ${t('newPublicGame')}'))),
      for (final g in shown) OpenGameCard(g),
      const SizedBox(height: 80),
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
    final chip = inGame
        ? GsChip(t('youreIn'), color: tk.stSettled)
        : left > 0
            ? GsChip(t('slotsLeft', {'n': left}), color: tk.blue)
            : GsChip('${t('gameFull')}${g.waitlist.isNotEmpty ? ' · ${t('waitlistN', {'n': g.waitlist.length})}' : ''}', color: tk.orange);
    final wd = g.date.length >= 10 ? weekdayShort(jsWeekdayOf(g.date)) : '';
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (g.photo != null) Padding(padding: const EdgeInsets.only(right: 10), child: GsImage(g.photo, size: 56)),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$wd ${fmtDate(g.date)} · ${g.time}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              Text('${g.courtName.isNotEmpty ? g.courtName : court?.name ?? ''}${dist.isEmpty ? '' : ' · $dist'}'),
              Text('${fmtMoneyIn(g.price, g.currency)} ${t('each')}${lv.isEmpty ? '' : ' · ${t('levelShort')} $lv'}', style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
          chip,
        ]),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 4, children: [
          GsChip(t('gameType_${g.gameType.wire}')),
          GsChip(t('mode_${g.mode.wire}'), color: tk.orange),
          if (g.dinner) GsChip(t('dinnerAfterTag'), icon: Icons.restaurant),
          if (g.seriesId != null) GsChip(t('repeatWeekly'), icon: Icons.repeat),
        ]),
        if (g.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(g.note)),
        const SizedBox(height: 8),
        Wrap(spacing: 10, runSpacing: 6, children: [
          PersonLine(g.hostId, size: 22, suffix: t('hostWord')),
          for (final p in g.players.where((u) => u != g.hostId).take(4)) PersonLine(p, size: 22),
          if (left > 0) Text('${'○' * (left > 6 ? 6 : left)}${left > 6 ? ' +${left - 6}' : ''}'),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (host) ...[
            OutlinedButton.icon(onPressed: () => context.push('/game-create', extra: g), icon: const Icon(Icons.edit_outlined, size: 16), label: Text(t('edit'))),
            PopupMenuButton<String>(
              icon: const Icon(Icons.settings_outlined),
              tooltip: t('pollManage'),
              onSelected: (v) => v == 'cancel' ? _cancel(context, ref) : _delete(context, ref),
              itemBuilder: (_) => [PopupMenuItem(value: 'cancel', child: Text(t('cancelGame'))), PopupMenuItem(value: 'delete', child: Text(t('delete')))],
            ),
          ] else if (inGame || onWait)
            OutlinedButton(onPressed: closed ? null : () => _toggle(context, ref), child: Text(t(onWait ? 'leaveWaitlist' : 'leaveGame')))
          else
            FilledButton(onPressed: closed ? null : () => _toggle(context, ref), child: Text(t(left > 0 ? 'joinGame' : 'joinWaitlist'))),
          if (court != null && hasPin(court.lat, court.lng))
            TextButton.icon(
              onPressed: () => launchUrl(Uri.parse(mapsUrl(court!.lat!, court.lng!)), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.place_outlined, size: 16),
              label: Text(t('directions')),
            ),
        ]),
        if (closed && !host) Text(t('joinClosed'), style: Theme.of(context).textTheme.bodySmall),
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
    if (!await askYes(context, t('cancelGameConfirm'), danger: true, yes: t('confirm'))) return;
    if (!context.mounted) return;
    final repos = ref.read(reposProvider);
    await runWrite(context, () => repos.openGames.patch(g.id, {'status': 'cancelled', 'cancelledAt': nowMs()}), ok: '${t('cancelGame')} ✔');
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    if (!await askYes(context, t('deleteGameConfirm'), danger: true, yes: t('delete'))) return;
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
  const _GroupsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final city = ref.watch(publicCityProvider);
    final mems = ref.watch(myMembershipsProvider).value ?? const <MemberDoc>[];
    final async = ref.watch(publicGroupsProvider);
    return ListView(padding: const EdgeInsets.all(12), children: [
      const CityFilter(),
      async.when(
        loading: () => const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        error: (e, _) => EmptyBox(errorText(e), icon: Icons.error_outline),
        data: (all) {
          final list = all.where((g) => city == 'all' || g.city == city).toList();
          if (list.isEmpty) {
            return EmptyBox(t('noPublicGroups'), icon: Icons.groups_outlined, action: FilledButton(onPressed: () => context.push('/group-create'), child: Text('+ ${t('createGroup')}')));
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
                      Expanded(child: Text(g.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
                      GsChip(t(g.joinMode == 'open' ? 'joinOpen' : 'joinAsk')),
                    ]),
                    Text('${t(City.i18nKey(g.city))}${days.isEmpty ? '' : ' · $days'}${g.usualTime.isEmpty ? '' : ' ${fmtTimeRangeText(g.usualTime, g.usualTimeTo)}'}'),
                    if (g.description.isNotEmpty) Text(g.description),
                    const SizedBox(height: 8),
                    if (m != null && m.isActive)
                      OutlinedButton(onPressed: () {
                        ref.read(selectedGroupIdProvider.notifier).select(g.id);
                        context.go(Routes.homePath());
                      }, child: Text(t('open')))
                    else if (m != null)
                      GsChip(t('requestPending'), color: AppTokens.of(context).orange)
                    else
                      FilledButton(onPressed: () => _join(context, ref, g), child: Text(t(g.joinMode == 'open' ? 'joinGroup' : 'askToJoinShort'))),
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
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t(ask ? 'askToJoin' : 'joinGroupQ', {'name': g.name})),
        content: ask ? TextField(controller: msg, maxLength: 200, decoration: InputDecoration(hintText: t('messageToAdminHint'))) : Text(g.description),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('cancel'))), FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('confirm')))],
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
