import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../engine/live_engine.dart';
import '../logic/live_rules.dart';
import '../services/board_data.dart';
import '../services/live_backend.dart';
import '../services/live_store.dart';
import '../tour_port.dart';

// ------------------------------------------------------------------------------------------ strings

/// Text of a key: fl_* live strings are in assets/i18n/fl_en.json and fl_la.json (Lao is a draft, not native-reviewed).
String lt(String key, [Map<String, Object?>? args]) => t(key, args);

// ------------------------------------------------------------------------------------------ colours

Color colorOfHex(String h) => Color(0xFF000000 | int.parse(h.substring(1), radix: 16));

/// Team colours of the running theme: a special (dark) uses its LS_THEMES set, else the pair of the current palette
TeamColors teamColorsFor(ThemeChoice c) {
  final sp = c.dark && c.special.isNotEmpty ? LiveColors.specialIndex[c.special] : null;
  if (sp != null) return LiveColors.themes[sp];
  final id = c.dark ? c.palette : c.paletteLight;
  return LiveColors.paletteTeams[id] ?? LiveColors.themes[0];
}

int themeIdxFor(ThemeChoice c) => (c.dark && c.special.isNotEmpty ? LiveColors.specialIndex[c.special] : null) ?? 0;

/// The four colours of a board the scorer wrote (tc), else the LS_THEMES set it points to
TeamColors colorsOfBoard(Map<String, dynamic> board) {
  final tc = board['tc'];
  if (tc is List && tc.length == 4) {
    return TeamColors('', colorOfHex('${tc[0]}'), colorOfHex('${tc[1]}'), colorOfHex('${tc[2]}'), colorOfHex('${tc[3]}'));
  }
  final i = (board['theme'] as num?)?.toInt() ?? 0;
  return LiveColors.themes[i >= 0 && i < LiveColors.themes.length ? i : 0];
}

// ------------------------------------------------------------------------------------------ session mapping

LiveSession liveSessionOf(SessionDoc s) {
  var ended = s.status == 'completed' || s.status == 'cancelled';
  if (!ended && s.calculated) ended = openTransfers(s.toMap()).isEmpty; // web sessionStep 3: nothing left to pay
  final m = s.raw['mode'];
  return LiveSession(
    id: s.id,
    date: s.date,
    mode: m is String && m.isNotEmpty ? m : 'competition',
    gameType: s.gameType.wire,
    players: s.players,
    createdBy: s.createdBy,
    ended: ended,
    courtName: s.courtName,
  );
}

// ------------------------------------------------------------------------------------------ providers

final liveStoreProvider = Provider<LiveStore>((ref) => LiveStore(ref.watch(sharedPrefsProvider)));
final liveBackendProvider = Provider<LiveBackend>((ref) => RepoLiveBackend(ref.watch(reposProvider)));

/// A new engine wired to the app data. The screen owns it (create in initState, dispose with the screen).
/// All closures read the providers at call time, so the engine follows sessions, names and matches live.
LiveEngine createLiveEngine(WidgetRef ref, {void Function(LiveResult)? onFinish}) {
  String gid() => ref.read(currentGroupIdProvider) ?? '';
  String uid() => ref.read(currentUidProvider) ?? '';
  SessionDoc? sessionDoc(String sid) {
    for (final s in ref.read(groupSessionsProvider(gid())).value ?? const <SessionDoc>[]) {
      if (s.id == sid) return s;
    }
    return null;
  }

  String nameOf(String u) {
    final d = ref.read(usersByIdProvider)[u];
    return d == null ? u : d.name;
  }

  bool canEditSession(String sid) {
    final s = sessionDoc(sid);
    if (s == null) return false;
    return ref.read(canProvider('editSession')) || s.createdBy == uid();
  }

  return LiveEngine(
    inputs: LiveInputs(
      uid: uid(),
      groupId: gid(),
      meName: () => nameOf(uid()),
      cap: () => capFromGroup(ref.read(currentGroupProvider)?.raw['maxPoints']),
      session: (sid) {
        final s = sessionDoc(sid);
        return s == null ? null : liveSessionOf(s);
      },
      nameOf: nameOf,
      sessionMatches: (sid) => [for (final m in ref.read(groupMatchesProvider(gid())).value ?? const <MatchDoc>[]) if (m.sessionId == sid) m],
      canAddPlayers: (sid) => canEditSession(sid),
      canTake: (sid) {
        final s = sessionDoc(sid);
        if (s == null) return false;
        return s.players.contains(uid()) || s.createdBy == uid() || ref.read(canProvider('editSession'));
      },
      teamColors: () {
        final c = teamColorsFor(ref.read(themeChoiceProvider));
        return [hexOf(c.aFrom), hexOf(c.aTo), hexOf(c.bFrom), hexOf(c.bTo)];
      },
      themeIdx: themeIdxFor(ref.read(themeChoiceProvider)),
      roster: () => [for (final u in ref.read(usersByIdProvider).values) if (!u.manual || u.groupId == gid()) u.id],
      tourRunning: (sid) {
        final s = sessionDoc(sid);
        return s != null && ref.read(liveTourRunningProvider)(s.toMap());
      },
      canAddGuest: () => ref.read(canProvider('editConfig')),
      addGuest: (name) async {
        final low = name.toLowerCase();
        for (final u in ref.read(usersByIdProvider).values) {
          if (u.displayName.toLowerCase() == low) return (result: AddGuestResult.exists, uid: null);
        }
        try {
          final id = await ref.read(reposProvider).users.create({
            'displayName': name,
            'phone': null,
            'email': null,
            'avatarUrl': null,
            'groupId': gid(),
            'manual': true,
            'createdBy': uid(),
            'createdAt': FieldOp.serverTimestamp,
          });
          return (result: AddGuestResult.ok, uid: id);
        } catch (_) {
          return (result: AddGuestResult.failed, uid: null);
        }
      },
      joinSession: (sid, u) async {
        final s = sessionDoc(sid);
        if (s == null) return false;
        try {
          await ref.read(reposProvider).sessions.patch(sid, {'players': [...s.players, u]});
          return true;
        } catch (_) {
          return false;
        }
      },
    ),
    backend: ref.read(liveBackendProvider),
    store: ref.read(liveStoreProvider),
    onFinish: onFinish,
    tourPort: ref.read(liveTourPortProvider),
  );
}

// ------------------------------------------------------------------------------------------ small widgets

/// The shared avatar (core GsAvatar: same colour per person as the web colorFor)
class LiveAvatar extends ConsumerWidget {
  const LiveAvatar(this.name, {super.key, this.size = 26, this.uid = ''});
  final String name;
  final String uid;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      uid.isEmpty ? GsAvatar(name: name, uid: name, size: size) : GsPersonAvatar(uid: uid, size: size, fallbackName: name);
}

/// avatar + name (the PersonChip rule: photo AND name)
class LivePerson extends StatelessWidget {
  const LivePerson(this.uid, this.name, {super.key, this.size = 26, this.color});
  final String uid;
  final String name;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        LiveAvatar(name, size: size, uid: uid),
        const SizedBox(width: 6),
        Flexible(child: Text(name, overflow: TextOverflow.ellipsis, style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w600))),
      ]);
}

