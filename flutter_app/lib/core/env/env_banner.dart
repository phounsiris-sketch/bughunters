import 'package:material_ui/material_ui.dart';

import 'app_env.dart';

/// Use as `MaterialApp.router(builder: envBannerBuilder(env))`. Every screen of every build shows which
/// environment it is on: a full-width orange "TEST DATA" strip for env=test, a small strip for live
/// ("LIVE - read only" or "LIVE - writes ON" in red).
Widget Function(BuildContext, Widget?) envBannerBuilder(AppEnv env) {
  return (BuildContext context, Widget? child) => EnvBanner(env: env, child: child ?? const SizedBox.shrink());
}

class EnvBanner extends StatelessWidget {
  const EnvBanner({super.key, required this.env, required this.child});
  final AppEnv env;
  final Widget child;

  /// The store/release build (GS_RELEASE=true on live) shows no banner.
  static const bool releaseBuild = bool.fromEnvironment('GS_RELEASE', defaultValue: false);

  @override
  Widget build(BuildContext context) {
    if (releaseBuild && env.isLive) return child;
    final test = env.isTest;
    final danger = env.isLive && env.allowLiveWrites;
    final bg = test ? const Color(0xFFF59E0B) : (danger ? const Color(0xFFDC2626) : const Color(0xFF1E293B));
    final fg = test ? const Color(0xFF1A1205) : const Color(0xFFFFFFFF);
    return Column(
      children: [
        Material(
          key: const ValueKey('envBanner'),
          color: bg,
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              width: double.infinity,
              height: test ? 22 : 18,
              child: Center(
                child: Text(
                  test ? '${env.label}  -  ${env.projectId}' : env.label,
                  style: TextStyle(color: fg, fontSize: test ? 12 : 11, fontWeight: FontWeight.w800, letterSpacing: 0.6),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(context: context, removeTop: true, child: child),
        ),
      ],
    );
  }
}

/// Full-screen message when the build configuration is wrong (a test build without its web config).
class ConfigErrorApp extends StatelessWidget {
  const ConfigErrorApp({super.key, required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.settings_suggest_outlined, size: 48),
                    const SizedBox(height: 12),
                    Text('Build configuration missing', style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 12),
                    SelectableText(message),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
