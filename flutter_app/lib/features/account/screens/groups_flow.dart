import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../data/account_service.dart';
import '../logic/group_logic.dart';
import '../state/account_prefs.dart';
import '../state/providers.dart';
import '../../../core/ui/ui.dart';
import '../widgets/account_widgets.dart';
import '../widgets/level_widgets.dart';

/// js switchGroup
void switchGroup(WidgetRef ref, String? gid) => ref.read(selectedGroupIdProvider.notifier).select(gid);

/// js showGroupSwitcher: a sheet with my groups and the create / join / find actions. P5's header opens it.
Future<void> showGroupSwitcher(BuildContext context) => showGsSheet<void>(context, builder: (c) => const _GroupSwitcherSheet());

class _GroupSwitcherSheet extends ConsumerWidget {
  const _GroupSwitcherSheet();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tk = AppTokens.of(context);
    final ms = ref.watch(myMembershipsProvider).value ?? const <MemberDoc>[];
    final info = ref.watch(myGroupsInfoProvider);
    final cur = ref.watch(currentGroupIdProvider);
    final ids = [...ms]..sort((a, b) => (info[a.gid]?.name ?? a.gid).toLowerCase().compareTo((info[b.gid]?.name ?? b.gid).toLowerCase()));
    return GsSheet(
      title: t('yourGroups'),
      align: CrossAxisAlignment.start,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: Gs.s3),
        for (final m in ids)
          Opacity(
            opacity: m.isActive ? 1 : Gs.opDisabled,
            child: GsListRow(
              key: ValueKey('switch_${m.gid}'),
              leading: GroupLogo(group: info[m.gid], size: 40),
              title: info[m.gid]?.name ?? m.gid,
              subtitle: m.isActive ? '${t(info[m.gid]?.isPublic == true ? 'groupPublic' : 'groupPrivate')} · ${t('role_${m.role.wire}')}' : t('requestPending'),
              trailing: m.gid == cur ? GsIcon('check', size: 22, color: tk.accent) : null,
              onTap: m.isActive
                  ? () {
                      switchGroup(ref, m.gid);
                      Navigator.pop(context);
                    }
                  : null,
            ),
          ),
        const SizedBox(height: Gs.s2),
        GsButton(label: '+ ${t('createGroup')}', kind: GsButtonKind.secondary, onPressed: () {
          Navigator.pop(context);
          context.goNamed(Routes.groupCreate);
        }),
        const SizedBox(height: Gs.s2),
        GsButton(label: t('joinWithLink'), kind: GsButtonKind.secondary, icon: 'link', onPressed: () {
          Navigator.pop(context);
          showJoinByLink(context, ref);
        }),
        const SizedBox(height: Gs.s2),
        GsButton(label: t('findGroup'), kind: GsButtonKind.secondary, icon: 'globe', onPressed: () {
          Navigator.pop(context);
          context.go(Routes.publicPath(tab: 'groups'));
        }),
      ]),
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
  final res = await showGsSheet<({Level? level, String message})>(
    context,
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
    final g = widget.group;
    return GsSheet(
      title: t(widget.ask ? 'askToJoin' : 'joinGroupQ', {'name': g.name}),
      body: '${g.description}${g.city.isNotEmpty ? ' · ${t(City.i18nKey(g.city))}' : ''}',
      align: CrossAxisAlignment.start,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: Gs.groupGap),
        FormGroup(label: t('startingLevel'), hint: t('startingLevelHint'), child: LevelPicker(selected: _level, onChanged: (l) => setState(() => _level = l))),
        if (widget.ask) AccountField(label: t('messageToAdmin'), controller: _msg, maxLength: 120, maxLines: 2, hint: t('messageToAdminHint')),
        GsButton(label: t('confirm'), onPressed: () => Navigator.pop(context, (level: _level, message: _msg.text.trim()))),
      ]),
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
