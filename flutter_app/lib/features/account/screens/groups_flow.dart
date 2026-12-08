import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../data/account_service.dart';
import '../logic/group_logic.dart';
import '../state/account_prefs.dart';
import '../state/providers.dart';
import '../widgets/gs_widgets.dart';
import '../widgets/level_widgets.dart';

/// js switchGroup
void switchGroup(WidgetRef ref, String? gid) => ref.read(selectedGroupIdProvider.notifier).select(gid);

/// js showGroupSwitcher: a sheet with my groups and the create / join / find actions. P5's header opens it.
Future<void> showGroupSwitcher(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => const _GroupSwitcherSheet(),
    );

class _GroupSwitcherSheet extends ConsumerWidget {
  const _GroupSwitcherSheet();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tk = AppTokens.of(context);
    final ms = ref.watch(myMembershipsProvider).value ?? const <MemberDoc>[];
    final info = ref.watch(myGroupsInfoProvider);
    final cur = ref.watch(currentGroupIdProvider);
    final ids = [...ms]..sort((a, b) => (info[a.gid]?.name ?? a.gid).toLowerCase().compareTo((info[b.gid]?.name ?? b.gid).toLowerCase()));
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('yourGroups'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          const SizedBox(height: 8),
          for (final m in ids)
            ListTile(
              key: ValueKey('switch_${m.gid}'),
              enabled: m.isActive,
              leading: GroupLogo(group: info[m.gid], size: 36),
              title: Text(info[m.gid]?.name ?? m.gid, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(m.isActive ? '${t(info[m.gid]?.isPublic == true ? 'groupPublic' : 'groupPrivate')} · ${t('role_${m.role.wire}')}' : t('requestPending')),
              trailing: m.gid == cur ? Icon(Icons.check, color: tk.accent) : null,
              onTap: m.isActive
                  ? () {
                      switchGroup(ref, m.gid);
                      Navigator.pop(context);
                    }
                  : null,
            ),
          const SizedBox(height: 8),
          GsButton('+ ${t('createGroup')}', kind: 'secondary', onPressed: () {
            Navigator.pop(context);
            context.goNamed(Routes.groupCreate);
          }),
          const SizedBox(height: 8),
          GsButton(t('joinWithLink'), kind: 'secondary', icon: Icons.link, onPressed: () {
            Navigator.pop(context);
            showJoinByLink(context, ref);
          }),
          const SizedBox(height: 8),
          GsButton(t('findGroup'), kind: 'secondary', icon: Icons.public, onPressed: () {
            Navigator.pop(context);
            context.go(Routes.publicPath(tab: 'groups'));
          }),
        ]),
      ),
    );
  }
}

/// js showJoinByLink: paste a link or code
Future<void> showJoinByLink(BuildContext context, WidgetRef ref) async {
  final text = await askText(context, title: t('joinWithLink'), hint: 'https://...join/...');
  if (text == null || !context.mounted) return;
  final inv = parseInviteText(text);
  if (inv == null) {
    gsToast(context, t('inviteInvalid'));
    return;
  }
  await joinGroupFlow(context, ref, inv.gid, inv.code);
}

/// js joinGroup: open groups join at once, "ask" groups send a request, a code opens a private group.
Future<void> joinGroupFlow(BuildContext context, WidgetRef ref, String gid, String? code) async {
  final uid = ref.read(currentUidProvider);
  if (uid == null) return;
  final ms = ref.read(myMembershipsProvider).value ?? const <MemberDoc>[];
  if (ms.any((m) => m.gid == gid && m.isActive)) {
    switchGroup(ref, gid);
    return;
  }
  GroupDoc? g;
  try {
    g = await ref.read(reposProvider).groups.getDoc(gid);
  } catch (e) {
    if (context.mounted) gsToast(context, permError(e));
    return;
  }
  if (!context.mounted) return;
  if (g == null) {
    gsToast(context, t('inviteInvalid'));
    return;
  }
  final kind = joinKindFor(type: g.type, joinMode: g.joinMode, hasCode: code != null && code.isNotEmpty);
  if (kind == JoinKind.refused) {
    gsToast(context, t('inviteOnlyGroup'));
    return;
  }
  final me = ref.read(myProfileProvider).value;
  final res = await showModalBottomSheet<({Level? level, String message})>(
    context: context,
    isScrollControlled: true,
    builder: (c) => _JoinSheet(group: g!, ask: kind == JoinKind.ask, initial: me?.selfLevel),
  );
  if (res == null || !context.mounted) return;
  final svc = ref.read(accountServiceProvider);
  try {
    final doc = joinMemberDoc(
        gid: gid, uid: uid, kind: kind, nowMs: DateTime.now().millisecondsSinceEpoch, code: code, message: res.message, level: res.level?.wire);
    await svc.joinGroup(doc);
    if (doc.containsKey('code')) {
      try {
        await svc.scrubMemberCode(MemberDoc.idFor(gid, uid)); // the code was only needed to get in
      } catch (_) {}
    }
    await ref.read(accountPrefsProvider).clearPendingJoin();
    if (!context.mounted) return;
    if (kind == JoinKind.ask) {
      gsToast(context, '${t('requestSent')} ✔');
    } else {
      gsToast(context, '${t('joinedGroup', {'name': g.name})} ✔');
      switchGroup(ref, gid);
    }
  } catch (e) {
    if (context.mounted) gsToast(context, code != null ? t('inviteInvalid') : permError(e));
  }
}

class _JoinSheet extends StatefulWidget {
  const _JoinSheet({required this.group, required this.ask, this.initial});
  final GroupDoc group;
  final bool ask;
  final Level? initial;
  @override
  State<_JoinSheet> createState() => _JoinSheetState();
}

class _JoinSheetState extends State<_JoinSheet> {
  late Level? _level = widget.initial;
  final _msg = TextEditingController();

  @override
  void dispose() {
    _msg.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final g = widget.group;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t(widget.ask ? 'askToJoin' : 'joinGroupQ', {'name': g.name}), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            const SizedBox(height: 6),
            Text('${g.description}${g.city.isNotEmpty ? ' · ${t(City.i18nKey(g.city))}' : ''}', style: TextStyle(color: tk.textSecondary)),
            const SizedBox(height: 14),
            FormGroup(label: t('startingLevel'), hint: t('startingLevelHint'), child: LevelPicker(selected: _level, onChanged: (l) => setState(() => _level = l))),
            if (widget.ask) FormGroup(label: t('messageToAdmin'), child: GsField(controller: _msg, maxLength: 120, maxLines: 2, hint: t('messageToAdminHint'))),
            GsButton(t('confirm'), onPressed: () => Navigator.pop(context, (level: _level, message: _msg.text.trim()))),
          ]),
        ),
      ),
    );
  }
}

// ================================================================ join deep link /join/:gidCode

class JoinLinkScreen extends ConsumerStatefulWidget {
  const JoinLinkScreen({super.key, required this.gidCode});
  final String gidCode;
  @override
  ConsumerState<JoinLinkScreen> createState() => _JoinLinkScreenState();
}

class _JoinLinkScreenState extends ConsumerState<JoinLinkScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final inv = parseInviteText(widget.gidCode);
      if (inv == null) {
        if (mounted) gsToast(context, t('inviteInvalid'));
      } else {
        await joinGroupFlow(context, ref, inv.gid, inv.code);
      }
      if (mounted) context.go(Routes.homePath());
    });
  }

  @override
  Widget build(BuildContext context) => const CoreSplashScreen();
}
