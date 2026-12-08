import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../_contracts.dart';
import '../actions.dart';
import '../state/providers.dart';
import '../widgets/bell_panel.dart';
import '../widgets/rh_widgets.dart';
import 'nav_bar.dart';

/// The shell of the app (js index.html header + bottom nav + FAB): header with the group switcher, the bell and the
/// me button; the page; the floating bottom bar with the hump and the bubble; the + button on the pages that create.
/// `AppShell(child: ...)`: integration wires it into the router (the core router passes `location`, which is optional).
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.child, this.location});
  final Widget child;

  /// Current path. When null it is read from the router state.
  final String? location;

  static const _roots = {'/home', '/games', '/stats', '/public', '/settings'};

  String _loc(BuildContext context) {
    if (location != null) return location!;
    try {
      return GoRouterState.of(context).uri.path;
    } catch (_) {
      return '/home';
    }
  }

  /// js router.js: which pages show the + button, and what it does
  ({String labelKey, void Function(BuildContext, WidgetRef) go})? fabFor(String loc, String? tab) {
    if (loc == '/games') return (labelKey: 'createPoll', go: (c, r) => showCreateSheet(c, r));
    if (loc == '/sessions') return (labelKey: 'newSession', go: (c, r) => c.push('/session-create'));
    if (loc == '/public' && (tab == null || tab == 'games')) return (labelKey: 'newPublicGame', go: (c, r) => c.push('/game-create'));
    if (loc == '/polls' || loc == '/dashboard') return (labelKey: 'createPoll', go: (c, r) => c.push('/poll-create'));
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loc = _loc(context);
    final k = AppTokens.of(context);
    final groupsOn = ref.watch(groupsOnProvider);
    final badges = ref.watch(tabBadgesProvider);
    final active = activeTabOf(loc);
    final items = <NavItemSpec>[
      const NavItemSpec(NavTab.home, 'navDashboard', 'dashboard', '/home'),
      NavItemSpec(NavTab.games, 'navGames', 'sessions', '/games', badge: badges.games),
      if (groupsOn) const NavItemSpec(NavTab.stats, 'navRankings', 'ranking', '/stats'),
      if (groupsOn) const NavItemSpec(NavTab.public, 'navCommunity', 'globe', '/public'),
      const NavItemSpec(NavTab.settings, 'navSettings', 'settings', '/settings'),
    ];
    final mq = MediaQuery.of(context);
    final safeBottom = mq.padding.bottom * 0.6;
    final barBottom = navGap + safeBottom;
    final tabParam = (() {
      try {
        return GoRouterState.of(context).uri.queryParameters['tab'];
      } catch (_) {
        return null;
      }
    })();
    final fab = fabFor(loc, tabParam);
    return Scaffold(
      backgroundColor: k.bg,
      body: Stack(children: [
        Column(children: [
          const _AppHeader(),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: Padding(padding: EdgeInsets.only(bottom: navH + barBottom + 16), child: child),
            ),
          ),
        ]),
        if (fab != null)
          Positioned(
            right: 20,
            bottom: navH + barBottom + navLift + 12 - 24,
            child: FloatingActionButton(
              key: const ValueKey('shellFab'),
              heroTag: 'shellFab',
              tooltip: context.t(fab.labelKey),
              backgroundColor: k.primary,
              foregroundColor: Colors.white,
              shape: const CircleBorder(),
              onPressed: () => fab.go(context, ref),
              child: const Icon(Icons.add, size: 28),
            ),
          ),
        Positioned(
          left: navInset,
          right: navInset,
          bottom: barBottom,
          child: FloatingNavBar(
            items: items,
            active: active,
            reduceMotion: mq.disableAnimations,
            onTap: (i) => context.go(i.path),
          ),
        ),
      ]),
    );
  }
}

class _AppHeader extends ConsumerWidget {
  const _AppHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final group = ref.watch(currentGroupProvider);
    final groupsOn = ref.watch(groupsOnProvider);
    final unread = ref.watch(unreadCountProvider);
    final dot = ref.watch(bellDotProvider);
    final uid = ref.watch(currentUidProvider);
    final loc = (() {
      try {
        return GoRouterState.of(context).uri.path;
      } catch (_) {
        return '/home';
      }
    })();
    final showBack = !AppShell._roots.contains(loc);
    final zone = specForLocation(loc)?.publicZone ?? false;
    return Container(
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: zone ? [k.blue, k.primary] : [k.primary, k.blue])),
      padding: EdgeInsets.fromLTRB(12, MediaQuery.of(context).padding.top + 8, 12, 10),
      child: Row(children: [
        if (showBack)
          IconButton(
            key: const ValueKey('headerBack'),
            tooltip: context.t('back'),
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
          ),
        Expanded(
          child: groupsOn && group != null
              ? Align(
                  alignment: Alignment.centerLeft,
                  child: InkWell(
                    key: const ValueKey('groupSwitch'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      final custom = ref.read(groupSwitcherProvider);
                      custom != null ? custom(context) : showGroupSwitcher(context, ref);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        _GroupBadge(group.name),
                        const SizedBox(width: 8),
                        Flexible(child: Text(group.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 0.5))),
                        const Icon(Icons.arrow_drop_down, color: Colors.white),
                      ]),
                    ),
                  ),
                )
              : Text(context.t('headerTitle'), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
        ),
        _HeaderButton(
          key: const ValueKey('bellBtn'),
          tooltip: context.t('notifications'),
          onTap: () => showBellPanel(context, ref),
          child: Stack(clipBehavior: Clip.none, children: [
            const Icon(Icons.notifications_none, color: Colors.white, size: 22),
            if (unread > 0)
              Positioned(
                top: -8,
                right: -8,
                child: Container(
                  key: const ValueKey('bellBadge'),
                  constraints: const BoxConstraints(minWidth: 18),
                  height: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: const Color(0xFFDC2626), borderRadius: BorderRadius.circular(9), border: Border.all(color: k.bg, width: 2)),
                  child: Text(unread > 9 ? '9+' : '$unread', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, height: 1)),
                ),
              )
            else if (dot)
              Positioned(top: -3, right: -3, child: Container(key: const ValueKey('bellDot'), width: 10, height: 10, decoration: BoxDecoration(color: const Color(0xFFDC2626), shape: BoxShape.circle, border: Border.all(color: k.bg, width: 1.5)))),
          ]),
        ),
        const SizedBox(width: 8),
        _HeaderButton(
          key: const ValueKey('meBtn'),
          tooltip: context.t('myProfile'),
          onTap: () => context.go('/profile'),
          child: uid == null ? const Icon(Icons.person_outline, color: Colors.white) : RhAvatar(uid, size: 26),
        ),
      ]),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({super.key, required this.child, required this.onTap, required this.tooltip});
  final Widget child;
  final VoidCallback onTap;
  final String tooltip;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: Colors.white.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Container(
              width: 44,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.white.withValues(alpha: 0.25))),
              child: child,
            ),
          ),
        ),
      );
}

class _GroupBadge extends StatelessWidget {
  const _GroupBadge(this.name);
  final String name;
  @override
  Widget build(BuildContext context) => Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: uidColor(name), borderRadius: BorderRadius.circular(8)),
        child: Text(name.isEmpty ? '?' : String.fromCharCodes(name.runes.take(1)).toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
      );
}

/// js showGroupSwitcher: my groups (active ones can be picked), create a group, join with a link
Future<void> showGroupSwitcher(BuildContext context, WidgetRef ref) {
  return showRhSheet<void>(
    context,
    title: context.t('yourGroups'),
    full: false,
    builder: (ctx) => Consumer(builder: (ctx, ref, _) {
      final k = AppTokens.of(ctx);
      final groups = ref.watch(myGroupsProvider).value ?? const <GroupDoc>[];
      final cur = ref.watch(currentGroupIdProvider);
      final ms = ref.watch(myMembershipsProvider).value ?? const <MemberDoc>[];
      final byGid = {for (final m in ms) m.gid: m};
      return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(8, 0, 8, 16), children: [
        for (final g in groups)
          ListTile(
            key: ValueKey('group-${g.id}'),
            leading: _GroupBadge(g.name),
            title: Text(g.name, style: TextStyle(color: k.text, fontWeight: FontWeight.w700)),
            subtitle: Text('${ctx.t(g.isPublic ? 'groupPublic' : 'groupPrivate')} · ${ctx.t('role_${byGid[g.id]?.role.name ?? 'member'}')}', style: TextStyle(color: k.textMuted)),
            trailing: g.id == cur ? Icon(Icons.check, color: k.accent) : null,
            onTap: () {
              ref.read(selectedGroupIdProvider.notifier).select(g.id);
              Navigator.of(ctx).pop();
            },
          ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.add),
          title: Text(ctx.t('createGroup')),
          onTap: () {
            Navigator.of(ctx).pop();
            context.push('/group-create');
          },
        ),
        ListTile(
          leading: const Icon(Icons.link),
          title: Text(ctx.t('joinWithLink')),
          onTap: () {
            Navigator.of(ctx).pop();
            context.go('/groups');
          },
        ),
        ListTile(
          leading: const Icon(Icons.public),
          title: Text(ctx.t('findGroup')),
          onTap: () {
            Navigator.of(ctx).pop();
            context.go(Routes.publicPath(tab: 'groups'));
          },
        ),
      ]);
    }),
  );
}
