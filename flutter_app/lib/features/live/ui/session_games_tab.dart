import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../logic/game_form.dart';
import '../logic/live_rules.dart';
import '../services/live_write_gate.dart';
import 'live_chrome.dart';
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
  void initState() {
    super.initState();
    // the bottom bar "Add score" of the session screen opens the form on arrival
    if (ref.read(addScoreRequestProvider) == widget.sessionId) {
      _open = true;
      Future.microtask(() => ref.read(addScoreRequestProvider.notifier).request(null));
    }
  }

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
      // css `.games-mode`: outlined mode pill + hint
      Padding(
        padding: const EdgeInsets.fromLTRB(2, 8, 2, 10),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), border: Border.all(color: tk.primary, width: 1.5)),
            child: Text(t('mode_$mode'), style: TextStyle(color: tk.accentText(Theme.of(context).brightness), fontSize: 13, fontWeight: FontWeight.w500)),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(t('modeHint_$mode'), style: TextStyle(color: tk.textMuted, fontSize: 13))),
        ]),
      ),
      if (canAdd)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(children: [
            if (!ended) Expanded(child: _Launch(key: const ValueKey('liveLaunch'), icon: 'scoreboard', label: t('lsTitle'), onTap: widget.openLive ?? () => context.push(Routes.livePath(session.id)))),
            if (!ended) const SizedBox(width: 10),
            Expanded(child: _Launch(key: const ValueKey('addScoreBtn'), icon: 'ranking', label: t('addScore'), active: _open, onTap: () => setState(() => _open = !_open))),
          ]),
        ),
      if (canAdd && _open) _formCard(context, tk, session, matches.length, cap, nameOf, gid, uid),
      _summary(tk, matches, nameOf),
      Padding(padding: const EdgeInsets.only(top: 4, bottom: 8), child: Text('${t('gamesTitle')} (${matches.length})', style: GsText.cardTitle.copyWith(color: tk.accentText(Theme.of(context).brightness)))),
      if (matches.isEmpty) Padding(padding: const EdgeInsets.all(14), child: Center(child: Text(t(canAdd ? 'gamesEmptyPlayer' : 'gamesEmpty'), textAlign: TextAlign.center, style: TextStyle(color: tk.textMuted, fontSize: 13)))),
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
        Padding(padding: const EdgeInsets.only(top: 10, bottom: 6), child: Text('${t('team')} $side (${mine.length}/${f.size})', style: GsText.formLabel.copyWith(color: tk.textSecondary))),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final u in s.players)
            Opacity(
              opacity: f.isTaken(side, u) ? Gs.opDisabled : 1,
              child: GsPressable(
                key: ValueKey('gf$side$u'),
                onTap: f.isTaken(side, u) ? null : () => setState(() => f.pick(side, u)),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 36),
                  padding: const EdgeInsets.fromLTRB(4, 3, 12, 3),
                  decoration: BoxDecoration(
                    color: mine.contains(u) ? tk.primary : tk.chipBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: mine.contains(u) ? tk.primary : tk.border),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    LiveAvatar(nameOf(u), uid: u, size: 20),
                    const SizedBox(width: 6),
                    Text(nameOf(u), style: TextStyle(color: mine.contains(u) ? Colors.white : tk.textSecondary, fontSize: 13, fontWeight: FontWeight.w500)),
                  ]),
                ),
              ),
            ),
        ]),
      ]);
    }

    Widget step(String key, String icon, String tip, VoidCallback f0) => GsPressable(
          key: ValueKey(key),
          onTap: f0,
          semanticLabel: tip,
          child: Container(width: 40, height: 40, alignment: Alignment.center, decoration: BoxDecoration(color: tk.surface, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: tk.border)), child: GsIcon(icon, size: 18, color: tk.text)),
        );

    Widget scoreBox(String k) => Expanded(
          child: Column(children: [
            Text(team(k == 'a' ? f.teamA : f.teamB, k.toUpperCase()), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: tk.textSecondary, fontSize: 12)),
            const SizedBox(height: 6),
            Row(children: [
              step('gfMinus$k', 'minus', '−1', () => setState(() { f.step(k, -1, cap); _sync(); })),
              Expanded(
                child: TextField(
                  key: ValueKey('gfScore$k'),
                  controller: k == 'a' ? _a : _b,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  maxLength: 2,
                  style: TextStyle(color: tk.text, fontSize: 28, fontWeight: FontWeight.w800),
                  decoration: const InputDecoration(isDense: true, counterText: '', hintText: '–', contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 8)),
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
              step('gfPlus$k', 'plus', '+1', () => setState(() { f.step(k, 1, cap); _sync(); })),
            ]),
          ]),
        );

    final b = Theme.of(context).brightness;
    final Widget msgW = switch (msg.kind) {
      'type' => Text(t('scoreTypeBoth', {'cap': cap}), style: TextStyle(color: tk.textMuted, fontSize: 12)),
      'bad' => Row(children: [GsIcon('warning', size: 13, color: tk.dangerText(b)), const SizedBox(width: 4), Expanded(child: Text(t(msg.problem!.key, msg.problem!.args), key: const ValueKey('gfBad'), style: TextStyle(color: tk.dangerText(b), fontSize: 12)))]),
      _ => Row(children: [
          GsIcon('check', size: 13, color: tk.okText(b)),
          const SizedBox(width: 4),
          Expanded(child: Text(t('teamWinsScore', {'team': team(msg.winner == 'A' ? f.teamA : f.teamB, msg.winner!), 'score': msg.score}), key: const ValueKey('gfOk'), style: TextStyle(color: tk.okText(b), fontSize: 12))),
        ]),
    };

    return GsCard(
      key: _scroll,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [LsPlate('ranking', color: tk.blue, size: 26), const SizedBox(width: 10), Text(f.id != null ? t('editGame') : t('gameN', {'n': n + 1}), style: GsText.cardTitle.copyWith(color: tk.accentText(b)))]),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final x in ['md', 'wd', 'xd', 'singles']) GsChip(t('gameType_$x'), key: ValueKey('gfType$x'), selected: f.type == x, onTap: () => setState(() => f.setType(x))),
        ]),
        teamPick('A'),
        teamPick('B'),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [scoreBox('a'), Padding(padding: const EdgeInsets.only(top: 40, left: 6, right: 6), child: Text('–', style: TextStyle(color: tk.textMuted, fontSize: 18))), scoreBox('b')]),
        const SizedBox(height: 6),
        msgW,
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('gfMinutes'),
          controller: _min,
          keyboardType: TextInputType.number,
          maxLength: 3,
          style: GsText.input.copyWith(color: tk.text),
          decoration: InputDecoration(labelText: t('timePlayed'), hintText: t('minutesExample'), counterText: ''),
          onChanged: (v) => f.minutes = v.replaceAll(RegExp(r'\D'), ''),
        ),
        const SizedBox(height: 14),
        GsButton(key: const ValueKey('gfSave'), label: t(f.id != null ? 'save' : 'saveGame'), onPressed: _saving ? null : () => _save(s, cap, gid, uid)),
        if (f.id != null) Padding(padding: const EdgeInsets.only(top: 8), child: GsButton(key: const ValueKey('gfCancel'), label: t('cancel'), kind: GsButtonKind.ghost, onPressed: () => setState(() { _form = GameForm.blank(s.id, s.gameType.wire); _open = false; _sync(); }))),
      ]),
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
    return GsCard(
      key: const ValueKey('gamesSummary'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [LsPlate('ranking', color: tk.blue), const SizedBox(width: 10), GsSectionTitle(t('gamesSummary'))]),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '${list.length}', style: TextStyle(color: tk.text, fontSize: 18, fontWeight: FontWeight.w700)),
            TextSpan(text: ' ${t('gamesWord')} · ${rows.length} ${t('playersWord')}'),
          ]), style: TextStyle(color: tk.textMuted, fontSize: 13)),
        ),
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(flex: 38, child: Text(nameOf(r.key), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: tk.text, fontSize: 13))),
              const SizedBox(width: 8),
              Expanded(
                flex: 62,
                child: Row(children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Container(
                        height: 8,
                        color: tk.border,
                        alignment: Alignment.centerLeft,
                        // css `.gs-bar i`: 90deg #00897b -> #2563eb
                        child: FractionallySizedBox(widthFactor: r.value / max, child: Container(decoration: BoxDecoration(gradient: LinearGradient(colors: [tk.primary, tk.blue])))),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(width: 24, child: Text('${r.value}', textAlign: TextAlign.right, style: TextStyle(color: tk.text, fontSize: 13, fontWeight: FontWeight.w700))),
                ]),
              ),
            ]),
          ),
      ]),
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
              Text(team.isEmpty ? '${t('team')} $sd' : byNameAZ(team, nameOf).map(nameOf).join(' & '), textAlign: TextAlign.center, style: TextStyle(color: tk.text, fontSize: 13, fontWeight: winner == sd ? FontWeight.w700 : FontWeight.w500)),
              Text(pts?.toString() ?? '–', style: TextStyle(color: winner == sd ? tk.accent : tk.text, fontSize: 26, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()])),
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
    // table row actions = icon buttons (pencil / trash), never text
    Widget iconBtn(String key, String icon, String tip, Color c, VoidCallback f) => Tooltip(
          message: tip,
          child: GsPressable(key: ValueKey(key), onTap: f, semanticLabel: tip, child: SizedBox(width: 40, height: 40, child: Center(child: GsIcon(icon, size: 18, color: c)))),
        );
    return GsCard(
      key: ValueKey('match${m.id}'),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 12),
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text(t('gameN', {'n': no}), style: TextStyle(color: tk.text, fontSize: 14, fontWeight: FontWeight.w700)),
          const SizedBox(width: 8),
          Expanded(child: Text('${t('gameType_${m.type.wire}')}${m.minutes > 0 ? ' · ${m.minutes} ${t('minShort')}' : ''}', style: TextStyle(color: tk.textMuted, fontSize: 12))),
          if (canEdit) ...[
            iconBtn('edit${m.id}', 'edit', t('edit'), tk.textSecondary, () => _edit(m, s)),
            iconBtn('del${m.id}', 'trash', t('delete'), tk.red, () => _delete(m)),
          ] else
            const SizedBox(height: 8),
        ]),
        Padding(
          padding: const EdgeInsets.only(right: 4),
          child: Row(children: [side('A', m.teamA, g.a), Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text('–', style: TextStyle(color: tk.textMuted))), side('B', m.teamB, g.b)]),
        ),
        if (more.isNotEmpty) Center(child: Text(more, style: TextStyle(color: tk.textMuted, fontSize: 12))),
        Padding(padding: const EdgeInsets.only(top: 6, right: 4), child: Text('$by${m.createdAtMs > 0 && !tn ? ' ${_when(m.createdAtMs)}' : ''}$upd', style: TextStyle(color: tk.textMuted, fontSize: 12))),
      ]),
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

/// css `.games-links .btn-secondary` as a big tile: surface fill, 2px primary border, glyph + label
class _Launch extends StatelessWidget {
  const _Launch({super.key, required this.icon, required this.label, required this.onTap, this.active = false});
  final String icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return GsPressable(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 77),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(color: active ? tk.primary : tk.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: tk.primary, width: 2)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          GsIcon(icon, size: 24, color: active ? Colors.white : tk.accent),
          const SizedBox(height: 6),
          Text(label, textAlign: TextAlign.center, style: TextStyle(color: active ? Colors.white : tk.text, fontSize: 16, fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }
}
