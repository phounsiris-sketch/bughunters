import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../data/account_service.dart';
import '../logic/group_logic.dart';
import '../logic/phone.dart';
import '../slots.dart';
import '../state/account_prefs.dart';
import '../../../core/ui/ui.dart';
import '../widgets/account_widgets.dart';
import 'groups_screens.dart';
import 'profile_screens.dart' show PermBadges;
import 'qr_card.dart';

/// js SETTINGS_TABS (the Configuration page)
const List<(String, String)> configTabs = [
  ('players', 'tabPlayers'),
  ('courts', 'tabCourts'),
  ('restaurants', 'tabRestaurants'),
  ('shuttle', 'tabShuttle'),
  ('qr', 'tabPlayersQr'),
  ('general', 'tabGeneral'),
];

/// Route `config/:tab`. Mine: players, qr, general. courts / restaurants / shuttle are P6 (AccountSlots.configTab).
class ConfigScreen extends ConsumerWidget {
  const ConfigScreen({super.key, required this.tab});
  final String tab;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cfg = ref.watch(canProvider('editConfig'));
    final tabs = [for (final x in configTabs) if (x.$1 != 'qr' || cfg) x];
    final cur = tabs.any((x) => x.$1 == tab) ? tab : 'players';
    Widget body = switch (cur) {
      'players' => const PlayersTab(),
      'qr' => const ManualQrTab(),
      'general' => const GeneralTab(),
      _ => AccountSlots.configTab?.call(context, cur) ?? SlotPlaceholder('config_$cur'),
    };
    return AccountPage(
      title: t(tabs.firstWhere((x) => x.$1 == cur).$2),
      showTitle: false,
      crumb: t('groupSettings'),
      onCrumb: () => context.goNamed(Routes.groupSettings),
      children: [
        // the tab strip scrolls sideways (web: a strip of small chips)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: Gs.s3),
          child: Row(children: [
            for (final x in tabs)
              Padding(
                padding: const EdgeInsets.only(right: Gs.s2),
                child: GsChip(
                  t(x.$2),
                  key: ValueKey('cfgtab_${x.$1}'),
                  selected: x.$1 == cur,
                  onTap: () {
                    ref.read(accountPrefsProvider).setSettingsTab(x.$1);
                    context.goNamed(Routes.config, pathParameters: {'tab': x.$1});
                  },
                ),
              ),
          ]),
        ),
        body,
      ],
    );
  }
}

/// The roster of the current group: active members and the group's manual players
List<UserDoc> groupRoster(WidgetRef ref) {
  final gid = ref.watch(currentGroupIdProvider);
  final users = ref.watch(usersProvider).value ?? const <UserDoc>[];
  final members = gid == null ? const <MemberDoc>[] : (ref.watch(groupMembersProvider(gid)).value ?? const <MemberDoc>[]);
  final active = {for (final m in members) if (m.isActive) m.uid};
  final list = [for (final u in users) if (u.manual ? u.groupId == gid : active.contains(u.id)) u];
  list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return list;
}

// ================================================================ players tab

class PlayersTab extends ConsumerWidget {
  const PlayersTab({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tk = AppTokens.of(context);
    final users = groupRoster(ref);
    final gid = ref.watch(currentGroupIdProvider);
    final members = gid == null ? const <MemberDoc>[] : (ref.watch(groupMembersProvider(gid)).value ?? const <MemberDoc>[]);
    final meUid = ref.watch(currentUidProvider);
    final cfg = ref.watch(canProvider('editConfig'));
    final admin = isGroupAdminMe(ref);
    MemberDoc? memberOf(String uid) {
      for (final m in members) {
        if (m.uid == uid) return m;
      }
      return null;
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      GsCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: Gs.s3),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GsSectionTitle('${t('playerRoster')} (${users.length})', card: true),
          if (users.isEmpty) Text(t('noData'), style: GsText.body.copyWith(color: tk.textMuted)),
          for (var i = 0; i < users.length; i++)
            PersonRow(
              key: ValueKey('player_${users[i].id}'),
              last: i == users.length - 1 && !cfg,
              avatar: AccountAvatar(uid: users[i].id, size: 34, user: users[i]),
              name: users[i].id == meUid ? '${users[i].displayName} (${t('you')})' : users[i].displayName,
              onTap: () => context.goNamed(Routes.user, pathParameters: {'uid': users[i].id}),
              badges: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${users[i].manual ? t('manualPlayer') : t('registeredPlayer')}${users[i].phone.isNotEmpty ? ' • ${fmtPhone(users[i].phone)}' : ''}', style: GsText.small.copyWith(color: tk.textMuted)),
                if (!users[i].manual) Padding(padding: const EdgeInsets.only(top: 4), child: PermBadges(member: memberOf(users[i].id), superAdmin: isSuperAdminEmail(users[i].email))),
              ]),
              action: users[i].manual && cfg
                  ? Row(mainAxisSize: MainAxisSize.min, children: [
                      IconBtn('pen', label: t('editPlayer'), onTap: () => showPlayerSheet(context, ref, users[i])),
                      const SizedBox(width: Gs.s2),
                      IconBtn('trash', label: t('delete'), danger: true, onTap: () => _delete(context, ref, users[i])),
                    ])
                  : (!users[i].manual && admin && memberOf(users[i].id) != null && memberOf(users[i].id)!.role != Role.owner && users[i].id != meUid
                      ? IconBtn('key', label: t('permissions'), onTap: () => showMemberSheet(context, ref, memberOf(users[i].id)!, users[i].name))
                      : null),
            ),
          if (cfg) ...[
            const SizedBox(height: Gs.s3),
            GsButton(key: const ValueKey('addPlayer'), label: '+ ${t('addPlayer')}', kind: GsButtonKind.secondary, onPressed: () => showPlayerSheet(context, ref, null)),
            Padding(padding: const EdgeInsets.only(top: Gs.s2), child: Text(t('manualPlayerHint'), style: GsText.small.copyWith(color: tk.textMuted))),
          ],
        ]),
      ),
      NavCard(rows: [NavRow(icon: 'link', title: t('invitePlayers'), hint: t('inviteGroupHint'), onTap: () => context.goNamed(Routes.groupSettings))]),
    ]);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, UserDoc u) async {
    if (!await askYes(context, '${t('delete')} ${u.displayName}?', danger: true, yes: t('delete'))) return;
    final me = ref.read(currentUidProvider);
    final gid = ref.read(currentGroupIdProvider);
    if (me == null || gid == null) return;
    try {
      await ref.read(accountServiceProvider).trashManualPlayer(u, me, gid);
      if (context.mounted) gsToast(context, t('movedToTrash', {'name': u.name}));
    } catch (e) {
      if (context.mounted) gsToast(context, permError(e));
    }
  }
}

/// js showPlayerModal: add or edit a friend without an account
Future<void> showPlayerSheet(BuildContext context, WidgetRef ref, UserDoc? u) =>
    showGsSheet<void>(context, builder: (c) => _PlayerSheet(parentRef: ref, user: u, parentContext: context));

class _PlayerSheet extends StatefulWidget {
  const _PlayerSheet({required this.parentRef, required this.user, required this.parentContext});
  final WidgetRef parentRef;
  final UserDoc? user;
  final BuildContext parentContext;
  @override
  State<_PlayerSheet> createState() => _PlayerSheetState();
}

class _PlayerSheetState extends State<_PlayerSheet> {
  late final _name = TextEditingController(text: widget.user?.displayName ?? '');
  late final _phone = TextEditingController(text: phoneDigits(widget.user?.phone));

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final ref = widget.parentRef;
    final name = _name.text.trim();
    final ph = readPhone(_phone.text);
    if (!ph.ok) return gsToast(context, t('phoneInvalid'));
    if (name.isEmpty) return gsToast(context, t('name'));
    // avoid two roster entries with the same name
    for (final o in groupRoster(ref)) {
      if (o.id != widget.user?.id && o.displayName.toLowerCase() == name.toLowerCase()) return gsToast(context, t('playerExists'));
    }
    final svc = ref.read(accountServiceProvider);
    try {
      if (widget.user != null) {
        await svc.updateManualPlayer(widget.user!.id, name: name, phone: ph.value);
      } else {
        final gid = ref.read(currentGroupIdProvider);
        final me = ref.read(currentUidProvider);
        if (gid == null || me == null) return;
        await svc.addManualPlayer(name: name, phone: ph.value, groupId: gid, createdBy: me);
      }
      if (!mounted) return;
      Navigator.pop(context);
      if (widget.parentContext.mounted) gsToast(widget.parentContext, '$name ✔');
    } catch (e) {
      if (mounted) gsToast(context, permError(e));
    }
  }

  @override
  Widget build(BuildContext context) => GsSheet(
        title: widget.user != null ? t('editPlayer') : t('addPlayer'),
        align: CrossAxisAlignment.start,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: Gs.s3),
          AccountField(key: const ValueKey('mPlayerName'), label: t('name'), controller: _name),
          AccountField(key: const ValueKey('mPlayerPhone'), label: t('phone'), controller: _phone, keyboard: TextInputType.number, maxLength: 8, prefix: phonePrefix, formatters: [FilteringTextInputFormatter.digitsOnly]),
          GsButton(label: t('save'), onPressed: _save),
        ]),
      );
}

/// js showPermsModal: the app owner switches rights on / off for a player (legacy users.perms)
Future<void> showUserPermsSheet(BuildContext context, WidgetRef ref, UserDoc u) => showGsSheet<void>(
      context,
      builder: (c) {
        final perms = {for (final k in permissionKeys) k: u.perms[k] == true};
        return StatefulBuilder(
          builder: (c, setState) => GsSheet(
            title: '${t('permissions')} — ${u.name}',
            body: t('permIntro'),
            align: CrossAxisAlignment.start,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: Gs.s2),
              for (final k in permissionKeys) ToggleRow(title: t('perm_$k'), hint: t('permDesc_$k'), value: perms[k] == true, onChanged: (v) => setState(() => perms[k] = v)),
              const SizedBox(height: Gs.s3),
              GsButton(label: t('save'), onPressed: () async {
                try {
                  await ref.read(accountServiceProvider).setUserPerms(u.id, perms);
                  if (c.mounted) {
                    Navigator.pop(c);
                    gsToast(context, '${t('save')} ✔');
                  }
                } catch (e) {
                  if (c.mounted) gsToast(c, permError(e));
                }
              }),
            ]),
          ),
        );
      },
    );

// ================================================================ QR tab (manual players)

class ManualQrTab extends ConsumerStatefulWidget {
  const ManualQrTab({super.key});
  @override
  ConsumerState<ManualQrTab> createState() => _ManualQrTabState();
}

class _ManualQrTabState extends ConsumerState<ManualQrTab> {
  String? _owner;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final people = ref.watch(canProvider('editConfig')) ? groupRoster(ref).where((u) => u.manual).toList() : <UserDoc>[];
    if (people.isEmpty) {
      return TitledCard(icon: 'qr', title: t('tabPlayersQr'), child: Text(t('noManualPlayers'), style: GsText.body.copyWith(color: tk.textMuted)));
    }
    final owner = people.any((u) => u.id == _owner) ? _owner! : people.first.id;
    return QrCard(
      key: ValueKey('qr_$owner'),
      ownerUid: owner,
      title: t('tabPlayersQr'),
      hint: t('qrManualHint'),
      extra: FormGroup(
        label: t('qrOwner'),
        child: DropdownButtonFormField<String>(
          key: ValueKey('qrOwner_$owner'),
          initialValue: owner,
          isExpanded: true,
          items: [for (final u in people) DropdownMenuItem(value: u.id, child: Text('${u.name} · ${t('manualPlayer')}'))],
          onChanged: (v) => setState(() => _owner = v),
        ),
      ),
    );
  }
}

// ================================================================ general tab

class GeneralTab extends ConsumerStatefulWidget {
  const GeneralTab({super.key});
  @override
  ConsumerState<GeneralTab> createState() => _GeneralTabState();
}

class _GeneralTabState extends ConsumerState<GeneralTab> {
  final _reset = TextEditingController();
  @override
  void dispose() {
    _reset.dispose();
    super.dispose();
  }

  Future<void> _save(String key, Object? value) async {
    final gid = ref.read(currentGroupIdProvider);
    if (gid == null) return;
    try {
      await ref.read(accountServiceProvider).saveGroupSetting(gid, key, value);
      if (mounted) gsToast(context, '${t('save')} ✔');
    } catch (e) {
      if (mounted) gsToast(context, permError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final g = ref.watch(currentGroupProvider);
    final users = groupRoster(ref);
    final locked = !ref.watch(canProvider('editConfig'));
    Widget payer(String label, String key, String current) => FormGroup(
          label: label,
          child: DropdownButtonFormField<String>(
            key: ValueKey('$key$current'),
            initialValue: users.any((u) => u.id == current) ? current : '',
            isExpanded: true,
            items: [DropdownMenuItem(value: '', child: Text(t('noDefault'))), for (final u in users) DropdownMenuItem(value: u.id, child: Text(u.name))],
            onChanged: locked ? null : (v) => _save(key, v ?? ''),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (locked) Padding(padding: const EdgeInsets.only(bottom: Gs.s2), child: Row(children: [GsIcon('lock', size: 16, color: tk.textMuted), const SizedBox(width: 6), Expanded(child: Text(t('noPermission'), style: GsText.body.copyWith(color: tk.textSecondary)))])),
      TitledCard(
        icon: 'calc',
        title: t('tabGeneral'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FormGroup(
            label: t('minPlayersLabel'),
            hint: t('minPlayersHint'),
            child: Align(
              alignment: Alignment.centerLeft,
              child: GsStepper(key: const ValueKey('gMinPlayers'), value: g?.minPlayers ?? 4, min: 2, max: 30, onChanged: locked || g == null ? (_) {} : (v) => _save('minPlayers', v)),
            ),
          ),
          payer(t('defaultCourtPayer'), 'defaultCourtPayer', g?.defaultCourtPayer ?? ''),
          payer(t('defaultShuttlePayer'), 'defaultShuttlePayer', g?.defaultShuttlePayer ?? ''),
          Text(t('defaultPayerHint'), style: GsText.small.copyWith(color: tk.textMuted)),
        ]),
      ),
      if (ref.watch(isSuperAdminProvider) && g != null)
        TitledCard(
          icon: 'trash',
          danger: true,
          title: t('dangerZone'),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(bottom: Gs.s3), child: Text(t('resetHint'), style: GsText.body.copyWith(color: tk.textSecondary))),
            AccountField(key: const ValueKey('resetConfirm'), label: t('resetTypeDelete'), controller: _reset, hint: 'DELETE'),
            GsButton(label: t('resetButton'), kind: GsButtonKind.danger, icon: 'trash', onPressed: () async {
              if (_reset.text.trim() != 'DELETE') return gsToast(context, t('resetTypeDelete'));
              if (!await askYes(context, t('resetConfirm'), danger: true)) return;
              final me = ref.read(currentUidProvider);
              if (me == null) return;
              try {
                final n = await ref.read(accountServiceProvider).resetPollsAndSessions(gid: g.id, deletedBy: me);
                _reset.clear();
                if (context.mounted) gsToast(context, t('resetDone', {'n': n}));
              } catch (e) {
                if (context.mounted) gsToast(context, permError(e));
              }
            }),
          ]),
        ),
    ]);
  }
}
