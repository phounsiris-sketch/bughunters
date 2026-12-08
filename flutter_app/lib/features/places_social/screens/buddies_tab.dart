import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/core.dart';
import '../_contracts.dart';
import '../logic/buddy_logic.dart';
import '../logic/dates.dart';
import '../logic/public_rules.dart';
import '../providers.dart';
import '../widgets/calendar_strip.dart';
import '../widgets/court_ui.dart';
import '../widgets/person_menu.dart';
import 'public_screen.dart';

/// Play-buddy finder (js social.js): my opt-in settings, a calendar of free buddies and invites, invite cards,
/// buddy cards with "Invite to play". Adults only (age from userPrivate.dob). Phone shows only after Accept; the sender
/// is never told about "Ignore".
class BuddiesTab extends ConsumerStatefulWidget {
  const BuddiesTab({super.key});
  @override
  ConsumerState<BuddiesTab> createState() => _BuddiesTabState();
}

class _BuddiesTabState extends ConsumerState<BuddiesTab> {
  CalState cal = const CalState();
  BuddyFilter filter = const BuddyFilter();
  bool editing = false;

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUidProvider) ?? '';
    final meDoc = ref.watch(myUserDocProvider);
    final users = ref.watch(usersByIdProvider);
    final city = ref.watch(publicCityProvider);
    final priv = ref.watch(myPrivateProvider).value;
    final age = ageFromDob(priv?.dob, DateTime.now());
    final inGroup = {for (final u in ref.watch(groupUsersProvider)) u};
    final today = todayIso();
    final c = cal.init(today);
    final invIn = ref.watch(invitesInProvider).value ?? const <InviteDoc>[];
    final invOut = ref.watch(invitesOutProvider).value ?? const <InviteDoc>[];
    final buddies = ref.watch(buddiesProvider).value;
    final on = meDoc?.buddyOn ?? false;
    bool blocked(String uid) => isBlockedPair(meDoc, uid, users[uid]);
    bool seeDays(UserDoc u) => canSeeField(u, 'daysFree', me: me, inMyGroup: inGroup.contains(u.id));

    final dated = [...invIn, ...invOut].where((i) => i.date.isNotEmpty && inviteUpcoming(i, today) && !(i.status == 'pending' && blocked(i.from))).toList();
    final counts = <String, int>{};
    for (final i in dated) {
      for (final d in inviteDates(i)) {
        counts[d] = (counts[d] ?? 0) + 1;
      }
    }
    final pool = on && buddies != null
        ? buddyMatches(buddies, me: me, city: city, filter: filter, isBlockedPair: (u) => blocked(u.id), canSeeDaysFree: seeDays)
        : const <UserDoc>[];
    final free = buddyFreeCounts(pool, today);
    free.forEach((k, v) => counts[k] = (counts[k] ?? 0) + v);
    bool onDay(InviteDoc i) => c.sel.isEmpty || inviteDates(i).contains(c.sel);
    final pendingIn = invIn.where((i) => i.status == 'pending' && !blocked(i.from) && onDay(i)).toList();
    final accepted = [...invIn, ...invOut].where((i) => i.status == 'accepted' && inviteUpcoming(i, today) && onDay(i)).toList();
    final sent = invOut.where((i) => i.status != 'accepted' && inviteUpcoming(i, today) && onDay(i)).toList();
    final list = on && buddies != null
        ? buddyMatches(buddies, me: me, city: city, filter: filter, pickedDay: c.sel, isBlockedPair: (u) => blocked(u.id), canSeeDaysFree: seeDays)
        : const <UserDoc>[];

    return ListView(padding: const EdgeInsets.all(12), children: [
      const CityFilter(),
      if (dated.isNotEmpty || pool.isNotEmpty) ...[
        CalendarStrip(
          month: c.month,
          anchor: c.anchor,
          expanded: c.exp,
          counts: counts,
          selected: c.sel,
          onPick: (d) => setState(() => cal = c.pick(d)),
          onNav: (d) => setState(() => cal = c.nav(d, today)),
          onToggle: () => setState(() => cal = c.toggle(today)),
        ),
        if (c.sel.isNotEmpty) Row(children: [Text(fmtDate(c.sel), style: const TextStyle(fontWeight: FontWeight.w700)), TextButton(onPressed: () => setState(() => cal = c.pick(c.sel)), child: Text(t('clear')))]),
      ],
      if (pendingIn.isNotEmpty) ...[_H('${t('invitesForYou')} (${pendingIn.length})'), for (final i in pendingIn) _InviteCard(i, incoming: true, today: today)],
      if (accepted.isNotEmpty) ...[_H(t('acceptedInvites')), for (final i in accepted) _InviteCard(i, incoming: i.to == me, today: today)],
      if (sent.isNotEmpty) ...[_H(t('sentInvites')), for (final i in sent) _InviteCard(i, incoming: false, today: today)],
      if (!on || editing)
        _BuddySetup(me: meDoc, age: age, city: city, onDone: () => setState(() => editing = false))
      else
        GsCard(
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t('buddyOnTitle'), style: const TextStyle(fontWeight: FontWeight.w700)), Text(t('buddyOnHint'), style: Theme.of(context).textTheme.bodySmall)])),
            IconButton(onPressed: () => setState(() => editing = true), icon: const Icon(Icons.edit_outlined)),
          ]),
        ),
      if (on) ...[
        Row(children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: filter.looking,
              isDense: true,
              items: [DropdownMenuItem(value: '', child: Text(t('lookingForAny'))), for (final x in ['doubles', 'mixed', 'singles', 'dinner']) DropdownMenuItem(value: x, child: Text(t('look_$x')))],
              onChanged: (v) => setState(() => filter = BuddyFilter(looking: v ?? '', level: filter.level)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: filter.level,
              isDense: true,
              items: [DropdownMenuItem(value: '', child: Text(t('anyLevel'))), for (final l in Level.values) DropdownMenuItem(value: l.wire, child: Text('${l.short} · ${t('lvName_${l.wire}')}'))],
              onChanged: (v) => setState(() => filter = BuddyFilter(looking: filter.looking, level: v ?? '')),
            ),
          ),
        ]),
        if (buddies == null) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
        if (buddies != null && list.isEmpty) EmptyBox(t(c.sel.isNotEmpty ? 'noBuddiesDay' : 'noBuddies'), icon: Icons.people_outline),
        for (final u in list) _BuddyCard(u, invOut: invOut, inMyGroup: inGroup.contains(u.id), seeDays: seeDays(u)),
      ],
      const SizedBox(height: 80),
    ]);
  }
}

/// Ids of the people in my current group (real members and manual players), for "who may invite" and field visibility
final groupUsersProvider = Provider<List<String>>((ref) {
  final gid = ref.watch(currentGroupIdProvider);
  if (gid == null) return const [];
  final mem = ref.watch(groupMembersProvider(gid)).value ?? const <MemberDoc>[];
  return [for (final m in mem) if (m.isActive) m.uid];
});

class _H extends StatelessWidget {
  const _H(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(2, 12, 2, 4), child: Text(text, style: Theme.of(context).textTheme.titleSmall));
}

class _BuddySetup extends ConsumerStatefulWidget {
  const _BuddySetup({required this.me, required this.age, required this.city, required this.onDone});
  final UserDoc? me;
  final int? age;
  final String city;
  final VoidCallback onDone;
  @override
  ConsumerState<_BuddySetup> createState() => _BuddySetupState();
}

class _BuddySetupState extends ConsumerState<_BuddySetup> {
  late final Map<String, dynamic> b = widget.me?.buddy ?? const {};
  late List<String> looking = ((b['lookingFor'] as List?) ?? const ['doubles']).cast<String>().toList();
  late String city = (b['city'] as String?) ?? (widget.city != 'all' ? widget.city : 'Vientiane');
  late String who = (b['whoCanInvite'] as String?) ?? 'groups';
  late final intro = TextEditingController(text: (b['intro'] as String?) ?? '');
  late List<int> days = ((b['days'] as List?) ?? const []).whereType<num>().map((e) => e.toInt()).toList();
  late String from = (b['timeFrom'] as String?) ?? '';
  late String to = (b['timeTo'] as String?) ?? '';

  Future<void> _save(bool on) async {
    final me = widget.me;
    if (me == null) return;
    if (on && looking.isEmpty) return showToast(context, t('lookingFor'));
    if (on && (widget.age == null || widget.age! < 18)) return showToast(context, t('buddyAdultsOnly'));
    if (on && from.isNotEmpty && to.isNotEmpty && from.compareTo(to) >= 0) return showToast(context, t('timeRangeInvalid'));
    final data = buddySettings(on: on, lookingFor: looking, city: city, timeFrom: from, timeTo: to, whoCanInvite: who, intro: intro.text, days: days);
    final repos = ref.read(reposProvider);
    final ok = await runWrite(context, () => repos.users.patch(me.id, {'buddy': data}), ok: '${t(on ? 'buddyOnTitle' : 'buddyTurnedOff')} ✔');
    if (ok) widget.onDone();
  }

  Future<void> _time(bool isFrom) async {
    final cur = isFrom ? from : to;
    final r = await showTimePicker(context: context, initialTime: cur.isEmpty ? const TimeOfDay(hour: 18, minute: 0) : TimeOfDay(hour: int.parse(cur.substring(0, 2)), minute: int.parse(cur.substring(3, 5))));
    if (r != null) {
      final s = '${r.hour.toString().padLeft(2, '0')}:${r.minute.toString().padLeft(2, '0')}';
      setState(() => isFrom ? from = s : to = s);
    }
  }

  @override
  Widget build(BuildContext context) {
    final adult = widget.age != null && widget.age! >= 18;
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t('playBuddies'), style: Theme.of(context).textTheme.titleMedium),
        Text(t('buddyIntro'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        if (!adult) ...[
          Text(t(widget.age == null ? 'buddyNeedDob' : 'buddyAdultsOnly')),
          OutlinedButton(onPressed: () => context.push('/profile'), child: Text(t('myProfile'))),
        ] else ...[
          Text('${t('lookingFor')} *', style: Theme.of(context).textTheme.labelLarge),
          Wrap(spacing: 6, children: [
            for (final x in ['doubles', 'mixed', 'singles', 'dinner'])
              FilterChip(label: Text(t('look_$x')), selected: looking.contains(x), onSelected: (v) => setState(() => v ? looking.add(x) : looking.remove(x))),
          ]),
          DropdownButtonFormField<String>(
            initialValue: who,
            decoration: InputDecoration(labelText: '${t('whoMayInvite')} *'),
            items: [for (final x in ['groups', 'played', 'anyone']) DropdownMenuItem(value: x, child: Text(t('invitePolicy_$x')))],
            onChanged: (v) => setState(() => who = v ?? 'groups'),
          ),
          DropdownButtonFormField<String>(
            initialValue: city,
            decoration: InputDecoration(labelText: t('city')),
            items: [for (final c in City.all) DropdownMenuItem(value: c, child: Text(t(City.i18nKey(c))))],
            onChanged: (v) => setState(() => city = v ?? city),
          ),
          TextField(controller: intro, maxLength: 120, decoration: InputDecoration(labelText: t('shortIntro'), hintText: t('shortIntroHint'))),
          Text(t('daysFree'), style: Theme.of(context).textTheme.labelLarge),
          Wrap(spacing: 6, children: [
            for (final d in [1, 2, 3, 4, 5, 6, 0]) FilterChip(label: Text(weekdayShort(d)), selected: days.contains(d), onSelected: (v) => setState(() => v ? days.add(d) : days.remove(d))),
          ]),
          Text(t('buddyDaysHint'), style: Theme.of(context).textTheme.bodySmall),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => _time(true), child: Text(from.isEmpty ? t('timeFrom') : from))),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('–')),
            Expanded(child: OutlinedButton(onPressed: () => _time(false), child: Text(to.isEmpty ? t('timeTo') : to))),
          ]),
          const SizedBox(height: 10),
          FilledButton(onPressed: () => _save(true), child: Text(t((widget.me?.buddyOn ?? false) ? 'save' : 'buddyTurnOn'))),
          if (widget.me?.buddyOn ?? false) OutlinedButton(onPressed: () => _save(false), child: Text(t('buddyTurnOff'))),
        ],
      ]),
    );
  }
}

class _BuddyCard extends ConsumerWidget {
  const _BuddyCard(this.u, {required this.invOut, required this.inMyGroup, required this.seeDays});
  final UserDoc u;
  final List<InviteDoc> invOut;
  final bool inMyGroup;
  final bool seeDays;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bb = u.buddy;
    final pending = invOut.any((i) => i.to == u.id && i.status == 'pending');
    final me = ref.watch(currentUidProvider) ?? '';
    final gid = ref.watch(currentGroupIdProvider);
    final sessions = gid == null ? const <SessionDoc>[] : (ref.watch(groupSessionsProvider(gid)).value ?? const <SessionDoc>[]);
    final played = sessions.any((s) => s.players.contains(u.id) && s.players.contains(me));
    final days = buddyDays(u, canSeeDaysFree: seeDays)..sort((a, b) => (a == 0 ? 7 : a).compareTo(b == 0 ? 7 : b));
    final lvl = u.selfLevel;
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          onTap: () => context.push(Routes.userPath(u.id)),
          child: Row(children: [
            GsImage(u.avatarUrl, size: 44, radius: 22, placeholder: Icons.person),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${u.name}${lvl == null ? '' : ' · ${lvl.short}'}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              if ('${bb['intro'] ?? ''}'.isNotEmpty) Text('${bb['intro']}'),
            ])),
          ]),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 4, children: [
          for (final x in ((bb['lookingFor'] as List?) ?? const [])) GsChip(t('look_$x')),
          if (days.isNotEmpty) GsChip(days.map(weekdayShort).join(', '), icon: Icons.calendar_today),
          if ('${bb['times'] ?? ''}'.isNotEmpty) GsChip('${bb['times']}', icon: Icons.schedule),
        ]),
        const SizedBox(height: 8),
        if (pending)
          GsChip(t('inviteSent'), color: AppTokens.of(context).orange)
        else if (canInvite(u, inMyGroup: inMyGroup, playedTogether: played))
          FilledButton(onPressed: () => showInviteSheet(context, u.id), child: Text(t('inviteToPlay')))
        else
          Text(t('invitesOnlyKnown'), style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }
}

/// js showInviteModal
Future<void> showInviteSheet(BuildContext context, String uid) => showSheet<void>(context, (c) => _InviteSheet(uid: uid));

class _InviteSheet extends ConsumerStatefulWidget {
  const _InviteSheet({required this.uid});
  final String uid;
  @override
  ConsumerState<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends ConsumerState<_InviteSheet> {
  String gameId = '';
  String date = todayIso(DateTime.now().add(const Duration(days: 1)));
  String time = '18:00';
  CourtDoc? court;
  int weeks = 1;
  final msg = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUidProvider) ?? '';
    final u = ref.watch(usersByIdProvider)[widget.uid];
    final games = (ref.watch(openGamesProvider).value ?? const <OpenGameDoc>[]).where((g) => g.players.contains(me) && gameStartMs(g.date, g.time) > nowMs()).toList();
    final out = ref.watch(invitesOutProvider).value ?? const <InviteDoc>[];
    final custom = gameId.isEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t('inviteName', {'name': u?.name ?? ''}), style: Theme.of(context).textTheme.titleLarge),
          DropdownButtonFormField<String>(
            initialValue: gameId,
            decoration: InputDecoration(labelText: '${t('suggestedGame')} *'),
            items: [
              for (final g in games) DropdownMenuItem(value: g.id, child: Text('${fmtDate(g.date)} ${g.time} · ${g.courtName}')),
              DropdownMenuItem(value: '', child: Text(t('pickDateCourt'))),
            ],
            onChanged: (v) => setState(() => gameId = v ?? ''),
          ),
          if (custom) ...[
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final d = await showDatePicker(context: context, initialDate: DateTime.parse(date), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
                    if (d != null) setState(() => date = todayIso(d));
                  },
                  child: Text(fmtDate(date)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    final r = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(time.substring(0, 2)), minute: int.parse(time.substring(3, 5))));
                    if (r != null) setState(() => time = '${r.hour.toString().padLeft(2, '0')}:${r.minute.toString().padLeft(2, '0')}');
                  },
                  child: Text(time),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            CourtPicker(value: court?.id, directory: true, onChanged: (c) => setState(() => court = c)),
          ],
          DropdownButtonFormField<int>(
            initialValue: weeks,
            decoration: InputDecoration(labelText: t('repeatLabel')),
            items: [
              DropdownMenuItem(value: 1, child: Text(t('repeatNone'))),
              for (final n in [2, 3, 4, 5, 6, 8, 10, 12]) DropdownMenuItem(value: n, child: Text('${t('repeatWeekly')} · ${t('repeatTimes', {'n': n})}')),
            ],
            onChanged: (v) => setState(() => weeks = v ?? 1),
          ),
          TextField(controller: msg, maxLength: 120, decoration: InputDecoration(labelText: t('message'), hintText: t('inviteMsgHint'))),
          Text(t('inviteSafety'), style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: () async {
              if (out.where((i) => i.status == 'pending').length >= maxOpenInvites) return showToast(context, t('tooManyInvites', {'n': maxOpenInvites}));
              final m = msg.text.trim();
              if (inviteMessageHasLink(m)) return showToast(context, t('noLinksInMessage'));
              OpenGameDoc? g;
              for (final x in games) {
                if (x.id == gameId) g = x;
              }
              CourtDoc? cr = court;
              if (g != null) {
                for (final c in ref.read(courtsProvider).value ?? const <CourtDoc>[]) {
                  if (c.id == g.courtId) cr = c;
                }
              }
              final d = g?.date ?? date;
              if (d.isEmpty || (cr == null && g == null)) return showToast(context, t('fillAllFields'));
              final data = newInviteData(
                from: me, to: widget.uid, message: m, nowMs: nowMs(), gameId: g?.id, date: d, time: g?.time ?? time, courtId: cr?.id ?? g?.courtId, courtName: cr?.name ?? g?.courtName ?? '', weeks: weeks,
              );
              final repos = ref.read(reposProvider);
              try {
                await repos.invites.create(data);
                if (context.mounted) {
                  Navigator.pop(context);
                  showToast(context, '${t('inviteSent')} ✔');
                }
              } catch (e) {
                if (context.mounted) showToast(context, '$e'.contains('permission-denied') ? t('inviteNotAllowed') : errorText(e));
              }
            },
            child: Text(t('inviteToPlay')),
          ),
        ]),
      ),
    );
  }
}

class _InviteCard extends ConsumerWidget {
  const _InviteCard(this.i, {required this.incoming, required this.today});
  final InviteDoc i;
  final bool incoming;
  final String today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final other = incoming ? i.from : i.to;
    final u = ref.watch(usersByIdProvider)[other];
    final repos = ref.read(reposProvider);
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          onTap: () => context.push(Routes.userPath(other)),
          child: Row(children: [
            GsImage(u?.avatarUrl, size: 40, radius: 20, placeholder: Icons.person),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(u?.name ?? '?', style: const TextStyle(fontWeight: FontWeight.w700)),
              Text('${fmtDate(nextInviteDate(i, today))} ${i.time} · ${i.courtName}${(i.repeatWeeks ?? 1) > 1 ? ' · ${t('repeatWeekly')} ×${i.repeatWeeks}' : ''}', style: Theme.of(context).textTheme.bodySmall),
            ])),
          ]),
        ),
        if (i.message.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('“${i.message}”')),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 6, children: [
          if (i.status == 'accepted') ...[
            // contact only after both agreed
            if ((u?.phone ?? '').isNotEmpty) ...[
              FilledButton(onPressed: () => launchUrl(Uri.parse('https://wa.me/${u!.phone.replaceAll(RegExp(r'\D'), '')}'), mode: LaunchMode.externalApplication), child: const Text('WhatsApp')),
              OutlinedButton.icon(onPressed: () => launchUrl(Uri.parse('tel:${u!.phone}')), icon: const Icon(Icons.phone, size: 14), label: Text(t('call'))),
            ] else
              Text(t('noPhoneShared'), style: Theme.of(context).textTheme.bodySmall),
            if (i.gameId != null) OutlinedButton(onPressed: () => context.go(Routes.publicPath()), child: Text(t('openGames'))),
          ] else if (incoming) ...[
            FilledButton(onPressed: () => runWrite(context, () => repos.invites.patch(i.id, {'status': 'accepted', 'respondedAt': nowMs()}), ok: '${t('accept')} ✔'), child: Text(t('accept'))),
            OutlinedButton(onPressed: () => runWrite(context, () => repos.invites.patch(i.id, {'status': 'ignored', 'respondedAt': nowMs()}), ok: '${t('ignore')} ✔'), child: Text(t('ignore'))),
          ] else ...[
            // the sender never learns about "Ignore"
            GsChip(t('inviteSent'), color: AppTokens.of(context).orange),
            OutlinedButton(
              onPressed: () async {
                if (await askYes(context, t('confirmWithdrawInvite'), danger: true, yes: t('confirm')) && context.mounted) {
                  await runWrite(context, () => repos.invites.remove(i.id));
                }
              },
              child: Text(t('withdraw')),
            ),
          ],
        ]),
      ]),
    );
  }
}
