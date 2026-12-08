import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/core.dart';
import '../data/account_service.dart';
import '../data/photo_picker.dart';
import '../logic/dates.dart';
import '../logic/group_logic.dart';
import '../logic/image_logic.dart';
import '../state/providers.dart';
import '../../../core/ui/ui.dart';
import '../widgets/account_widgets.dart';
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
      showTitle: false,
      children: [
        if (!anyActive) GsCard(child: GsEmpty(title: t('welcomeGroupsTitle'), text: t('welcomeGroupsText'), icon: 'users')),
        if (ms.isNotEmpty) ...[
          SettingsSection(t('yourGroups')),
          GsCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(children: [
              for (var i = 0; i < ms.length; i++)
                GsListRow(
                  key: ValueKey('group_${ms[i].gid}'),
                  plain: true,
                  last: i == ms.length - 1,
                  leading: GroupLogo(group: info[ms[i].gid], size: 40),
                  title: info[ms[i].gid]?.name ?? ms[i].gid,
                  subtitle: ms[i].isActive ? t('role_${ms[i].role.wire}') : t('requestPending'),
                  trailing: ms[i].isActive
                      ? (ms[i].gid == cur
                          ? GsIcon('check', size: 22, color: tk.accent)
                          : GsButton(label: t('open'), kind: GsButtonKind.secondary, size: GsButtonSize.small, expand: false, onPressed: () => switchGroup(ref, ms[i].gid)))
                      : GsButton(
                          label: t('cancel'),
                          kind: GsButtonKind.ghost,
                          size: GsButtonSize.small,
                          expand: false,
                          onPressed: () async {
                            if (!await askYes(context, t('confirmCancelRequest'), danger: true)) return;
                            try {
                              await ref.read(accountServiceProvider).removeMemberDoc(ms[i].id);
                            } catch (e) {
                              if (context.mounted) gsToast(context, permError(e));
                            }
                          }),
                ),
            ]),
          ),
        ],
        NavCard(rows: [NavRow(icon: 'users', title: t('createGroup'), hint: t('createGroupHint'), onTap: () => context.goNamed(Routes.groupCreate))]),
        NavCard(rows: [NavRow(icon: 'link', title: t('joinWithLink'), hint: t('joinWithLinkHint'), onTap: () => showJoinByLink(context, ref))]),
        NavCard(rows: [NavRow(icon: 'globe', title: t('findGroup'), hint: t('findGroupHint'), onTap: () => context.go(Routes.publicPath(tab: 'groups')))]),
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
    final joinOpts = f.type == 'public' ? {'ask': t('joinAsk'), 'open': t('joinOpen')} : {'invite': t('joinInvite')};
    final tk = AppTokens.of(context);
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AccountField(key: const ValueKey('gfName'), label: '${t('groupName')} *', controller: _name, maxLength: 40, onChanged: (v) => f.name = v),
        FormGroup(
          label: '${t('groupType')} *',
          hint: t(f.type == 'public' ? 'groupPublicHint' : 'groupPrivateHint'),
          child: GsSegmented<String>(options: {'private': t('groupPrivate'), 'public': t('groupPublic')}, value: f.type, onChanged: (v) => setState(() => f.setType(v))),
        ),
        FormGroup(label: '${t('whoCanJoin')} *', child: GsSegmented<String>(options: joinOpts, value: f.joinMode, onChanged: (v) => setState(() => f.joinMode = v))),
        FormGroup(
          label: '${t('city')} *',
          child: DropdownButtonFormField<String>(
            key: ValueKey('city_${f.city}'),
            initialValue: City.all.contains(City.norm(f.city)) ? City.norm(f.city) : 'Vientiane',
            isExpanded: true,
            items: [for (final c in City.all) DropdownMenuItem(value: c, child: Text(t(City.i18nKey(c))))],
            onChanged: (v) => setState(() => f.city = v ?? f.city),
          ),
        ),
        FormGroup(
          label: '${t('currency')} *',
          child: GsSegmented<String>(options: const {'LAK': 'LAK ₭', 'THB': 'THB ฿', 'USD': r'USD $'}, value: f.currency, onChanged: (v) => setState(() => f.currency = v)),
        ),
        FormGroup(
          label: t('minPlayersLabel'),
          child: Align(
            alignment: Alignment.centerLeft,
            child: GsStepper(key: const ValueKey('minPlayers'), value: f.minPlayers, min: 2, max: 30, onChanged: (v) => setState(() => f.minPlayers = v)),
          ),
        ),
        FormGroup(
          label: t('maxPointsLabel'),
          hint: t('maxPointsHint'),
          child: GsSegmented<String>(options: {'31': t('maxPoints31'), '30': t('maxPoints30')}, value: f.maxPoints, onChanged: (v) => setState(() => f.maxPoints = v)),
        ),
        AccountField(label: t('groupDescription'), controller: _desc, maxLength: 200, maxLines: 2, hint: t('groupDescriptionHint'), onChanged: (v) => f.description = v),
        FormGroup(label: t('language'), child: GsSegmented<String>(options: const {'la': 'ລາວ', 'en': 'English'}, value: f.lang, onChanged: (v) => setState(() => f.lang = v))),
        GsPressable(
          onTap: () => setState(() => _more = !_more),
          child: Padding(
            padding: const EdgeInsets.only(bottom: Gs.groupGap),
            child: Row(children: [
              Expanded(child: Text(t('moreDetails'), style: GsText.btn.copyWith(fontSize: Gs.tSm, color: tk.accentText(Theme.of(context).brightness)))),
              AnimatedRotation(turns: _more ? .25 : 0, duration: Gs.dur, child: GsIcon('chevron', size: 18, color: tk.textDim)),
            ]),
          ),
        ),
        if (_more) ...[
          FormGroup(
            label: t('usualDays'),
            child: GsChips(margin: EdgeInsets.zero, children: [
              for (final d in [1, 2, 3, 4, 5, 6, 0])
                GsChip(_weekday(d), selected: f.usualDays.contains(d), onTap: () => setState(() => f.usualDays.contains(d) ? f.usualDays.remove(d) : f.usualDays.add(d))),
            ]),
          ),
          FormGroup(
            label: t('usualTime'),
            child: Row(children: [
              Expanded(child: GsButton(label: f.usualTime.isEmpty ? t('timeFrom') : f.usualTime, kind: GsButtonKind.secondary, onPressed: () => _pickTime(true))),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('–', style: TextStyle(color: tk.textMuted))),
              Expanded(child: GsButton(label: f.usualTimeTo.isEmpty ? t('timeTo') : f.usualTimeTo, kind: GsButtonKind.secondary, onPressed: () => _pickTime(false))),
            ]),
          ),
        ],
        GsButton(label: widget.saveLabel, loading: _busy, onPressed: _busy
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

  static String _weekday(int d) => weekdayShort(d);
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
  Widget build(BuildContext context) => AccountPage(title: t('createGroup'), icon: 'users', crumb: t('yourGroups'), onCrumb: () => context.goNamed(Routes.groups), children: [GroupFormCard(form: _form, saveLabel: t('createGroup'), onSubmit: _submit)]);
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
    return AccountPage(title: t('groupSettings'), crumb: t('navSettings'), onCrumb: () => context.goNamed(Routes.settings), showTitle: false, children: [
      GroupManageRows(group: g),
      if (admin) _LogoCard(group: g),
      if (admin || !g.adminOnlyInvite) InviteCard(group: g, admin: admin) else GsCard(child: Row(children: [GsIcon('lock', size: 18, color: tk.textMuted), const SizedBox(width: 8), Text(t('adminsOnly'), style: GsText.body.copyWith(color: tk.textSecondary))])),
      if (admin) ...[
        GsSectionTitle(t('groupDetails')),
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
        GsSectionTitle(t('dangerZone')),
        GsCard(
          borderColor: tk.red.withValues(alpha: .5),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(t('deleteGroupHint'), style: GsText.small.copyWith(color: tk.textMuted))),
            GsButton(label: t('deleteGroup'), kind: GsButtonKind.danger, icon: 'trash', onPressed: () => _deleteGroup(context, ref, g)),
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
    return NavCard(rows: [
      NavRow(icon: 'key', title: t('members'), hint: t('membersHint'), badge: admin ? pending : null, onTap: () => context.goNamed(Routes.groupMembers)),
      NavRow(icon: 'shuttle', title: t('courtsAndPrices'), hint: t('courtsAndPricesHint'), onTap: () => context.goNamed(Routes.config, pathParameters: {'tab': 'courts'})),
      NavRow(icon: 'shuttle', title: t('tabShuttle'), hint: t('shuttleHint'), onTap: () => context.goNamed(Routes.config, pathParameters: {'tab': 'shuttle'})),
      NavRow(icon: 'edit', title: t('tabPlayers'), hint: t('manualPlayersHint'), onTap: () => context.goNamed(Routes.config, pathParameters: {'tab': 'players'})),
      if (cfg) NavRow(icon: 'qr', title: t('tabPlayersQr'), hint: t('playersQrHint'), onTap: () => context.goNamed(Routes.config, pathParameters: {'tab': 'qr'})),
      NavRow(icon: 'calc', title: t('tabGeneral'), hint: t('generalHint'), onTap: () => context.goNamed(Routes.config, pathParameters: {'tab': 'general'})),
    ]);
  }
}

class _LogoCard extends ConsumerWidget {
  const _LogoCard({required this.group});
  final GroupDoc group;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tk = AppTokens.of(context);
    return GsCard(
      padding: const EdgeInsets.all(Gs.s4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          GroupLogo(group: group, size: 64, radius: Gs.rLg),
          const SizedBox(width: Gs.s4),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('groupLogo'), style: GsText.modalTitle.copyWith(color: tk.text)),
            const SizedBox(height: 2),
            Text(t('groupLogoHint'), style: GsText.sheetBody.copyWith(color: tk.textMuted)),
          ])),
        ]),
        const SizedBox(height: Gs.s3),
        Row(children: [
          GsButton(
            label: t('changePhoto'),
            kind: GsButtonKind.secondary,
            icon: 'camera',
            expand: false,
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
          ),
          if (group.logo != null) ...[
            const SizedBox(width: Gs.s2),
            GsButton(
              label: t('removePhoto'),
              kind: GsButtonKind.danger,
              size: GsButtonSize.small,
              expand: false,
              onPressed: () async {
                if (!await askYes(context, t('confirmRemovePhoto'), danger: true)) return;
                try {
                  await ref.read(accountServiceProvider).setGroupLogo(group.id, null);
                } catch (e) {
                  if (context.mounted) gsToast(context, permError(e));
                }
              },
            ),
          ],
        ]),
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
    return TitledCard(
      icon: 'link',
      title: t('inviteLink'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t('inviteLinkHint'), style: GsText.sheetBody.copyWith(color: tk.textMuted)),
        const SizedBox(height: 10),
        if (secret.isLoading) Center(child: Text(t('loading')))
        else if (code == null || code.isEmpty) Row(children: [GsIcon('lock', size: 16, color: tk.textMuted), const SizedBox(width: 6), Text(t('adminsOnly'), style: GsText.body.copyWith(color: tk.textSecondary))])
        else ...[
          Center(child: Container(decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(Gs.rMd)), padding: const EdgeInsets.all(4), child: QrImageView(key: const ValueKey('inviteQr'), data: link, size: 180))),
          const SizedBox(height: 10),
          SelectableText(link, key: const ValueKey('inviteLink'), style: GsText.small.copyWith(color: tk.textSecondary)),
          const SizedBox(height: Gs.s3),
          Row(children: [
            Expanded(
              child: GsButton(label: t('shareInvite'), icon: 'share', onPressed: () async {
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
                child: GsButton(label: t('resetCode'), kind: GsButtonKind.secondary, onPressed: () async {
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
            ToggleRow(
              boxed: true,
              title: t('membersMayInvite'),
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
    return AccountPage(title: t('members'), crumb: t('groupSettings'), onCrumb: () => context.goNamed(Routes.groupSettings), showTitle: false, children: [
      if (admin && pending.isNotEmpty) ...[
        GsSectionTitle('${t('joinRequests')} (${pending.length})'),
        GsCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          child: Column(children: [
            for (var i = 0; i < pending.length; i++)
              GsListRow(
                key: ValueKey('pending_${pending[i].uid}'),
                plain: true,
                last: i == pending.length - 1,
                leading: AccountAvatar(uid: pending[i].uid, size: 40),
                title: nameOf(pending[i].uid),
                subtitle: pending[i].message.isEmpty ? null : '“${pending[i].message}”',
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  LevelBadge(level: pending[i].level ?? users[pending[i].uid]?.selfLevel),
                  const SizedBox(width: Gs.s2),
                  GsButton(
                    label: t('approve'),
                    size: GsButtonSize.small,
                    expand: false,
                    onPressed: () async {
                      final m = pending[i];
                      if (!await askYes(context, t('confirmApproveMember', {'name': nameOf(m.uid)}), yes: t('approve'))) return;
                      try {
                        await ref.read(accountServiceProvider).approveMember(m.id, meUid ?? '');
                        if (context.mounted) gsToast(context, '${t('approve')} ✔');
                      } catch (e) {
                        if (context.mounted) gsToast(context, permError(e));
                      }
                    },
                  ),
                  const SizedBox(width: Gs.s2),
                  GsButton(
                    label: t('decline'),
                    kind: GsButtonKind.danger,
                    size: GsButtonSize.small,
                    expand: false,
                    onPressed: () async {
                      final m = pending[i];
                      if (!await askYes(context, t('confirmDeclineRequest', {'name': nameOf(m.uid)}), yes: t('decline'), danger: true)) return;
                      try {
                        await ref.read(accountServiceProvider).removeMemberDoc(m.id);
                        if (context.mounted) gsToast(context, '${t('decline')} ✔');
                      } catch (e) {
                        if (context.mounted) gsToast(context, permError(e));
                      }
                    },
                  ),
                ]),
              ),
          ]),
        ),
      ],
      GsSectionTitle('${t('members')} (${active.length})'),
      GsCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        child: Column(children: [
          for (var i = 0; i < active.length; i++)
            _MemberRow(
              key: ValueKey('member_${active[i].uid}'),
              last: i == active.length - 1,
              avatar: AccountAvatar(uid: active[i].uid, size: 40),
              name: active[i].uid == meUid ? '${nameOf(active[i].uid)} (${t('you')})' : nameOf(active[i].uid),
              level: active[i].level ?? users[active[i].uid]?.selfLevel,
              badges: MemberBadges(member: active[i]),
              onTap: () => context.goNamed(Routes.user, pathParameters: {'uid': active[i].uid}),
              action: admin && active[i].role != Role.owner && active[i].uid != meUid
                  ? GsPressable(
                      semanticLabel: t('permissions'),
                      onTap: () => showMemberSheet(context, ref, active[i], nameOf(active[i].uid)),
                      child: Container(
                        width: Gs.btnHSm,
                        height: Gs.btnHSm,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: tk.surface, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: tk.border, width: Gs.bw)),
                        child: GsIcon('key', size: 18, color: tk.text),
                      ),
                    )
                  : null,
            ),
        ]),
      ),
      if (myRole != null && myRole != Role.owner)
        GsButton(label: t('leaveGroup'), kind: GsButtonKind.danger, onPressed: () async {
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

/// A person row of the members list: avatar, name with the level badge, the role chips below, an optional action
class _MemberRow extends StatelessWidget {
  const _MemberRow({super.key, required this.avatar, required this.name, required this.level, required this.badges, required this.last, this.onTap, this.action});
  final Widget avatar;
  final String name;
  final Level? level;
  final Widget badges;
  final bool last;
  final VoidCallback? onTap;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final row = Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: tk.border, width: Gs.bw))),
      child: Row(children: [
        avatar,
        const SizedBox(width: Gs.s3),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Flexible(child: Text(name, style: GsText.bodyMedium.copyWith(color: tk.text))), const SizedBox(width: 6), LevelBadge(level: level)]),
            const SizedBox(height: 4),
            badges,
          ]),
        ),
        if (action != null) ...[const SizedBox(width: Gs.s2), action!],
      ]),
    );
    return onTap == null ? row : GsPressable(onTap: onTap, child: row);
  }
}

/// js memberBadges: role + rights
class MemberBadges extends StatelessWidget {
  const MemberBadges({super.key, required this.member});
  final MemberDoc member;
  @override
  Widget build(BuildContext context) {
    Widget chip(String text, {bool strong = false}) => RoleChip(text, strong: strong);
    if (member.role == Role.owner) return Wrap(children: [chip(t('role_owner'), strong: true)]);
    if (member.role == Role.admin) return Wrap(children: [chip(t('role_admin'), strong: true)]);
    final on = [for (final k in permissionKeys) if (member.perms[k] == true) k];
    if (on.isEmpty) return Wrap(children: [chip(t('roleMember'))]);
    return Wrap(children: [for (final k in on) chip(t('perm_$k'), strong: true)]);
  }
}

/// js showMemberModal: role, group level, the four rights, remove
Future<void> showMemberSheet(BuildContext context, WidgetRef ref, MemberDoc m, String name) =>
    showGsSheet<void>(context, builder: (c) => _MemberSheet(member: m, name: name, parentRef: ref, parentContext: context));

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
    final svc = widget.parentRef.read(accountServiceProvider);
    return GsSheet(
      title: '${t('permissions')} - ${widget.name}',
      align: CrossAxisAlignment.start,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: Gs.s3),
        FormGroup(label: t('role'), hint: t('roleAdminHint'), child: GsSegmented<String>(options: {'member': t('role_member'), 'admin': t('role_admin')}, value: _role, onChanged: (v) => setState(() => _role = v))),
        FormGroup(label: t('groupLevel'), child: LevelPicker(selected: _level, onChanged: (l) => setState(() => _level = l))),
        for (final k in permissionKeys)
          ToggleRow(
            toggleKey: ValueKey('perm_$k'),
            title: t('perm_$k'),
            hint: t('permDesc_$k'),
            value: _perms[k] == true,
            onChanged: (v) => setState(() => _perms[k] = v),
          ),
        const SizedBox(height: Gs.s3),
        GsButton(label: t('save'), onPressed: () async {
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
        const SizedBox(height: Gs.s2),
        GsButton(label: t('removeMember'), kind: GsButtonKind.danger, onPressed: () async {
          if (!await askYes(context, t('removeMemberConfirm', {'name': widget.name}), yes: t('removeMember'), danger: true)) return;
          try {
            await svc.removeMemberDoc(widget.member.id);
            if (context.mounted) Navigator.pop(context);
          } catch (e) {
            if (context.mounted) gsToast(context, permError(e));
          }
        }),
      ]),
    );
  }
}
