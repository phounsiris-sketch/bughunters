import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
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
            bottom: navH + barBottom + navLift + 12,
            child: _Fab(key: const ValueKey('shellFab'), tooltip: context.t(fab.labelKey), onTap: () => fab.go(context, ref)),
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

/// css .fab-btn: 56 round, brand gradient, white +, soft glow
class _Fab extends StatelessWidget {
  const _Fab({super.key, required this.tooltip, required this.onTap});
  final String tooltip;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return GsPressable(
      onTap: onTap,
      semanticLabel: tooltip,
      child: Container(
        width: 56,
        height: 56,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, gradient: GsGradients.brand(k), boxShadow: [BoxShadow(color: k.primary.withValues(alpha: .35), blurRadius: 14, offset: const Offset(0, 5))]),
        child: const GsIcon('plus', size: 28, color: Colors.white),
      ),
    );
  }
}

// Community zone header: #7c3aed to #db2777 (the avatar palette holds both). Core change wanted: GsGradients.community.
final _communityGradient = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [kGsAvatarColors[4], kGsAvatarColors[6]]);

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
    const titleStyle = TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 0.5);
    return Container(
      decoration: BoxDecoration(gradient: zone ? _communityGradient : GsGradients.brand(k)),
      padding: EdgeInsets.fromLTRB(Gs.s4, MediaQuery.of(context).padding.top + 6, Gs.s4, 6),
      child: Row(children: [
        if (showBack) ...[
          _HeaderButton(key: const ValueKey('headerBack'), width: 33, tooltip: context.t('back'), onTap: () => context.canPop() ? context.pop() : context.go('/home'), child: const GsIcon('back', size: 20, color: Colors.white)),
          const SizedBox(width: 7),
        ],
        Expanded(
          child: groupsOn && group != null
              ? Align(
                  alignment: Alignment.centerLeft,
                  child: GsPressable(
                    key: const ValueKey('groupSwitch'),
                    semanticLabel: group.name,
                    onTap: () {
                      final custom = ref.read(groupSwitcherProvider);
                      custom != null ? custom(context) : showGroupSwitcher(context, ref);
                    },
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Flexible(child: Text(group.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: titleStyle)),
                      const SizedBox(width: 2),
                      Opacity(opacity: .7, child: Transform.rotate(angle: 1.5708, child: const GsIcon('chevron', size: 16, color: Colors.white))),
                    ]),
                  ),
                )
              : Text(context.t('headerTitle'), style: titleStyle),
        ),
        _HeaderButton(
          key: const ValueKey('bellBtn'),
          tooltip: context.t('notifications'),
          onTap: () => showBellPanel(context, ref),
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            const GsIcon('bell', size: 22, color: Colors.white),
            if (unread > 0)
              Positioned(
                top: -9,
                right: -9,
                child: Container(
                  key: const ValueKey('bellBadge'),
                  constraints: const BoxConstraints(minWidth: 18),
                  height: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: const Color(0xFFDC2626), borderRadius: BorderRadius.circular(9), border: Border.all(color: Colors.white, width: 2)),
                  child: Text(unread > 9 ? '9+' : '$unread', style: GsText.badge.copyWith(color: Colors.white, fontSize: 11, height: 1)),
                ),
              )
            else if (dot)
              Positioned(top: -5, right: -5, child: Container(key: const ValueKey('bellDot'), width: 10, height: 10, decoration: BoxDecoration(color: const Color(0xFFDC2626), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)))),
          ]),
        ),
        const SizedBox(width: Gs.s2),
        // css .me-btn: the avatar fills the whole button
        _HeaderButton(
          key: const ValueKey('meBtn'),
          tooltip: context.t('myProfile'),
          onTap: () => context.go('/profile'),
          fill: uid == null ? null : uidColor(uid),
          child: uid == null ? const GsIcon('user', size: 20, color: Colors.white) : RhAvatarSquare(uid),
        ),
      ]),
    );
  }
}

/// css .bell-btn / .me-btn: 36 x 33, radius 8, rgba(255,255,255,.15) fill, 1px rgba(255,255,255,.25)
class _HeaderButton extends StatelessWidget {
  const _HeaderButton({super.key, required this.child, required this.onTap, required this.tooltip, this.fill, this.width = 36});
  final Widget child;
  final VoidCallback onTap;
  final String tooltip;
  final Color? fill;
  final double width;
  @override
  Widget build(BuildContext context) => GsPressable(
        onTap: onTap,
        semanticLabel: tooltip,
        child: Container(
          width: width,
          height: 34,
          alignment: Alignment.center,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: fill ?? Colors.white.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(Gs.rSm),
            border: Border.all(color: Colors.white.withValues(alpha: 0.25), width: Gs.bw),
          ),
          child: child,
        ),
      );
}

class _GroupBadge extends StatelessWidget {
  const _GroupBadge(this.name);
  final String name;
  @override
  Widget build(BuildContext context) => GsAvatar(name: name, uid: name, size: 28);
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
            title: Text(g.name, style: GsText.bodyMedium.copyWith(color: k.text, fontWeight: FontWeight.w700)),
            subtitle: Text('${ctx.t(g.isPublic ? 'groupPublic' : 'groupPrivate')} · ${ctx.t('role_${byGid[g.id]?.role.name ?? 'member'}')}', style: TextStyle(color: k.textMuted)),
            trailing: g.id == cur ? GsIcon('check', size: 20, color: k.accent) : null,
            onTap: () {
              ref.read(selectedGroupIdProvider.notifier).select(g.id);
              Navigator.of(ctx).pop();
            },
          ),
        const Divider(),
        ListTile(
          leading: const GsIcon('plus', size: 22),
          title: Text(ctx.t('createGroup')),
          onTap: () {
            Navigator.of(ctx).pop();
            context.push('/group-create');
          },
        ),
        ListTile(
          leading: const GsIcon('link', size: 22),
          title: Text(ctx.t('joinWithLink')),
          onTap: () {
            Navigator.of(ctx).pop();
            context.go('/groups');
          },
        ),
        ListTile(
          leading: const GsIcon('globe', size: 22),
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
