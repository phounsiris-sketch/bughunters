import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../logic/game_form.dart';
import '../logic/live_rules.dart';
import '../services/live_write_gate.dart';
import 'live_support.dart';

/// The Games tab body of the session detail (web sessionGamesTabHtml): the tournament card slot, the play mode,
/// the "Live score" and "Add score" buttons, the add/edit form, the summary and the list of saved matches.
///
/// P2 embeds it as the body of the Games tab: `SessionGamesTab(sessionId)`. `tournamentCard` is the slot for P4's
/// TournamentPanel (shown first, like the web). `openLive` replaces the default navigation to the live route.
class SessionGamesTab extends ConsumerStatefulWidget {
  const SessionGamesTab(this.sessionId, {super.key, this.tournamentCard, this.openLive});
  final String sessionId;
  final Widget? tournamentCard;
  final VoidCallback? openLive;

  @override
  ConsumerState<SessionGamesTab> createState() => _SessionGamesTabState();
}

class _SessionGamesTabState extends ConsumerState<SessionGamesTab> {
  GameForm? _form;
  bool _open = false;
  bool _saving = false;
  final _a = TextEditingController(), _b = TextEditingController(), _min = TextEditingController();
  final _scroll = GlobalKey();

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    _min.dispose();
    super.dispose();
  }

  void _sync() {
    final f = _form!;
    _a.text = f.a;
    _b.text = f.b;
    _min.text = f.minutes;
  }

  void _toast(String key, [Map<String, Object?>? args]) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t(key, args))));
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final gid = ref.watch(currentGroupIdProvider) ?? '';
    final uid = ref.watch(currentUidProvider) ?? '';
    final session = ref.watch(sessionByIdProvider((gid: gid, id: widget.sessionId)));
    if (session == null) return const SizedBox.shrink();
    final admin = (ref.watch(currentMemberProvider)?.role.isAdmin ?? false) || ref.watch(isSuperAdminProvider);
    final canAdd = session.players.contains(uid) || admin;
    final cap = capFromGroup(ref.watch(currentGroupProvider)?.raw['maxPoints']);
    final users = ref.watch(usersByIdProvider);
    String nameOf(String u) => users[u]?.name ?? u;
    final matches = [for (final m in ref.watch(groupMatchesProvider(gid)).value ?? const <MatchDoc>[]) if (m.sessionId == session.id) m]
      ..sort((x, y) => x.createdAtMs.compareTo(y.createdAtMs));
    final form = _form ??= GameForm.blank(session.id, session.gameType.wire);
    if (form.sessionId != session.id) {
      _form = GameForm.blank(session.id, session.gameType.wire);
    }
    if (form.id != null) _open = true;
    final ended = liveSessionOf(session).ended;
    final mode = session.raw['mode'] is String && (session.raw['mode'] as String).isNotEmpty ? session.raw['mode'] as String : 'competition';

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.tournamentCard != null) widget.tournamentCard!,
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
          Chip(label: Text(t('mode_$mode'))),
          Text(t('modeHint_$mode'), style: TextStyle(color: tk.textMuted, fontSize: 12)),
        ]),
      ),
      if (canAdd)
        Row(children: [
          if (!ended)
            Expanded(
              child: _Launch(key: const ValueKey('liveLaunch'), icon: Icons.scoreboard_outlined, label: t('lsTitle'), onTap: widget.openLive ?? () => context.push(Routes.livePath(session.id))),
            ),
          if (!ended) const SizedBox(width: 8),
          Expanded(
            child: _Launch(
              key: const ValueKey('addScoreBtn'),
              icon: Icons.leaderboard_outlined,
              label: t('addScore'),
              active: _open,
              onTap: () => setState(() => _open = !_open),
            ),
          ),
        ]),
      if (canAdd && _open) _formCard(context, tk, session, matches.length, cap, nameOf, gid, uid),
      _summary(tk, matches, nameOf),
      Padding(padding: const EdgeInsets.only(top: 12, bottom: 6), child: Text('${t('gamesTitle')} (${matches.length})', style: TextStyle(color: tk.textMuted, fontWeight: FontWeight.w800))),
      if (matches.isEmpty) Padding(padding: const EdgeInsets.all(14), child: Center(child: Text(t(canAdd ? 'gamesEmptyPlayer' : 'gamesEmpty'), textAlign: TextAlign.center, style: TextStyle(color: tk.textMuted)))),
      for (var i = matches.length - 1; i >= 0; i--) _matchRow(tk, matches[i], i + 1, uid, admin, nameOf, session),
    ]);
  }

  // ---------------------------------------------------------------- form

  Widget _formCard(BuildContext context, AppTokens tk, SessionDoc s, int n, int cap, String Function(String) nameOf, String gid, String uid) {
    final f = _form!;
    final msg = f.message(cap);
    String team(List<String> l, String side) => l.isEmpty ? '${t('team')} $side' : byNameAZ(l, nameOf).map(nameOf).join(' & ');
    Widget teamPick(String side) {
      final mine = side == 'A' ? f.teamA : f.teamB;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 8, bottom: 4), child: Text('${t('team')} $side (${mine.length}/${f.size})', style: TextStyle(color: tk.textSecondary, fontWeight: FontWeight.w700))),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final u in s.players)
            FilterChip(
              key: ValueKey('gf$side$u'),
              avatar: LiveAvatar(nameOf(u), uid: u, size: 20),
              label: Text(nameOf(u)),
              selected: mine.contains(u),
              onSelected: f.isTaken(side, u) ? null : (_) => setState(() => f.pick(side, u)),
            ),
        ]),
      ]);
    }

    Widget scoreBox(String k) => Expanded(
          child: Column(children: [
            Text(team(k == 'a' ? f.teamA : f.teamB, k.toUpperCase()), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: tk.textSecondary, fontSize: 12)),
            Row(children: [
              IconButton(key: ValueKey('gfMinus$k'), tooltip: '−1', onPressed: () => setState(() { f.step(k, -1, cap); _sync(); }), icon: const Icon(Icons.remove)),
              Expanded(
                child: TextField(
                  key: ValueKey('gfScore$k'),
                  controller: k == 'a' ? _a : _b,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  maxLength: 2,
                  style: TextStyle(color: tk.text, fontSize: 28, fontWeight: FontWeight.w800),
                  decoration: const InputDecoration(counterText: '', hintText: '–'),
                  onChanged: (v) {
                    final c = f.setScore(k, v);
                    if (c != v) {
                      final ctl = k == 'a' ? _a : _b;
                      ctl.value = TextEditingValue(text: c, selection: TextSelection.collapsed(offset: c.length));
                    }
                    setState(() {});
                  },
                ),
              ),
              IconButton(key: ValueKey('gfPlus$k'), tooltip: '+1', onPressed: () => setState(() { f.step(k, 1, cap); _sync(); }), icon: const Icon(Icons.add)),
            ]),
          ]),
        );

    final Widget msgW = switch (msg.kind) {
      'type' => Text(t('scoreTypeBoth', {'cap': cap}), style: TextStyle(color: tk.textMuted, fontSize: 12)),
      'bad' => Row(children: [Icon(Icons.warning_amber, size: 13, color: tk.red), const SizedBox(width: 4), Expanded(child: Text(t(msg.problem!.key, msg.problem!.args), key: const ValueKey('gfBad'), style: TextStyle(color: tk.red, fontSize: 12)))]),
      _ => Row(children: [
          Icon(Icons.check, size: 13, color: tk.accent),
          const SizedBox(width: 4),
          Expanded(child: Text(t('teamWinsScore', {'team': team(msg.winner == 'A' ? f.teamA : f.teamB, msg.winner!), 'score': msg.score}), key: const ValueKey('gfOk'), style: TextStyle(color: tk.accent, fontSize: 12))),
        ]),
    };

    return Card(
      key: _scroll,
      color: tk.card,
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Icon(Icons.leaderboard_outlined, size: 14, color: tk.accent), const SizedBox(width: 6), Text(f.id != null ? t('editGame') : t('gameN', {'n': n + 1}), style: TextStyle(color: tk.text, fontWeight: FontWeight.w800))]),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final x in ['md', 'wd', 'xd', 'singles'])
              ChoiceChip(key: ValueKey('gfType$x'), label: Text(t('gameType_$x')), selected: f.type == x, onSelected: (_) => setState(() => f.setType(x))),
          ]),
          teamPick('A'),
          teamPick('B'),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [scoreBox('a'), const Padding(padding: EdgeInsets.only(top: 40, left: 4, right: 4), child: Text('–')), scoreBox('b')]),
          msgW,
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('gfMinutes'),
            controller: _min,
            keyboardType: TextInputType.number,
            maxLength: 3,
            decoration: InputDecoration(labelText: t('timePlayed'), hintText: t('minutesExample'), counterText: ''),
            onChanged: (v) => f.minutes = v.replaceAll(RegExp(r'\D'), ''),
          ),
          const SizedBox(height: 10),
          FilledButton(key: const ValueKey('gfSave'), onPressed: _saving ? null : () => _save(s, cap, gid, uid), child: Text(t(f.id != null ? 'save' : 'saveGame'))),
          if (f.id != null) Padding(padding: const EdgeInsets.only(top: 8), child: OutlinedButton(key: const ValueKey('gfCancel'), onPressed: () => setState(() { _form = GameForm.blank(s.id, s.gameType.wire); _open = false; _sync(); }), child: Text(t('cancel')))),
        ]),
      ),
    );
  }

  Future<void> _save(SessionDoc s, int cap, String gid, String uid) async {
    final f = _form!;
    if (_saving) return; // a double tap must not write the game twice
    final block = f.blocker(cap);
    if (block != null) {
      _toast(block.key, block.args);
      return;
    }
    setState(() => _saving = true);
    final repos = ref.read(reposProvider);
    final now = DateTime.now().millisecondsSinceEpoch;
    try {
      if (f.id != null) {
        await liveWrite('update matches/${f.id}', () => repos.matches.patch(f.id!, f.update(uid: uid, now: now)));
      } else {
        final mode = s.raw['mode'] is String ? s.raw['mode'] as String : '';
        await liveWrite('create matches', () => repos.matches.create(f.newMatch(groupId: gid, date: s.date, mode: mode, uid: uid, now: now)));
      }
      _toast('gameSaved');
      final editing = f.id != null;
      // ready for the next game: same type, empty teams and score
      _form = GameForm.blank(s.id, s.gameType.wire)..type = f.type;
      _sync();
      if (editing) _open = false;
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(isWriteRefused(e) ? writeRefusedText() : "$e")));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---------------------------------------------------------------- summary and list

  Widget _summary(AppTokens tk, List<MatchDoc> list, String Function(String) nameOf) {
    if (list.isEmpty) return const SizedBox.shrink();
    final count = <String, int>{};
    for (final m in list) {
      for (final u in [...m.teamA, ...m.teamB]) {
        count[u] = (count[u] ?? 0) + 1;
      }
    }
    final rows = count.entries.toList()..sort((a, b) => b.value != a.value ? b.value.compareTo(a.value) : localeCompare(nameOf(a.key), nameOf(b.key)));
    final max = rows.first.value;
    return Card(
      key: const ValueKey('gamesSummary'),
      color: tk.card,
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [Icon(Icons.leaderboard_outlined, size: 14, color: tk.accent), const SizedBox(width: 6), Text(t('gamesSummary'), style: TextStyle(color: tk.text, fontWeight: FontWeight.w800))]),
          Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text('${list.length} ${t('gamesWord')} · ${rows.length} ${t('playersWord')}', style: TextStyle(color: tk.textSecondary))),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                SizedBox(width: 110, child: Text(nameOf(r.key), overflow: TextOverflow.ellipsis, style: TextStyle(color: tk.text))),
                Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: r.value / max, minHeight: 8, color: tk.accent, backgroundColor: tk.chipBg))),
                SizedBox(width: 28, child: Text('${r.value}', textAlign: TextAlign.right, style: TextStyle(color: tk.text, fontWeight: FontWeight.w700))),
              ]),
            ),
        ]),
      ),
    );
  }

  /// "18:42" today, else "8 Dec 18:42"
  String _when(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms), now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final hm = '${two(d.hour)}:${two(d.minute)}';
    if (d.year == now.year && d.month == now.month && d.day == now.day) return hm;
    const mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${mon[d.month - 1]} $hm';
  }

  Widget _matchRow(AppTokens tk, MatchDoc m, int no, String uid, bool admin, String Function(String) nameOf, SessionDoc s) {
    final tn = m.raw.containsKey('tid');
    final canEdit = !tn && (m.createdBy == uid || admin);
    final g = m.games.isEmpty ? const MatchGame(null, null) : m.games.first;
    final winner = g.a != null && g.b != null && g.a != g.b ? (g.a! > g.b! ? 'A' : 'B') : null;
    Widget side(String sd, List<String> team, int? pts) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: winner == sd ? tk.accent.withValues(alpha: 0.12) : null, borderRadius: BorderRadius.circular(10)),
            child: Column(children: [
              Text(team.isEmpty ? '${t('team')} $sd' : byNameAZ(team, nameOf).map(nameOf).join(' & '), textAlign: TextAlign.center, style: TextStyle(color: tk.text, fontWeight: winner == sd ? FontWeight.w800 : FontWeight.w500)),
              Text(pts?.toString() ?? '–', style: TextStyle(color: tk.text, fontSize: 26, fontWeight: FontWeight.w900)),
            ]),
          ),
        );
    final more = m.games.skip(1).map((x) => '${x.a}–${x.b}').join(', ');
    final by = tn
        ? t('tourBadge')
        : m.live
            ? '${t('countedBy')} ${nameOf(m.createdBy)}'
            : t('addedBy', {'name': nameOf(m.createdBy)});
    final upd = m.raw['updatedBy'] is String && (m.raw['updatedBy'] as String).isNotEmpty ? ' · ${t('editedBy', {'name': nameOf(m.raw['updatedBy'] as String)})}${m.raw['updatedAt'] is num ? ' ${_when((m.raw['updatedAt'] as num).toInt())}' : ''}' : '';
    return Card(
      key: ValueKey('match${m.id}'),
      color: tk.card,
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Text(t('gameN', {'n': no}), style: TextStyle(color: tk.text, fontWeight: FontWeight.w800)),
            const SizedBox(width: 8),
            Expanded(child: Text('${t('gameType_${m.type.wire}')}${m.minutes > 0 ? ' · ${m.minutes} ${t('minShort')}' : ''}', style: TextStyle(color: tk.textMuted, fontSize: 12))),
            if (canEdit) ...[
              IconButton(key: ValueKey('edit${m.id}'), tooltip: t('edit'), visualDensity: VisualDensity.compact, icon: const Icon(Icons.edit_outlined, size: 18), onPressed: () => _edit(m, s)),
              IconButton(key: ValueKey('del${m.id}'), tooltip: t('delete'), visualDensity: VisualDensity.compact, icon: const Icon(Icons.delete_outline, size: 18), onPressed: () => _delete(m)),
            ],
          ]),
          Row(children: [side('A', m.teamA, g.a), const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text('–')), side('B', m.teamB, g.b)]),
          if (more.isNotEmpty) Center(child: Text(more, style: TextStyle(color: tk.textMuted, fontSize: 12))),
          Padding(padding: const EdgeInsets.only(top: 6), child: Text('$by${m.createdAtMs > 0 && !tn ? ' ${_when(m.createdAtMs)}' : ''}$upd', style: TextStyle(color: tk.textMuted, fontSize: 12))),
        ]),
      ),
    );
  }

  void _edit(MatchDoc m, SessionDoc s) {
    final f = GameForm.edit(s.id, m.id, type: m.type.wire == 'any' ? 'md' : m.type.wire, teamA: m.teamA, teamB: m.teamB, games: [for (final g in m.games) (a: g.a, b: g.b)], minutes: m.minutes);
    if (f == null) {
      _toast('editMultiGame');
      return;
    }
    setState(() {
      _form = f;
      _open = true;
      _sync();
    });
  }

  Future<void> _delete(MatchDoc m) async {
    if (!await askYes(context, t('deleteMatchConfirm'), danger: true, yes: t('delete'))) return;
    try {
      await liveWrite('delete matches/${m.id}', () => ref.read(reposProvider).matches.remove(m.id));
      _toast('delete');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(isWriteRefused(e) ? writeRefusedText() : "$e")));
    }
  }
}

class _Launch extends StatelessWidget {
  const _Launch({super.key, required this.icon, required this.label, required this.onTap, this.active = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: active ? tk.primary : tk.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
            child: Column(children: [Icon(icon, size: 24, color: active ? Colors.white : tk.accent), const SizedBox(height: 4), Text(label, textAlign: TextAlign.center, style: TextStyle(color: active ? Colors.white : tk.text, fontWeight: FontWeight.w800))]),
          ),
        ),
      ),
    );
  }
}
