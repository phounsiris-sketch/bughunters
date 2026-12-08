import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';
import '../state/providers.dart';
import 'redirect.dart';
import 'route_registry.dart';
import 'routes.dart';
import 'shell.dart';

/// Feature packages provide their builders here (lib/app_routes.dart), core never imports a feature.
final routeTableProvider = Provider<RouteTable>((ref) => const <String, GsRouteBuilder>{});

/// How the shell (header, bottom bar, + button) is drawn around the pages of the shell routes. Core ships the plain
/// 5-tab [AppShell]; lib/app_wiring.dart overrides this with the P5 shell wrapped in the app-level helpers.
typedef ShellBuilder = Widget Function(BuildContext context, String location, Widget child);

final shellBuilderProvider = Provider<ShellBuilder>((ref) => (context, location, child) => AppShell(location: location, child: child));

/// The root navigator, so code outside the widget tree (the tournament asking for a live game) can push a full-screen page.
final rootNavigatorKeyProvider = Provider<GlobalKey<NavigatorState>>((ref) => GlobalKey<NavigatorState>(debugLabel: 'root'));

/// Built-in screens that exist before the packages land. Core ships only the splash; `main.dart` overrides this
/// with the F0 prototype screens (login, home, session). A feature package that registers the same route name
/// in [routeTableProvider] wins over these.
final builtInRoutesProvider = Provider<RouteTable>(
  (ref) => <String, GsRouteBuilder>{Routes.splash: (context, state) => const CoreSplashScreen()},
);

/// The app's router. Rebuilds nothing: it listens to auth and group state and re-runs the redirect.
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.onDispose(refresh.dispose);
  ref.listen(authUserProvider, (_, _) => refresh.value++);
  ref.listen(myMembershipsProvider, (_, _) => refresh.value++);
  ref.listen(currentGroupIdProvider, (_, _) => refresh.value++);
  final table = {...ref.watch(builtInRoutesProvider), ...ref.watch(routeTableProvider)};
  return buildRouter(
    table: table,
    refresh: refresh,
    shell: ref.watch(shellBuilderProvider),
    navigatorKey: ref.watch(rootNavigatorKeyProvider),
    state: () {
      final auth = ref.read(authUserProvider);
      final ms = ref.read(myMembershipsProvider);
      return (
        authKnown: auth.hasValue || auth.hasError,
        signedIn: auth.value != null,
        groupsKnown: ms.hasValue || ms.hasError,
        currentGroupId: ref.read(currentGroupIdProvider),
      );
    },
  );
});

/// Router from a table and a state reader (tests build one with fake state).
GoRouter buildRouter({
  required RouteTable table,
  required Listenable refresh,
  required ({bool authKnown, bool signedIn, bool groupsKnown, String? currentGroupId}) Function() state,
  String initialLocation = '/splash',
  ShellBuilder? shell,
  GlobalKey<NavigatorState>? navigatorKey,
}) {
  GoRoute routeOf(RouteSpec spec) => GoRoute(
        name: spec.name,
        path: spec.path,
        builder: (context, st) {
          final b = table[spec.name];
          return b != null ? b(context, st) : PlaceholderScreen(spec: spec, state: st);
        },
      );
  final shellSpecs = routeSpecs.where((s) => s.shell).toList();
  final fullSpecs = routeSpecs.where((s) => !s.shell).toList();
  return GoRouter(
    navigatorKey: navigatorKey,
    initialLocation: initialLocation,
    refreshListenable: refresh,
    redirect: (context, st) {
      final s = state();
      return gsRedirect(
        location: st.uri.toString(),
        authKnown: s.authKnown,
        signedIn: s.signedIn,
        groupsKnown: s.groupsKnown,
        currentGroupId: s.currentGroupId,
      );
    },
    routes: [
      ShellRoute(
        builder: (context, st, child) => shell != null ? shell(context, st.uri.path, child) : AppShell(location: st.uri.path, child: child),
        routes: [for (final s in shellSpecs) routeOf(s)],
      ),
      for (final s in fullSpecs) routeOf(s),
    ],
    errorBuilder: (context, st) => Scaffold(
      appBar: AppBar(title: Text(context.t('fl_notFound'))),
      body: Center(child: Text(st.uri.toString())),
    ),
  );
}
