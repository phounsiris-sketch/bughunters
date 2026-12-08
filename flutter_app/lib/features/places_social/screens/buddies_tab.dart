import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../_contracts.dart';
import '../logic/buddy_logic.dart';
import '../logic/dates.dart';
import '../logic/public_rules.dart';
import '../providers.dart';
import '../widgets/calendar_strip.dart';
import '../widgets/court_ui.dart';
import '../widgets/person_menu.dart';
import '../widgets/ps_ui.dart';
import 'public_screen.dart';

/// Play-buddy finder (js social.js): my opt-in settings, a calendar of free buddies and invites, invite cards,
/// buddy cards with "Invite to play". Adults only (age from userPrivate.dob). Phone shows only after Accept; the sender
/// is never told about "Ignore".
class BuddiesTab extends ConsumerStatefulWidget {
  const BuddiesTab({super.key, this.header});
  final Widget? header;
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

    final tk = AppTokens.of(context);
    return ListView(padding: kPagePad, children: [
      ?widget.header,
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
        if (c.sel.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(fmtDate(c.sel), style: GsText.body.copyWith(fontWeight: FontWeight.w700, color: tk.text)),
              GsPressable(onTap: () => setState(() => cal = c.pick(c.sel)), child: Padding(padding: const EdgeInsets.all(4), child: Text(t('clear'), style: GsText.btnSm.copyWith(color: tk.accentText(Theme.of(context).brightness))))),
            ]),
          ),
      ],
      if (pendingIn.isNotEmpty) ...[_H('${t('invitesForYou')} (${pendingIn.length})'), for (final i in pendingIn) _InviteCard(i, incoming: true, today: today)],
      if (accepted.isNotEmpty) ...[_H(t('acceptedInvites')), for (final i in accepted) _InviteCard(i, incoming: i.to == me, today: today)],
      if (sent.isNotEmpty) ...[_H(t('sentInvites')), for (final i in sent) _InviteCard(i, incoming: false, today: today)],
      if (!on || editing)
        _BuddySetup(me: meDoc, age: age, city: city, onDone: () => setState(() => editing = false))
      else
        GsCard(
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('buddyOnTitle'), style: GsText.body.copyWith(fontWeight: FontWeight.w700, color: tk.text)),
              const SizedBox(height: 2),
              Text(t('buddyOnHint'), style: GsText.small.copyWith(color: tk.textMuted)),
            ])),
            PsIconBtn('edit', tooltip: t('edit'), onTap: () => setState(() => editing = true)),
          ]),
        ),
      if (on) ...[
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: PsSelect<String>(
              value: filter.looking,
              items: {'': t('lookingForAny'), for (final x in ['doubles', 'mixed', 'singles', 'dinner']) x: t('look_$x')},
              onChanged: (v) => setState(() => filter = BuddyFilter(looking: v, level: filter.level)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: PsSelect<String>(
              value: filter.level,
              items: {'': t('anyLevel'), for (final l in Level.values) l.wire: '${l.short} · ${t('lvName_${l.wire}')}'},
              onChanged: (v) => setState(() => filter = BuddyFilter(looking: filter.looking, level: v)),
            ),
          ),
        ]),
        const SizedBox(height: Gs.s3),
        if (buddies == null) const PsSpinner(),
        if (buddies != null && list.isEmpty) EmptyBox(t(c.sel.isNotEmpty ? 'noBuddiesDay' : 'noBuddies'), icon: 'users'),
        for (final u in list) _BuddyCard(u, invOut: invOut, inMyGroup: inGroup.contains(u.id), seeDays: seeDays(u)),
      ],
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
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(2, 12, 2, 6), child: GsSectionTitle(text));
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
    final tk = AppTokens.of(context);
    final label = GsText.formLabel.copyWith(color: tk.textSecondary);
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PsCardTitle(t('playBuddies'), icon: 'users'),
        Text(t('buddyIntro'), style: GsText.body.copyWith(color: tk.textMuted)),
        const SizedBox(height: Gs.s3),
        if (!adult) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: tk.orange.withValues(alpha: .14), borderRadius: BorderRadius.circular(Gs.rMd)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              GsIcon('lock', size: 20, color: tk.orange),
              const SizedBox(width: 10),
              Expanded(child: Text(t(widget.age == null ? 'buddyNeedDob' : 'buddyAdultsOnly'), style: GsText.body.copyWith(color: tk.orange))),
            ]),
          ),
          const SizedBox(height: Gs.s3),
          GsButton(label: t('myProfile'), kind: GsButtonKind.secondary, onPressed: () => context.push('/profile')),
        ] else ...[
          Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('${t('lookingFor')} *', style: label)),
          GsChips(children: [
            for (final x in ['doubles', 'mixed', 'singles', 'dinner']) GsChip(t('look_$x'), selected: looking.contains(x), onTap: () => setState(() => looking.contains(x) ? looking.remove(x) : looking.add(x))),
          ]),
          PsSelect<String>(label: '${t('whoMayInvite')} *', value: who, items: {for (final x in ['groups', 'played', 'anyone']) x: t('invitePolicy_$x')}, onChanged: (v) => setState(() => who = v)),
          PsSelect<String>(label: t('city'), value: city, items: {for (final c in City.all) c: t(City.i18nKey(c))}, onChanged: (v) => setState(() => city = v)),
          GsInput(controller: intro, label: t('shortIntro'), hint: t('shortIntroHint'), inputFormatters: [LengthLimitingTextInputFormatter(120)]),
          Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(t('daysFree'), style: label)),
          GsChips(margin: const EdgeInsets.only(bottom: 4), children: [
            for (final d in [1, 2, 3, 4, 5, 6, 0]) GsChip(weekdayShort(d), selected: days.contains(d), onTap: () => setState(() => days.contains(d) ? days.remove(d) : days.add(d))),
          ]),
          PsHint(t('buddyDaysHint')),
          const SizedBox(height: Gs.s3),
          Row(children: [
            Expanded(child: GsButton(label: from.isEmpty ? t('timeFrom') : from, kind: GsButtonKind.secondary, onPressed: () => _time(true))),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('–', style: GsText.body.copyWith(color: tk.text))),
            Expanded(child: GsButton(label: to.isEmpty ? t('timeTo') : to, kind: GsButtonKind.secondary, onPressed: () => _time(false))),
          ]),
          const SizedBox(height: Gs.s3),
          GsButton(label: t((widget.me?.buddyOn ?? false) ? 'save' : 'buddyTurnOn'), onPressed: () => _save(true)),
          if (widget.me?.buddyOn ?? false) ...[
            const SizedBox(height: Gs.s2),
            GsButton(label: t('buddyTurnOff'), kind: GsButtonKind.secondary, onPressed: () => _save(false)),
          ],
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
    final tk = AppTokens.of(context);
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GsPressable(
          onTap: () => context.push(Routes.userPath(u.id)),
          child: Row(children: [
            (u.avatarUrl ?? '').isEmpty ? GsAvatar(name: u.name, uid: u.id, size: 44) : GsImage(u.avatarUrl, size: 44, radius: 22, placeholder: 'user'),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${u.name}${lvl == null ? '' : ' · ${lvl.short}'}', style: const TextStyle(fontSize: Gs.tMd, fontWeight: FontWeight.w700).copyWith(color: tk.text)),
              if ('${bb['intro'] ?? ''}'.isNotEmpty) Text('${bb['intro']}', style: GsText.small.copyWith(fontSize: 13, color: tk.textSecondary)),
            ])),
          ]),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final x in ((bb['lookingFor'] as List?) ?? const [])) PsTag(t('look_$x')),
          if (days.isNotEmpty) PsTag(days.map(weekdayShort).join(', '), icon: 'calendar'),
          if ('${bb['times'] ?? ''}'.isNotEmpty) PsTag('${bb['times']}', icon: 'clock'),
        ]),
        const SizedBox(height: 10),
        if (pending)
          GsPill(t('inviteSent'), tone: GsPillTone.orange)
        else if (canInvite(u, inMyGroup: inMyGroup, playedTogether: played))
          GsButton(label: t('inviteToPlay'), onPressed: () => showInviteSheet(context, u.id))
        else
          PsHint(t('invitesOnlyKnown')),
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
    final tk = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.only(bottom: Gs.s4), child: Text(t('inviteName', {'name': u?.name ?? ''}), textAlign: TextAlign.center, style: GsText.sheetTitle.copyWith(color: tk.text))),
          PsSelect<String>(
            label: '${t('suggestedGame')} *',
            value: gameId,
            items: {for (final g in games) g.id: '${fmtDate(g.date)} ${g.time} · ${g.courtName}', '': t('pickDateCourt')},
            onChanged: (v) => setState(() => gameId = v),
          ),
          if (custom) ...[
            Row(children: [
              Expanded(
                child: GsButton(
                  kind: GsButtonKind.secondary,
                  label: fmtDate(date),
                  onPressed: () async {
                    final d = await showDatePicker(context: context, initialDate: DateTime.parse(date), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
                    if (d != null) setState(() => date = todayIso(d));
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: GsButton(
                  kind: GsButtonKind.secondary,
                  label: time,
                  onPressed: () async {
                    final r = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(time.substring(0, 2)), minute: int.parse(time.substring(3, 5))));
                    if (r != null) setState(() => time = '${r.hour.toString().padLeft(2, '0')}:${r.minute.toString().padLeft(2, '0')}');
                  },
                ),
              ),
            ]),
            const SizedBox(height: Gs.groupGap),
            CourtPicker(value: court?.id, directory: true, onChanged: (c) => setState(() => court = c)),
          ],
          PsSelect<int>(
            label: t('repeatLabel'),
            value: weeks,
            items: {1: t('repeatNone'), for (final n in [2, 3, 4, 5, 6, 8, 10, 12]) n: '${t('repeatWeekly')} · ${t('repeatTimes', {'n': n})}'},
            onChanged: (v) => setState(() => weeks = v),
          ),
          GsInput(controller: msg, label: t('message'), hint: t('inviteMsgHint'), inputFormatters: [LengthLimitingTextInputFormatter(120)]),
          PsHint(t('inviteSafety')),
          const SizedBox(height: Gs.s3),
          GsButton(
            label: t('inviteToPlay'),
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
    final tk = AppTokens.of(context);
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GsPressable(
          onTap: () => context.push(Routes.userPath(other)),
          child: Row(children: [
            (u?.avatarUrl ?? '').isEmpty ? GsAvatar(name: u?.name ?? '?', uid: other, size: 40) : GsImage(u?.avatarUrl, size: 40, radius: 20, placeholder: 'user'),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(u?.name ?? '?', style: GsText.body.copyWith(fontWeight: FontWeight.w700, color: tk.text)),
              Text('${fmtDate(nextInviteDate(i, today))} ${i.time} · ${i.courtName}${(i.repeatWeeks ?? 1) > 1 ? ' · ${t('repeatWeekly')} ×${i.repeatWeeks}' : ''}', style: GsText.small.copyWith(color: tk.textMuted)),
            ])),
          ]),
        ),
        if (i.message.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('“${i.message}”', style: GsText.small.copyWith(fontSize: 13, color: tk.textSecondary))),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          if (i.status == 'accepted') ...[
            // contact only after both agreed
            if ((u?.phone ?? '').isNotEmpty) ...[
              GsButton(size: GsButtonSize.small, expand: false, kind: GsButtonKind.share, label: 'WhatsApp', onPressed: () => launchUrl(Uri.parse('https://wa.me/${u!.phone.replaceAll(RegExp(r'\D'), '')}'), mode: LaunchMode.externalApplication)),
              GsButton(size: GsButtonSize.small, expand: false, kind: GsButtonKind.secondary, icon: 'phone', label: t('call'), onPressed: () => launchUrl(Uri.parse('tel:${u!.phone}'))),
            ] else
              PsHint(t('noPhoneShared')),
            if (i.gameId != null) GsButton(size: GsButtonSize.small, expand: false, kind: GsButtonKind.secondary, label: t('openGames'), onPressed: () => context.go(Routes.publicPath())),
          ] else if (incoming) ...[
            GsButton(size: GsButtonSize.small, expand: false, label: t('accept'), onPressed: () => runWrite(context, () => repos.invites.patch(i.id, {'status': 'accepted', 'respondedAt': nowMs()}), ok: '${t('accept')} ✔')),
            GsButton(size: GsButtonSize.small, expand: false, kind: GsButtonKind.secondary, label: t('ignore'), onPressed: () => runWrite(context, () => repos.invites.patch(i.id, {'status': 'ignored', 'respondedAt': nowMs()}), ok: '${t('ignore')} ✔')),
          ] else ...[
            // the sender never learns about "Ignore"
            GsPill(t('inviteSent'), tone: GsPillTone.orange),
            GsButton(
              size: GsButtonSize.small,
              expand: false,
              kind: GsButtonKind.secondary,
              label: t('withdraw'),
              onPressed: () async {
                if (await askSheet(context, t('confirmWithdrawInvite'), danger: true, yes: t('confirm')) && context.mounted) {
                  await runWrite(context, () => repos.invites.remove(i.id));
                }
              },
            ),
          ],
        ]),
      ]),
    );
  }
}
