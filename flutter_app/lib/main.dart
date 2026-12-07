import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_routes.dart';
import 'core/core.dart';
import 'legacy_routes.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Which Firebase project this build talks to: --dart-define=GS_ENV=test|live (default test).
  final AppEnv env;
  try {
    env = AppEnv.fromDefines();
    env.validate();
  } on EnvConfigError catch (e) {
    runApp(ConfigErrorApp(message: e.message));
    return;
  }

  await Firebase.initializeApp(options: env.firebaseOptions());
  final prefs = await SharedPreferences.getInstance();
  final i18n = await I18n.load(prefs: prefs);

  runApp(
    ProviderScope(
      // retry: null = a failed read shows its error at once instead of retrying silently.
      retry: (count, error) => null,
      overrides: [
        appEnvProvider.overrideWithValue(env),
        sharedPrefsProvider.overrideWithValue(prefs),
        i18nProvider.overrideWithValue(i18n),
        builtInRoutesProvider.overrideWithValue(legacyRoutes()),
        routeTableProvider.overrideWithValue(featureRoutes()),
      ],
      child: const GodsmashApp(),
    ),
  );
}

class GodsmashApp extends ConsumerWidget {
  const GodsmashApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final env = ref.watch(appEnvProvider);
    final i18n = ref.watch(i18nProvider);
    return I18nScope(
      i18n: i18n,
      child: MaterialApp.router(
        title: 'Godsmash',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        routerConfig: router,
        // Every screen shows which environment this build uses (a TEST DATA banner when env=test).
        builder: envBannerBuilder(env),
      ),
    );
  }
}
