import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_wiring.dart';
import 'core/core.dart';
import 'features/account/theme/account_theme.dart' show AccountAppWrap, themeFor;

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
  installAccountSlots();
  // a write that nobody caught (read-only live build) shows a toast instead of failing silently
  installWriteRefusedNet();

  runApp(
    ProviderScope(
      // retry: null = a failed read shows its error at once instead of retrying silently.
      retry: (count, error) => null,
      overrides: [
        appEnvProvider.overrideWithValue(env),
        sharedPrefsProvider.overrideWithValue(prefs),
        i18nProvider.overrideWithValue(i18n),
        ...integrationOverrides(),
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
    final choice = ref.watch(themeChoiceProvider);
    final banner = envBannerBuilder(env);
    return I18nScope(
      i18n: i18n,
      child: MaterialApp.router(
        title: 'Godsmash',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: gsMessengerKey,
        theme: themeFor(choice),
        routerConfig: router,
        // The account package draws the special theme and the gates (verify e-mail, profile, lock) above the router;
        // every screen shows which environment this build uses (TEST DATA / LIVE - read only banner).
        builder: (context, child) => banner(context, AccountAppWrap(child: child)),
      ),
    );
  }
}
