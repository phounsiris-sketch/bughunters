import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/core.dart';
import '../logic/dates.dart';
import '../logic/phone.dart';
import '../logic/profile_logic.dart';
import '../logic/user_stats.dart';
import '../slots.dart';
import '../state/providers.dart';
import '../widgets/gs_widgets.dart';
import '../widgets/level_widgets.dart';
import 'config_screens.dart';
import 'profile_screens.dart';
import 'qr_card.dart' show qrExtras, qrFor;

/// Route `user`: read-only profile of another player (js people.js loadUserProfile)
class UserScreen extends ConsumerWidget {
  const UserScreen({super.key, required this.uid});
  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUidProvider);
    final tk = AppTokens.of(context);
    if (uid == me) {
      // js showUserProfile: my own id opens my profile
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.goNamed(Routes.profile);
      });
      return const CoreSplashScreen();
    }
    final u = ref.watch(usersByIdProvider)[uid] ?? UserDoc(uid, const {});
    final gid = ref.watch(currentGroupIdProvider);
    final sessions = gid == null ? const <SessionDoc>[] : (ref.watch(groupSessionsProvider(gid)).value ?? const <SessionDoc>[]);
    final polls = gid == null ? const <PollDoc>[] : (ref.watch(groupPollsProvider(gid)).value ?? const <PollDoc>[]);
    final group = ref.watch(currentGroupProvider);
    final st = userStats(uid, sessions, polls, roundToUnit: group?.currency.roundTo ?? 1000);
    final members = gid == null ? const <MemberDoc>[] : (ref.watch(groupMembersProvider(gid)).value ?? const <MemberDoc>[]);
    MemberDoc? mem;
    for (final m in members) {
      if (m.uid == uid) mem = m;
    }
    final inMyGroup = u.manual ? u.groupId == gid : (mem?.isActive ?? false);
    final superMe = ref.watch(isSuperAdminProvider);
    bool see(String key) => canSeeField(vis: u.vis, key: key, isSelf: false, sameGroup: inMyGroup);
    final photo = u.avatarUrl;
    final qr = ref.watch(qrProvider(uid)).value;
    final cur = group?.currency.symbol ?? '₭';
    final a = u.about;
    final facts = <(String, Widget)>[];
    void push(String key, String label, Widget? v) {
      if (v != null && see(key)) facts.add((label, v));
    }

    final full = [u.firstName, u.lastName].where((e) => e.isNotEmpty).join(' ');
    final lv = mem?.level;
    if (inMyGroup && lv != null) facts.add((t('groupLevel'), Row(mainAxisSize: MainAxisSize.min, children: [LevelBadge(level: lv), const SizedBox(width: 6), Text(t('lvName_${lv.wire}'))])));
    push('fullName', t('fullName'), full.isEmpty ? null : Text(full));
    final nick = u.raw['nickname'];
    if (nick is String && nick.isNotEmpty) facts.add((t('nickname'), Text(nick)));
    final sl = u.selfLevel;
    push('selfLevel', t('selfLevel'), sl == null ? null : Row(mainAxisSize: MainAxisSize.min, children: [LevelBadge(level: sl), const SizedBox(width: 6), Text(t('lvName_${sl.wire}'))]));
    push('gender', t('gender'), u.gender.isEmpty ? null : Text(t('gender_${u.gender}')));
    final by = a['birthYear'];
    push('age', t('age'), by is num && by > 0 ? Text('${ageFromYear(by.toInt())}') : null);
    final rel = a['relationship'];
    push('relationship', t('relationship'), rel is String && rel.isNotEmpty ? Text(t('rel_$rel')) : null);
    push('hand', t('hand'), u.hand.isEmpty ? null : Text(t('hand_${u.hand}')));
    push('position', t('position'), u.position.isEmpty ? null : Text(t('pos_${u.position}')));
    final courts = ref.watch(courtsProvider).value ?? const <CourtDoc>[];
    final hc = courts.where((c) => c.id == u.homeCourtId).toList();
    push('homeCourtId', t('homeCourt'), hc.isEmpty ? null : Text(hc.first.name));
    final days = u.daysFree.map(int.tryParse).whereType<int>().map(weekdayShort).join(', ');
    final times = u.timeFrom.isEmpty ? '' : (u.timeTo.isEmpty ? u.timeFrom : '${u.timeFrom}–${u.timeTo}');
    push('daysFree', t('daysFree'), days.isEmpty && times.isEmpty ? null : Text('$days${days.isNotEmpty && times.isNotEmpty ? ' · ' : ''}$times'));

    Widget stat(IconData i, Object v, String label) => Expanded(
          child: Container(
            margin: const EdgeInsets.all(3),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(color: tk.card, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: tk.border)),
            child: Column(children: [Icon(i, size: 16, color: tk.accent), Text('$v', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)), Text(label, style: TextStyle(fontSize: 11, color: tk.textMuted), textAlign: TextAlign.center)]),
          ),
        );

    final phone = u.phone;
    return AccountPage(title: u.name, children: [
      GsCard(
        child: Column(children: [
          GestureDetector(onTap: photo == null ? null : () => viewPhoto(context, ref, photo), child: GsAvatar(uid: uid, size: 84, user: u)),
          if (ref.watch(myProfileProvider).value?.blocked.contains(uid) == true)
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(t('youBlocked'), style: TextStyle(color: tk.textMuted, fontSize: 12))),
          const SizedBox(height: 8),
          Text(u.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          u.manual
              ? Chip(label: Text(t('manualPlayer')))
              : PermBadges(member: mem, superAdmin: isSuperAdminEmail(u.email), perms: u.perms),
          if (phone.isNotEmpty && see('phone'))
            Wrap(spacing: 8, children: [
              ActionChip(avatar: const Icon(Icons.phone, size: 14), label: Text(fmtPhone(phone)), onPressed: () => launchUrl(Uri.parse('tel:$phone'))),
              ActionChip(label: const Text('WhatsApp'), onPressed: () => launchUrl(Uri.parse('https://wa.me/${phone.replaceAll(RegExp(r'\D'), '')}'), mode: LaunchMode.externalApplication)),
            ]),
          if (superMe && u.email.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(u.email, style: TextStyle(fontSize: 12, color: tk.textMuted))),
          if (!u.manual && AccountSlots.personMenu != null) AccountSlots.personMenu!(context, uid),
        ]),
      ),
      if (!u.manual && AccountSlots.story != null) AccountSlots.story!(context, uid, false),
      if (facts.isNotEmpty)
        GsCard(
          child: Wrap(spacing: 18, runSpacing: 10, children: [
            for (final f in facts)
              Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(f.$1, style: TextStyle(fontSize: 11, color: tk.textMuted)),
                DefaultTextStyle.merge(style: const TextStyle(fontWeight: FontWeight.w700), child: f.$2),
              ]),
          ]),
        ),
      if (AccountSlots.statsTiles != null && !u.manual) AccountSlots.statsTiles!(context, uid),
      Row(children: [stat(Icons.sports_tennis, st.played, t('playedWord')), stat(Icons.restaurant, st.dinners, t('dinnersWord')), stat(Icons.how_to_vote_outlined, st.joinVotes, t('votedJoin'))]),
      Row(children: [stat(Icons.check_circle_outline, st.showUpText, t('showUp')), stat(Icons.account_balance_wallet_outlined, '${fmtShortNum(st.paid)} $cur', t('paidForGroup')), stat(Icons.receipt_long_outlined, '${fmtShortNum(st.share)} $cur', t('totalSpent'))]),
      const SizedBox(height: 8),
      if (!u.manual && AccountSlots.gear != null) AccountSlots.gear!(context, uid, false),
      GsCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('qrCodes'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          _UserQr(qr: qr),
        ]),
      ),
      GsCard(child: NavRow(icon: Icons.dashboard_outlined, title: t('seeActivity'), hint: t('seeActivityHint'), onTap: () => context.go('/dashboard?tab=activity&user=$uid'))),
      if (superMe && !u.manual && !isSuperAdminEmail(u.email)) GsButton(t('permissions'), kind: 'secondary', icon: Icons.vpn_key_outlined, onPressed: () => showUserPermsSheet(context, ref, u)),
      if (u.manual && ref.watch(canProvider('editConfig'))) GsButton(t('editDetails'), kind: 'secondary', icon: Icons.edit_outlined, onPressed: () => showPlayerSheet(context, ref, u)),
    ]);
  }
}

class _UserQr extends ConsumerWidget {
  const _UserQr({required this.qr});
  final QrDoc? qr;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tk = AppTokens.of(context);
    final main = qrFor(qr, null);
    final labels = {'court': t('court'), 'shuttle': t('shuttlecocks'), 'dinner': t('dinnerAndOther')};
    final items = <(String, String)>[if (main != null) (main, t('qrMainShort')), for (final x in qrExtras(qr)) (x.url, labels[x.type] ?? x.type)];
    if (items.isEmpty) return Text(t('noQr'), style: TextStyle(fontSize: 13, color: tk.textMuted));
    return Wrap(spacing: 12, runSpacing: 12, children: [
      for (final it in items)
        GestureDetector(
          onTap: () => viewPhoto(context, ref, it.$1),
          child: Column(children: [
            SizedBox(
              width: 110,
              height: 110,
              child: ref.watch(imageBytesProvider(it.$1)).when(data: (b) => b == null ? const SizedBox.shrink() : Image.memory(b, fit: BoxFit.cover), loading: () => const SizedBox.shrink(), error: (_, _) => const SizedBox.shrink()),
            ),
            Text(it.$2, style: const TextStyle(fontSize: 12)),
          ]),
        ),
    ]);
  }
}
