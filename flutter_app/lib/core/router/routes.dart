/// Route names = the web page ids (js/router.js), so docs and tests map 1:1. Paths are from the shared contract.
///
/// Navigate by name: `context.goNamed(Routes.home)`, `context.pushNamed(Routes.sessionDetail, pathParameters: {'id': id})`,
/// or with the path helpers: `context.go(Routes.sessionPath(id, tab: 'bill'))`.
class Routes {
  Routes._();

  static const auth = 'auth';
  static const lock = 'lock';
  static const splash = 'splash';
  static const home = 'home';
  static const games = 'games';
  static const stats = 'stats';
  static const public = 'public';
  static const settings = 'settings';
  static const polls = 'polls';
  static const pollCreate = 'poll-create';
  static const sessions = 'sessions';
  static const sessionCreate = 'session-create';
  static const sessionDetail = 'session-detail';
  static const payments = 'payments';
  static const dashboard = 'dashboard';
  static const matchesAll = 'matches-all';
  static const matches = 'matches';
  static const matchRecord = 'match-record';
  static const user = 'user';
  static const profile = 'profile';
  static const profileSub = 'profile-sub';
  static const config = 'config';
  static const trash = 'trash';
  static const reports = 'reports';
  static const groups = 'groups';
  static const groupCreate = 'group-create';
  static const groupSettings = 'group-settings';
  static const groupMembers = 'group-members';
  static const gameCreate = 'game-create';
  static const health = 'health';
  static const workout = 'workout';
  static const live = 'live';
  static const tournament = 'tournament';
  static const join = 'join';

  // ---- path helpers (query tabs as in the contract) ----
  static String homePath() => '/home';
  static String gamesPath() => '/games';
  static String statsPath({String? tab}) => _q('/stats', tab);
  static String publicPath({String? tab}) => _q('/public', tab);
  static String sessionPath(String id, {String? tab}) => _q('/session/${Uri.encodeComponent(id)}', tab);
  static String dashboardPath({String? tab}) => _q('/dashboard', tab);
  static String userPath(String uid) => '/user/${Uri.encodeComponent(uid)}';
  static String profileSubPath(String sub) => '/profile/$sub';
  static String configPath(String tab) => '/config/$tab';
  static String workoutPath(String id) => '/workout/${Uri.encodeComponent(id)}';
  static String livePath(String sid) => '/live/${Uri.encodeComponent(sid)}';
  static String tournamentPath(String sid) => '/tournament/${Uri.encodeComponent(sid)}';

  /// Deep link replacing the web `#join=gid.code`
  static String joinPath(String gid, String code) => '/join/${Uri.encodeComponent('$gid.$code')}';

  static String _q(String path, String? tab) => tab == null ? path : '$path?tab=$tab';
}

/// The five bottom navigation tabs (web ids nav-dashboard, nav-games, nav-stats, nav-public, nav-settings)
enum NavTab { home, games, stats, public, settings }

/// One route of the app
class RouteSpec {
  const RouteSpec({
    required this.name,
    required this.path,
    required this.package,
    this.groupPage = false,
    this.publicZone = false,
    this.shell = true,
    this.tab,
  });

  /// Web page id
  final String name;

  /// go_router path with `:param` segments
  final String path;

  /// Feature package that builds the screen: P0 (core, built in), P1 account, P2 bill, P3 live, P4 tournament,
  /// P5 rank_home, P6 places_social
  final String package;

  /// js GROUP_PAGES: needs a current group, else redirects to /groups
  final bool groupPage;

  /// js PUBLIC_PAGES: public zone (different header colour)
  final bool publicZone;

  /// Shown inside the shell (bottom navigation). Auth, lock, splash, live and join are full screen.
  final bool shell;

  /// js navOf: the bottom tab that is active on this page
  final NavTab? tab;

  /// Does [location] (a path, query ignored) belong to this route?
  bool matches(String location) {
    final p = location.split('?').first.split('#').first;
    final pattern = '^${path.replaceAllMapped(RegExp(r':[A-Za-z]+'), (_) => '[^/]+')}/?\$';
    return RegExp(pattern).hasMatch(p);
  }
}

/// All routes (the contract, section 4c). `package` tells a placeholder who is building it.
const List<RouteSpec> routeSpecs = [
  RouteSpec(name: Routes.auth, path: '/auth', package: 'P1', shell: false),
  RouteSpec(name: Routes.lock, path: '/lock', package: 'P1', shell: false),
  RouteSpec(name: Routes.splash, path: '/splash', package: 'P0', shell: false),
  RouteSpec(name: Routes.home, path: '/home', package: 'P5', groupPage: true, tab: NavTab.home),
  RouteSpec(name: Routes.games, path: '/games', package: 'P5', groupPage: true, tab: NavTab.games),
  RouteSpec(name: Routes.stats, path: '/stats', package: 'P5', groupPage: true, tab: NavTab.stats),
  RouteSpec(name: Routes.public, path: '/public', package: 'P6', publicZone: true, tab: NavTab.public),
  RouteSpec(name: Routes.settings, path: '/settings', package: 'P1', tab: NavTab.settings),
  RouteSpec(name: Routes.polls, path: '/polls', package: 'P2', groupPage: true, tab: NavTab.games),
  RouteSpec(name: Routes.pollCreate, path: '/poll-create', package: 'P2', groupPage: true, tab: NavTab.games),
  RouteSpec(name: Routes.sessions, path: '/sessions', package: 'P2', groupPage: true, tab: NavTab.games),
  RouteSpec(name: Routes.sessionCreate, path: '/session-create', package: 'P2', groupPage: true, tab: NavTab.games),
  RouteSpec(name: Routes.sessionDetail, path: '/session/:id', package: 'P2', groupPage: true, tab: NavTab.games),
  RouteSpec(name: Routes.payments, path: '/payments', package: 'P2', groupPage: true, tab: NavTab.home),
  RouteSpec(name: Routes.dashboard, path: '/dashboard', package: 'P2', groupPage: true, tab: NavTab.home),
  RouteSpec(name: Routes.matchesAll, path: '/matches-all', package: 'P5', groupPage: true, tab: NavTab.stats),
  RouteSpec(name: Routes.matches, path: '/matches', package: 'P5', groupPage: true, tab: NavTab.games),
  RouteSpec(name: Routes.matchRecord, path: '/match-record', package: 'P5', groupPage: true, tab: NavTab.games),
  RouteSpec(name: Routes.user, path: '/user/:uid', package: 'P1', tab: NavTab.settings),
  RouteSpec(name: Routes.profile, path: '/profile', package: 'P1', tab: NavTab.settings),
  RouteSpec(name: Routes.profileSub, path: '/profile/:sub', package: 'P1', tab: NavTab.settings),
  RouteSpec(name: Routes.config, path: '/config/:tab', package: 'P1', groupPage: true, tab: NavTab.settings),
  RouteSpec(name: Routes.trash, path: '/trash', package: 'P1', tab: NavTab.settings),
  RouteSpec(name: Routes.reports, path: '/reports', package: 'P6', groupPage: true, tab: NavTab.settings),
  RouteSpec(name: Routes.groups, path: '/groups', package: 'P1', tab: NavTab.settings),
  RouteSpec(name: Routes.groupCreate, path: '/group-create', package: 'P1', tab: NavTab.settings),
  RouteSpec(name: Routes.groupSettings, path: '/group-settings', package: 'P1', groupPage: true, tab: NavTab.settings),
  RouteSpec(name: Routes.groupMembers, path: '/group-members', package: 'P1', groupPage: true, tab: NavTab.settings),
  RouteSpec(name: Routes.gameCreate, path: '/game-create', package: 'P6', publicZone: true, tab: NavTab.public),
  RouteSpec(name: Routes.health, path: '/health', package: 'P6', groupPage: true, tab: NavTab.home),
  RouteSpec(name: Routes.workout, path: '/workout/:id', package: 'P6', groupPage: true, tab: NavTab.home),
  RouteSpec(name: Routes.live, path: '/live/:sid', package: 'P3', shell: false),
  RouteSpec(name: Routes.tournament, path: '/tournament/:sid', package: 'P4', groupPage: true, tab: NavTab.games),
  RouteSpec(name: Routes.join, path: '/join/:gidCode', package: 'P1', shell: false),
];

RouteSpec? specByName(String name) {
  for (final s in routeSpecs) {
    if (s.name == name) return s;
  }
  return null;
}

/// The spec of a location (first match; `/profile` before `/profile/:sub` is safe because patterns are anchored)
RouteSpec? specForLocation(String location) {
  for (final s in routeSpecs) {
    if (s.matches(location)) return s;
  }
  return null;
}
