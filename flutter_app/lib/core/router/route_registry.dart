import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';
import 'routes.dart';

/// A screen builder for a route. `state.pathParameters` and `state.uri.queryParameters` carry the route params.
typedef GsRouteBuilder = Widget Function(BuildContext context, GoRouterState state);

/// Where feature packages plug their screens in WITHOUT editing core: `lib/app_routes.dart` returns a map from route
/// name (see [Routes]) to builder. Any route without an entry shows a [PlaceholderScreen].
typedef RouteTable = Map<String, GsRouteBuilder>;

/// The screen shown for a route that is not built yet: its name and "coming in Pn".
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({super.key, required this.spec, this.state});
  final RouteSpec spec;
  final GoRouterState? state;

  @override
  Widget build(BuildContext context) {
    final params = state?.pathParameters ?? const <String, String>{};
    final query = state?.uri.queryParameters ?? const <String, String>{};
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(spec.name)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.construction_outlined, size: 48, color: scheme.onSurfaceVariant),
              const SizedBox(height: 12),
              Text(spec.name, key: const ValueKey('placeholderName'), style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(spec.path, style: TextStyle(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 12),
              Text(
                context.t('fl_comingIn', {'pkg': spec.package}),
                key: const ValueKey('placeholderComing'),
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              if (params.isNotEmpty || query.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('${{...params, ...query}}', style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown while the sign-in state is being read.
class CoreSplashScreen extends StatelessWidget {
  const CoreSplashScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator()));
}
