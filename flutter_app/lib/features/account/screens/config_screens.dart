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
import '../widgets/gs_widgets.dart';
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
    final tk = AppTokens.of(context);
    Widget body = switch (cur) {
      'players' => const PlayersTab(),
      'qr' => const ManualQrTab(),
      'general' => const GeneralTab(),
      _ => AccountSlots.configTab?.call(context, cur) ?? SlotPlaceholder('config_$cur'),
    };
    return Scaffold(
      backgroundColor: tk.bg,
      appBar: AppBar(title: Text(t(tabs.firstWhere((x) => x.$1 == cur).$2)), backgroundColor: tk.bg, foregroundColor: tk.text, elevation: 0),
      body: SafeArea(
        child: Column(children: [
          SizedBox(
            height: 46,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 10), children: [
              for (final x in tabs)
                Padding(
                  padding: const EdgeInsets.all(4),
                  child: ChoiceChip(
                    key: ValueKey('cfgtab_${x.$1}'),
                    label: Text(t(x.$2)),
                    selected: x.$1 == cur,
                    onSelected: (_) {
                      ref.read(accountPrefsProvider).setSettingsTab(x.$1);
                      context.goNamed(Routes.config, pathParameters: {'tab': x.$1});
                    },
                  ),
                ),
            ]),
          ),
          Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(14, 4, 14, 32), children: [body])),
        ]),
      ),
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
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${t('playerRoster')} (${users.length})', style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (users.isEmpty) Text(t('noData'), style: TextStyle(color: tk.textMuted)),
          for (final u in users)
            ListTile(
              key: ValueKey('player_${u.id}'),
              contentPadding: EdgeInsets.zero,
              leading: GsAvatar(uid: u.id, size: 34, user: u),
              onTap: () => context.goNamed(Routes.user, pathParameters: {'uid': u.id}),
              title: Row(children: [Flexible(child: Text(u.displayName, style: const TextStyle(fontWeight: FontWeight.w700))), if (u.id == meUid) Text(' (${t('you')})', style: TextStyle(fontSize: 12, color: tk.accent))]),
              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${u.manual ? t('manualPlayer') : t('registeredPlayer')}${u.phone.isNotEmpty ? ' • ${fmtPhone(u.phone)}' : ''}', style: const TextStyle(fontSize: 12)),
                if (!u.manual) PermBadges(member: memberOf(u.id), superAdmin: isSuperAdminEmail(u.email)),
              ]),
              trailing: u.manual && cfg
                  ? Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(tooltip: t('editPlayer'), icon: const Icon(Icons.edit_outlined, size: 18), onPressed: () => showPlayerSheet(context, ref, u)),
                      IconButton(tooltip: t('delete'), icon: Icon(Icons.delete_outline, size: 18, color: tk.red), onPressed: () => _delete(context, ref, u)),
                    ])
                  : (!u.manual && admin && memberOf(u.id) != null && memberOf(u.id)!.role != Role.owner && u.id != meUid
                      ? IconButton(tooltip: t('permissions'), icon: const Icon(Icons.vpn_key_outlined, size: 18), onPressed: () => showMemberSheet(context, ref, memberOf(u.id)!, u.name))
                      : null),
            ),
          if (cfg) ...[
            OutlinedButton(key: const ValueKey('addPlayer'), onPressed: () => showPlayerSheet(context, ref, null), child: Text('+ ${t('addPlayer')}')),
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(t('manualPlayerHint'), style: TextStyle(fontSize: 12, color: tk.textMuted))),
          ],
        ]),
      ),
      GsCard(child: NavRow(icon: Icons.link, title: t('invitePlayers'), hint: t('inviteGroupHint'), onTap: () => context.goNamed(Routes.groupSettings))),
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
Future<void> showPlayerSheet(BuildContext context, WidgetRef ref, UserDoc? u) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => _PlayerSheet(parentRef: ref, user: u, parentContext: context),
    );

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
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.user != null ? t('editPlayer') : t('addPlayer'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
              const SizedBox(height: 12),
              FormGroup(label: t('name'), child: GsField(key: const ValueKey('mPlayerName'), controller: _name)),
              FormGroup(label: t('phone'), child: GsField(key: const ValueKey('mPlayerPhone'), controller: _phone, keyboard: TextInputType.number, maxLength: 8, prefix: phonePrefix, formatters: [FilteringTextInputFormatter.digitsOnly])),
              GsButton(t('save'), onPressed: _save),
            ]),
          ),
        ),
      );
}

/// js showPermsModal: the app owner switches rights on / off for a player (legacy users.perms)
Future<void> showUserPermsSheet(BuildContext context, WidgetRef ref, UserDoc u) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) {
        final perms = {for (final k in permissionKeys) k: u.perms[k] == true};
        return StatefulBuilder(
          builder: (c, setState) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${t('permissions')} — ${u.name}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                Text(t('permIntro'), style: TextStyle(fontSize: 12, color: AppTokens.of(c).textMuted)),
                for (final k in permissionKeys)
                  CheckboxListTile(contentPadding: EdgeInsets.zero, value: perms[k], onChanged: (v) => setState(() => perms[k] = v == true), title: Text(t('perm_$k')), subtitle: Text(t('permDesc_$k'), style: const TextStyle(fontSize: 12))),
                GsButton(t('save'), onPressed: () async {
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
      return GsCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t('tabPlayersQr'), style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height: 6), Text(t('noManualPlayers'), style: TextStyle(color: tk.textMuted))]));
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
    Widget payer(String label, IconData icon, String key, String current) => FormGroup(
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
      if (locked) Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(children: [Icon(Icons.lock_outline, size: 14, color: tk.textMuted), const SizedBox(width: 6), Text(t('noPermission'))])),
      GsCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('tabGeneral'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          FormGroup(
            label: t('minPlayersLabel'),
            hint: t('minPlayersHint'),
            child: Row(children: [
              IconButton(onPressed: locked || g == null ? null : () => _save('minPlayers', (g.minPlayers - 1).clamp(2, 30)), icon: const Icon(Icons.remove_circle_outline)),
              Text('${g?.minPlayers ?? 4}', key: const ValueKey('gMinPlayers'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              IconButton(onPressed: locked || g == null ? null : () => _save('minPlayers', (g.minPlayers + 1).clamp(2, 30)), icon: const Icon(Icons.add_circle_outline)),
            ]),
          ),
          payer(t('defaultCourtPayer'), Icons.stadium_outlined, 'defaultCourtPayer', g?.defaultCourtPayer ?? ''),
          payer(t('defaultShuttlePayer'), Icons.sports_tennis, 'defaultShuttlePayer', g?.defaultShuttlePayer ?? ''),
          Text(t('defaultPayerHint'), style: TextStyle(fontSize: 12, color: tk.textMuted)),
        ]),
      ),
      if (ref.watch(isSuperAdminProvider) && g != null) GsCard(
        danger: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('dangerZone'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(t('resetHint')),
          FormGroup(label: t('resetTypeDelete'), child: GsField(key: const ValueKey('resetConfirm'), controller: _reset, hint: 'DELETE')),
          GsButton(t('resetButton'), kind: 'danger', icon: Icons.delete_outline, onPressed: () async {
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
