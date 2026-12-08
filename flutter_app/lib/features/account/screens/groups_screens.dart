import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/core.dart';
import '../data/account_service.dart';
import '../data/photo_picker.dart';
import '../logic/group_logic.dart';
import '../logic/image_logic.dart';
import '../state/providers.dart';
import '../widgets/gs_widgets.dart';
import '../widgets/level_widgets.dart';
import 'groups_flow.dart';

/// Base address used in invite links (set by the integration if the app has a web address)
const String inviteBaseUrl = String.fromEnvironment('GS_APP_URL', defaultValue: 'https://godsmash.app');

bool isGroupAdminMe(WidgetRef ref) {
  if (ref.watch(isSuperAdminProvider)) return true;
  final m = ref.watch(currentMemberProvider);
  return m != null && m.isActive && m.role.isAdmin;
}

// ================================================================ my groups

class GroupsScreen extends ConsumerWidget {
  const GroupsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tk = AppTokens.of(context);
    final ms = ref.watch(myMembershipsProvider).value ?? const <MemberDoc>[];
    final info = ref.watch(myGroupsInfoProvider);
    final cur = ref.watch(currentGroupIdProvider);
    final anyActive = ms.any((m) => m.isActive);
    return AccountPage(
      title: t('yourGroups'),
      children: [
        if (!anyActive)
          GsCard(
            child: Column(children: [
              Icon(Icons.groups_outlined, size: 40, color: tk.accent),
              const SizedBox(height: 8),
              Text(t('welcomeGroupsTitle'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(t('welcomeGroupsText'), textAlign: TextAlign.center, style: TextStyle(color: tk.textSecondary)),
            ]),
          ),
        if (ms.isNotEmpty) ...[
          SectionTitle(t('yourGroups')),
          GsCard(
            child: Column(children: [
              for (final m in ms)
                ListTile(
                  key: ValueKey('group_${m.gid}'),
                  contentPadding: EdgeInsets.zero,
                  leading: GroupLogo(group: info[m.gid], size: 36),
                  title: Text(info[m.gid]?.name ?? m.gid, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(m.isActive ? t('role_${m.role.wire}') : t('requestPending')),
                  trailing: m.isActive
                      ? (m.gid == cur ? Icon(Icons.check, color: tk.accent) : TextButton(onPressed: () => switchGroup(ref, m.gid), child: Text(t('open'))))
                      : TextButton(
                          onPressed: () async {
                            if (!await askYes(context, t('confirmCancelRequest'), danger: true)) return;
                            try {
                              await ref.read(accountServiceProvider).removeMemberDoc(m.id);
                            } catch (e) {
                              if (context.mounted) gsToast(context, permError(e));
                            }
                          },
                          child: Text(t('cancel'))),
                ),
            ]),
          ),
        ],
        GsCard(child: NavRow(icon: Icons.groups_outlined, title: t('createGroup'), hint: t('createGroupHint'), onTap: () => context.goNamed(Routes.groupCreate))),
        GsCard(child: NavRow(icon: Icons.link, title: t('joinWithLink'), hint: t('joinWithLinkHint'), onTap: () => showJoinByLink(context, ref))),
        GsCard(child: NavRow(icon: Icons.public, title: t('findGroup'), hint: t('findGroupHint'), onTap: () => context.go(Routes.publicPath(tab: 'groups')))),
      ],
    );
  }
}

// ================================================================ the group form (create + settings)

class GroupFormCard extends StatefulWidget {
  const GroupFormCard({super.key, required this.form, required this.saveLabel, required this.onSubmit});
  final GroupForm form;
  final String saveLabel;
  final Future<void> Function(GroupForm f) onSubmit;
  @override
  State<GroupFormCard> createState() => _GroupFormCardState();
}

class _GroupFormCardState extends State<GroupFormCard> {
  late final _name = TextEditingController(text: widget.form.name);
  late final _desc = TextEditingController(text: widget.form.description);
  bool _more = false;
  bool _busy = false;

  GroupForm get f => widget.form;

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _pickTime(bool from) async {
    final cur = from ? f.usualTime : f.usualTimeTo;
    final parts = cur.split(':');
    final init = parts.length == 2 ? TimeOfDay(hour: int.tryParse(parts[0]) ?? 18, minute: int.tryParse(parts[1]) ?? 0) : const TimeOfDay(hour: 18, minute: 0);
    final r = await showTimePicker(context: context, initialTime: init);
    if (r == null) return;
    final s = '${r.hour.toString().padLeft(2, '0')}:${r.minute.toString().padLeft(2, '0')}';
    setState(() => from ? f.usualTime = s : f.usualTimeTo = s);
  }

  @override
  Widget build(BuildContext context) {
    f.normalise();
    final joinOpts = f.type == 'public' ? [('ask', t('joinAsk')), ('open', t('joinOpen'))] : [('invite', t('joinInvite'))];
    final tk = AppTokens.of(context);
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FormGroup(label: '${t('groupName')} *', child: GsField(key: const ValueKey('gfName'), controller: _name, maxLength: 40, onChanged: (v) => f.name = v)),
        FormGroup(
          label: '${t('groupType')} *',
          hint: t(f.type == 'public' ? 'groupPublicHint' : 'groupPrivateHint'),
          child: Seg<String>(options: [('private', t('groupPrivate')), ('public', t('groupPublic'))], value: f.type, onChanged: (v) => setState(() => f.setType(v))),
        ),
        FormGroup(label: '${t('whoCanJoin')} *', child: Seg<String>(options: joinOpts, value: f.joinMode, onChanged: (v) => setState(() => f.joinMode = v))),
        FormGroup(
          label: '${t('city')} *',
          child: DropdownButtonFormField<String>(
            initialValue: City.all.contains(City.norm(f.city)) ? City.norm(f.city) : 'Vientiane',
            isExpanded: true,
            items: [for (final c in City.all) DropdownMenuItem(value: c, child: Text(t(City.i18nKey(c))))],
            onChanged: (v) => setState(() => f.city = v ?? f.city),
          ),
        ),
        FormGroup(
          label: '${t('currency')} *',
          child: Seg<String>(options: const [('LAK', 'LAK ₭'), ('THB', 'THB ฿'), ('USD', r'USD $')], value: f.currency, onChanged: (v) => setState(() => f.currency = v)),
        ),
        FormGroup(
          label: t('minPlayersLabel'),
          child: Row(children: [
            IconButton(onPressed: () => setState(() => f.minPlayers = (f.minPlayers - 1).clamp(2, 30)), icon: const Icon(Icons.remove_circle_outline)),
            Text('${f.minPlayers}', key: const ValueKey('minPlayers'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            IconButton(onPressed: () => setState(() => f.minPlayers = (f.minPlayers + 1).clamp(2, 30)), icon: const Icon(Icons.add_circle_outline)),
          ]),
        ),
        FormGroup(
          label: t('maxPointsLabel'),
          hint: t('maxPointsHint'),
          child: Seg<String>(options: [('31', t('maxPoints31')), ('30', t('maxPoints30'))], value: f.maxPoints, onChanged: (v) => setState(() => f.maxPoints = v)),
        ),
        FormGroup(label: t('groupDescription'), child: GsField(controller: _desc, maxLength: 200, maxLines: 2, hint: t('groupDescriptionHint'), onChanged: (v) => f.description = v)),
        FormGroup(label: t('language'), child: Seg<String>(options: const [('la', 'ລາວ'), ('en', 'English')], value: f.lang, onChanged: (v) => setState(() => f.lang = v))),
        InkWell(
          onTap: () => setState(() => _more = !_more),
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Row(children: [Expanded(child: Text(t('moreDetails'), style: TextStyle(fontWeight: FontWeight.w700, color: tk.accent))), Icon(_more ? Icons.expand_less : Icons.expand_more, color: tk.accent)])),
        ),
        if (_more) ...[
          FormGroup(
            label: t('usualDays'),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final d in [1, 2, 3, 4, 5, 6, 0])
                FilterChip(
                  label: Text(_weekday(d)),
                  selected: f.usualDays.contains(d),
                  onSelected: (_) => setState(() => f.usualDays.contains(d) ? f.usualDays.remove(d) : f.usualDays.add(d)),
                ),
            ]),
          ),
          FormGroup(
            label: t('usualTime'),
            child: Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => _pickTime(true), child: Text(f.usualTime.isEmpty ? t('timeFrom') : f.usualTime))),
              const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('–')),
              Expanded(child: OutlinedButton(onPressed: () => _pickTime(false), child: Text(f.usualTimeTo.isEmpty ? t('timeTo') : f.usualTimeTo))),
            ]),
          ),
        ],
        GsButton(widget.saveLabel, onPressed: _busy
            ? null
            : () async {
                final err = f.validate();
                if (err != null) {
                  gsToast(context, t(err));
                  return;
                }
                setState(() => _busy = true);
                try {
                  await widget.onSubmit(f);
                } finally {
                  if (mounted) setState(() => _busy = false);
                }
              }),
      ]),
    );
  }

  static String _weekday(int d) => t('wd_$d').startsWith('wd_') ? const ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][d] : t('wd_$d');
}

// ================================================================ create

class GroupCreateScreen extends ConsumerStatefulWidget {
  const GroupCreateScreen({super.key});
  @override
  ConsumerState<GroupCreateScreen> createState() => _GroupCreateScreenState();
}

class _GroupCreateScreenState extends ConsumerState<GroupCreateScreen> {
  late final GroupForm _form = GroupForm(lang: I18n.instance.lang == 'la' ? 'la' : 'en');

  Future<void> _submit(GroupForm f) async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    try {
      final gid = await ref.read(accountServiceProvider).createGroup(form: f, uid: uid);
      if (!mounted) return;
      gsToast(context, '${t('groupCreated')} ✔');
      switchGroup(ref, gid);
      context.goNamed(Routes.groupSettings);
    } catch (e) {
      if (mounted) gsToast(context, permError(e));
    }
  }

  @override
  Widget build(BuildContext context) => AccountPage(title: t('createGroup'), children: [GroupFormCard(form: _form, saveLabel: t('createGroup'), onSubmit: _submit)]);
}

// ================================================================ group settings

class GroupSettingsScreen extends ConsumerWidget {
  const GroupSettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = ref.watch(currentGroupProvider);
    final gid = ref.watch(currentGroupIdProvider);
    if (g == null || gid == null) return AccountPage(title: t('groupSettings'), children: const []);
    final admin = isGroupAdminMe(ref);
    final uid = ref.watch(currentUidProvider);
    final owner = canDeleteGroup(g: g, uid: uid, superAdmin: ref.watch(isSuperAdminProvider));
    final tk = AppTokens.of(context);
    return AccountPage(title: t('groupSettings'), children: [
      GroupManageRows(group: g),
      if (admin) _LogoCard(group: g),
      if (admin || !g.adminOnlyInvite) InviteCard(group: g, admin: admin) else GsCard(child: Row(children: [Icon(Icons.lock_outline, size: 16, color: tk.textMuted), const SizedBox(width: 8), Text(t('adminsOnly'))])),
      if (admin) ...[
        SectionTitle(t('groupDetails')),
        GroupFormCard(
          key: ValueKey('form_${g.id}'),
          form: GroupForm.from(g),
          saveLabel: t('save'),
          onSubmit: (f) async {
            try {
              await ref.read(accountServiceProvider).saveGroup(gid, f);
              if (context.mounted) gsToast(context, '${t('save')} ✔');
            } catch (e) {
              if (context.mounted) gsToast(context, permError(e));
            }
          },
        ),
      ],
      if (owner) ...[
        SectionTitle(t('dangerZone'), danger: true),
        GsCard(
          danger: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('deleteGroupHint'), style: TextStyle(fontSize: 12, color: tk.textMuted)),
            const SizedBox(height: 10),
            GsButton(t('deleteGroup'), kind: 'danger', icon: Icons.delete_outline, onPressed: () => _deleteGroup(context, ref, g)),
          ]),
        ),
      ],
    ]);
  }

  Future<void> _deleteGroup(BuildContext context, WidgetRef ref, GroupDoc g) async {
    // js askConfirm kind danger with type-the-name
    final typed = await askText(context, title: t('deleteGroupConfirm', {'name': g.name}), hint: g.name, yes: t('delete'));
    if (typed == null || typed != g.name || !context.mounted) return;
    gsToast(context, t('deletingGroup'));
    try {
      await ref.read(accountServiceProvider).deleteGroup(g.id);
      if (!context.mounted) return;
      gsToast(context, '${t('groupDeleted', {'name': g.name})} ✔');
      switchGroup(ref, null);
      context.goNamed(Routes.settings);
    } catch (e) {
      if (context.mounted) gsToast(context, permError(e));
    }
  }
}

/// js _groupManageHtml: the group's own pages in one list
class GroupManageRows extends ConsumerWidget {
  const GroupManageRows({super.key, required this.group});
  final GroupDoc group;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final admin = isGroupAdminMe(ref);
    final cfg = ref.watch(canProvider('editConfig'));
    final members = ref.watch(groupMembersProvider(group.id)).value ?? const <MemberDoc>[];
    final pending = members.where((m) => m.status == 'pending').length;
    return GsCard(
      child: Column(children: [
        NavRow(icon: Icons.vpn_key_outlined, title: t('members'), hint: t('membersHint'), badge: admin ? pending : null, onTap: () => context.goNamed(Routes.groupMembers)),
        NavRow(icon: Icons.stadium_outlined, title: t('courtsAndPrices'), hint: t('courtsAndPricesHint'), onTap: () => context.goNamed(Routes.config, pathParameters: {'tab': 'courts'})),
        NavRow(icon: Icons.sports_tennis, title: t('tabShuttle'), hint: t('shuttleHint'), onTap: () => context.goNamed(Routes.config, pathParameters: {'tab': 'shuttle'})),
        NavRow(icon: Icons.person_add_alt, title: t('tabPlayers'), hint: t('manualPlayersHint'), onTap: () => context.goNamed(Routes.config, pathParameters: {'tab': 'players'})),
        if (cfg) NavRow(icon: Icons.qr_code_2, title: t('tabPlayersQr'), hint: t('playersQrHint'), onTap: () => context.goNamed(Routes.config, pathParameters: {'tab': 'qr'})),
        NavRow(icon: Icons.calculate_outlined, title: t('tabGeneral'), hint: t('generalHint'), onTap: () => context.goNamed(Routes.config, pathParameters: {'tab': 'general'})),
      ]),
    );
  }
}

class _LogoCard extends ConsumerWidget {
  const _LogoCard({required this.group});
  final GroupDoc group;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tk = AppTokens.of(context);
    return GsCard(
      child: Row(children: [
        GroupLogo(group: group, size: 64),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('groupLogo'), style: const TextStyle(fontWeight: FontWeight.w700)),
          Text(t('groupLogoHint'), style: TextStyle(fontSize: 12, color: tk.textMuted)),
          Row(children: [
            TextButton.icon(
              onPressed: () async {
                final bytes = await ref.read(photoPickerProvider).pick();
                final uid = ref.read(currentUidProvider);
                if (bytes == null || uid == null) return;
                try {
                  final ref0 = await ref.read(accountServiceProvider).saveImage(resizeToDataUrl(bytes, 256), 'group', uid);
                  await ref.read(accountServiceProvider).setGroupLogo(group.id, ref0);
                  if (context.mounted) gsToast(context, '${t('save')} ✔');
                } catch (e) {
                  if (context.mounted) gsToast(context, permError(e));
                }
              },
              icon: const Icon(Icons.photo_camera_outlined, size: 16),
              label: Text(t('changePhoto')),
            ),
            if (group.logo != null)
              TextButton(
                onPressed: () async {
                  if (!await askYes(context, t('confirmRemovePhoto'), danger: true)) return;
                  try {
                    await ref.read(accountServiceProvider).setGroupLogo(group.id, null);
                  } catch (e) {
                    if (context.mounted) gsToast(context, permError(e));
                  }
                },
                child: Text(t('removePhoto'), style: TextStyle(color: tk.red)),
              ),
          ]),
        ])),
      ]),
    );
  }
}

/// js _renderInviteBox: link, QR, share, reset code, "members may invite"
class InviteCard extends ConsumerWidget {
  const InviteCard({super.key, required this.group, required this.admin});
  final GroupDoc group;
  final bool admin;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tk = AppTokens.of(context);
    final secret = ref.watch(groupSecretProvider(group.id));
    final code = secret.value?.inviteCode;
    final link = code == null || code.isEmpty ? '' : inviteLink(inviteBaseUrl, group.id, code);
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Icon(Icons.link, size: 16, color: tk.accent), const SizedBox(width: 6), Text(t('inviteLink'), style: const TextStyle(fontWeight: FontWeight.w800))]),
        const SizedBox(height: 4),
        Text(t('inviteLinkHint'), style: TextStyle(fontSize: 12, color: tk.textMuted)),
        const SizedBox(height: 10),
        if (secret.isLoading) Center(child: Text(t('loading')))
        else if (code == null || code.isEmpty) Row(children: [Icon(Icons.lock_outline, size: 14, color: tk.textMuted), const SizedBox(width: 6), Text(t('adminsOnly'))])
        else ...[
          Center(child: Container(color: Colors.white, padding: const EdgeInsets.all(8), child: QrImageView(key: const ValueKey('inviteQr'), data: link, size: 180))),
          const SizedBox(height: 10),
          SelectableText(link, key: const ValueKey('inviteLink')),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: GsButton(t('shareInvite'), icon: Icons.share, onPressed: () async {
                final text = '${t('inviteGroupMessage', {'name': group.name})}\n$link';
                try {
                  await SharePlus.instance.share(ShareParams(text: text, title: group.name));
                } catch (_) {
                  await Clipboard.setData(ClipboardData(text: text));
                  if (context.mounted) gsToast(context, t('copied'));
                }
              }),
            ),
            if (admin) ...[
              const SizedBox(width: 8),
              Expanded(
                child: GsButton(t('resetCode'), kind: 'secondary', onPressed: () async {
                  if (!await askYes(context, t('resetCodeConfirm'), danger: true)) return;
                  try {
                    await ref.read(accountServiceProvider).resetInviteCode(group.id, newInviteCode());
                    ref.invalidate(groupSecretProvider(group.id));
                    if (context.mounted) gsToast(context, '${t('resetCode')} ✔');
                  } catch (e) {
                    if (context.mounted) gsToast(context, permError(e));
                  }
                }),
              ),
            ],
          ]),
          if (admin)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(t('membersMayInvite'), style: const TextStyle(fontSize: 13)),
              value: !group.adminOnlyInvite,
              onChanged: (on) async {
                try {
                  await ref.read(accountServiceProvider).setMembersMayInvite(group.id, on);
                  if (context.mounted) gsToast(context, t(on ? 'membersInviteOn' : 'membersInviteOff'));
                } catch (e) {
                  if (context.mounted) gsToast(context, permError(e));
                }
              },
            ),
        ],
      ]),
    );
  }
}

// ================================================================ members

class GroupMembersScreen extends ConsumerWidget {
  const GroupMembersScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gid = ref.watch(currentGroupIdProvider);
    if (gid == null) return AccountPage(title: t('members'), children: const []);
    final admin = isGroupAdminMe(ref);
    final meUid = ref.watch(currentUidProvider);
    final myRole = ref.watch(currentMemberProvider)?.role;
    final users = ref.watch(usersByIdProvider);
    final all = ref.watch(groupMembersProvider(gid)).value ?? const <MemberDoc>[];
    String nameOf(String uid) => users[uid]?.name ?? uid;
    final pending = all.where((m) => m.status == 'pending').toList();
    final active = all.where((m) => m.status == 'active').toList()
      ..sort((a, b) {
        final r = memberRank(a.role.wire).compareTo(memberRank(b.role.wire));
        return r != 0 ? r : nameOf(a.uid).toLowerCase().compareTo(nameOf(b.uid).toLowerCase());
      });
    final tk = AppTokens.of(context);
    return AccountPage(title: t('members'), children: [
      if (admin && pending.isNotEmpty) ...[
        SectionTitle('${t('joinRequests')} (${pending.length})'),
        GsCard(
          child: Column(children: [
            for (final m in pending)
              ListTile(
                key: ValueKey('pending_${m.uid}'),
                contentPadding: EdgeInsets.zero,
                leading: GsAvatar(uid: m.uid, size: 34),
                title: Row(children: [Flexible(child: Text(nameOf(m.uid), style: const TextStyle(fontWeight: FontWeight.w700))), const SizedBox(width: 6), LevelBadge(level: m.level ?? users[m.uid]?.selfLevel)]),
                subtitle: m.message.isEmpty ? null : Text('“${m.message}”'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  TextButton(
                    onPressed: () async {
                      if (!await askYes(context, t('confirmApproveMember', {'name': nameOf(m.uid)}), yes: t('approve'))) return;
                      try {
                        await ref.read(accountServiceProvider).approveMember(m.id, meUid ?? '');
                        if (context.mounted) gsToast(context, '${t('approve')} ✔');
                      } catch (e) {
                        if (context.mounted) gsToast(context, permError(e));
                      }
                    },
                    child: Text(t('approve')),
                  ),
                  TextButton(
                    onPressed: () async {
                      if (!await askYes(context, t('confirmDeclineRequest', {'name': nameOf(m.uid)}), yes: t('decline'), danger: true)) return;
                      try {
                        await ref.read(accountServiceProvider).removeMemberDoc(m.id);
                        if (context.mounted) gsToast(context, '${t('decline')} ✔');
                      } catch (e) {
                        if (context.mounted) gsToast(context, permError(e));
                      }
                    },
                    child: Text(t('decline'), style: TextStyle(color: tk.red)),
                  ),
                ]),
              ),
          ]),
        ),
      ],
      SectionTitle('${t('members')} (${active.length})'),
      GsCard(
        child: Column(children: [
          for (final m in active)
            ListTile(
              key: ValueKey('member_${m.uid}'),
              contentPadding: EdgeInsets.zero,
              leading: GsAvatar(uid: m.uid, size: 34),
              onTap: () => context.goNamed(Routes.user, pathParameters: {'uid': m.uid}),
              title: Row(children: [
                Flexible(child: Text(nameOf(m.uid), style: const TextStyle(fontWeight: FontWeight.w700))),
                if (m.uid == meUid) Text(' (${t('you')})', style: TextStyle(fontSize: 12, color: tk.accent)),
                const SizedBox(width: 6),
                LevelBadge(level: m.level ?? users[m.uid]?.selfLevel),
              ]),
              subtitle: MemberBadges(member: m),
              trailing: admin && m.role != Role.owner && m.uid != meUid
                  ? IconButton(icon: const Icon(Icons.vpn_key_outlined, size: 18), tooltip: t('permissions'), onPressed: () => showMemberSheet(context, ref, m, nameOf(m.uid)))
                  : null,
            ),
        ]),
      ),
      if (myRole != null && myRole != Role.owner)
        GsButton(t('leaveGroup'), kind: 'danger', onPressed: () async {
          final m = ref.read(currentMemberProvider);
          final g = ref.read(currentGroupProvider);
          if (m == null) return;
          if (!await askYes(context, t('leaveGroupConfirm', {'name': g?.name ?? ''}), danger: true)) return;
          try {
            await ref.read(accountServiceProvider).removeMemberDoc(m.id);
            switchGroup(ref, null);
          } catch (e) {
            if (context.mounted) gsToast(context, permError(e));
          }
        }),
    ]);
  }
}

/// js memberBadges: role + rights
class MemberBadges extends StatelessWidget {
  const MemberBadges({super.key, required this.member});
  final MemberDoc member;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    Widget chip(String text, {bool strong = false}) => Container(
          margin: const EdgeInsets.only(right: 4, top: 2),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(color: strong ? tk.primary.withValues(alpha: .18) : tk.chipBg, borderRadius: BorderRadius.circular(8)),
          child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: strong ? tk.accent : tk.textSecondary)),
        );
    if (member.role == Role.owner) return Wrap(children: [chip(t('role_owner'), strong: true)]);
    if (member.role == Role.admin) return Wrap(children: [chip(t('role_admin'), strong: true)]);
    final on = [for (final k in permissionKeys) if (member.perms[k] == true) k];
    if (on.isEmpty) return Wrap(children: [chip(t('roleMember'))]);
    return Wrap(children: [for (final k in on) chip(t('perm_$k'), strong: true)]);
  }
}

/// js showMemberModal: role, group level, the four rights, remove
Future<void> showMemberSheet(BuildContext context, WidgetRef ref, MemberDoc m, String name) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => _MemberSheet(member: m, name: name, parentRef: ref, parentContext: context),
    );

class _MemberSheet extends StatefulWidget {
  const _MemberSheet({required this.member, required this.name, required this.parentRef, required this.parentContext});
  final MemberDoc member;
  final String name;
  final WidgetRef parentRef;
  final BuildContext parentContext;
  @override
  State<_MemberSheet> createState() => _MemberSheetState();
}

class _MemberSheetState extends State<_MemberSheet> {
  late String _role = widget.member.role == Role.admin ? 'admin' : 'member';
  late Level? _level = widget.member.level ?? widget.parentRef.read(usersByIdProvider)[widget.member.uid]?.selfLevel;
  late final Map<String, bool> _perms = {for (final k in permissionKeys) k: widget.member.perms[k] == true};

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final svc = widget.parentRef.read(accountServiceProvider);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${t('permissions')} - ${widget.name}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          const SizedBox(height: 12),
          FormGroup(label: t('role'), hint: t('roleAdminHint'), child: Seg<String>(options: [('member', t('role_member')), ('admin', t('role_admin'))], value: _role, onChanged: (v) => setState(() => _role = v))),
          FormGroup(label: t('groupLevel'), child: LevelPicker(selected: _level, onChanged: (l) => setState(() => _level = l))),
          for (final k in permissionKeys)
            CheckboxListTile(
              key: ValueKey('perm_$k'),
              contentPadding: EdgeInsets.zero,
              value: _perms[k],
              onChanged: (v) => setState(() => _perms[k] = v == true),
              title: Text(t('perm_$k'), style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(t('permDesc_$k'), style: TextStyle(fontSize: 12, color: tk.textMuted)),
            ),
          const SizedBox(height: 8),
          GsButton(t('save'), onPressed: () async {
            try {
              await svc.updateMember(widget.member.id, memberEditFields(role: _role, perms: _perms, level: _level?.wire));
              if (context.mounted) {
                Navigator.pop(context);
                gsToast(widget.parentContext, '${t('save')} ✔');
              }
            } catch (e) {
              if (context.mounted) gsToast(context, permError(e));
            }
          }),
          const SizedBox(height: 8),
          GsButton(t('removeMember'), kind: 'danger', onPressed: () async {
            if (!await askYes(context, t('removeMemberConfirm', {'name': widget.name}), yes: t('removeMember'), danger: true)) return;
            try {
              await svc.removeMemberDoc(widget.member.id);
              if (context.mounted) Navigator.pop(context);
            } catch (e) {
              if (context.mounted) gsToast(context, permError(e));
            }
          }),
        ]),
      ),
    );
  }
}
