/// Everything P1 to P6 import from the core package:  `import 'package:godsmash/core/core.dart';`
///
///  - environment:  [AppEnv], [GsEnv], `appEnvProvider`, `envBannerBuilder`
///  - data:         [GsRepos] (`reposProvider`), [CollectionRepo], [GuardedWriter], [WriteGuard], [FieldOp], [WriteOp]
///  - models:       UserDoc, SessionDoc, MatchDoc ... (see models/core_models.dart), enums, constants
///  - state:        auth, group context and shared data providers (state/providers.dart)
///  - router:       [Routes], [routeSpecs], [RouteTable], [PlaceholderScreen]
///  - i18n:         `t('key')`, `context.t('key')`, [I18n]
///  - theme:        [AppTokens], [AppPalettes], [Specials], [LiveColors], [Gs], `themeChoiceProvider`
///  - logic:        [computeLedger], [computeStats] (Elo), js_compat helpers
library;

export 'constants.dart';
export 'data/collection_repo.dart';
export 'data/guarded_writer.dart';
export 'data/repos.dart';
export 'data/rule_keys.dart';
export 'data/write_guard.dart';
export 'data/write_ops.dart';
export 'env/app_env.dart';
export 'env/env_banner.dart';
export 'i18n/dates.dart';
export 'i18n/i18n.dart';
export 'logic/elo.dart';
export 'logic/js_compat.dart';
export 'live/live_result.dart';
export 'logic/ledger.dart';
export 'models/core_models.dart';
export 'router/app_router.dart';
export 'router/redirect.dart';
export 'router/route_registry.dart';
export 'router/routes.dart';
export 'router/shell.dart';
export 'state/add_score_request.dart';
export 'state/group_context.dart';
export 'state/prefs.dart';
export 'state/providers.dart';
export 'theme/app_palettes.dart';
export 'theme/app_tokens.dart';
export 'theme/live_colors.dart';
export 'theme/gs_extras.dart';
export 'theme/gs_text.dart';
export 'theme/gs_theme.dart';
export 'theme/specials.dart';
export 'theme/theme_choice.dart';
export 'theme/type_scale.dart';
export 'widgets/shared.dart';
