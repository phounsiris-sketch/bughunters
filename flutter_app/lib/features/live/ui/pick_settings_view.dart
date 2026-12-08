import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../engine/live_engine.dart';
import 'count_view.dart' show boLabel;
import 'live_chrome.dart';
import 'live_support.dart';

const _months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
const _days = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];

/// css `.ls-bar`: brand gradient, back chevron, title + subline (shared by pick and settings)
Widget _bar(BuildContext context, {required String title, String? sub, required VoidCallback onBack, String? backLabel}) => GsHeader(
      bar: true,
      title: title,
      subtitle: sub,
      leading: GsPressable(
        onTap: onBack,
        semanticLabel: backLabel,
        child: const SizedBox(width: 44, height: 44, child: Center(child: GsIcon('back', size: 24, color: Colors.white))),
      ),
    );

/// css `.ls-foot`
Widget _foot(BuildContext context, Widget child) {
  final tk = AppTokens.of(context);
  return Container(
    decoration: BoxDecoration(color: tk.surface, border: Border(top: BorderSide(color: tk.border))),
    padding: EdgeInsets.fromLTRB(16, 12, 16, 14 + MediaQuery.paddingOf(context).bottom),
    child: child,
  );
}

/// Step 1: which game (session) is this score for? Plus the practice entry.
class PickView extends StatelessWidget {
  const PickView({super.key, required this.engine, required this.sessions, required this.onClose, required this.onChoose});
  final LiveEngine engine;

  /// Sessions that can be counted (today or earlier, not cancelled, not done), newest first
  final List<LiveSession> sessions;
  final VoidCallback onClose;
  final void Function(String sid) onChoose;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final today = DateTime.now();
    final iso = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    return Scaffold(
      backgroundColor: tk.bg,
      body: Column(children: [
        _bar(context, title: t('lsPickGame'), sub: t('lsPickGameHint'), onBack: onClose, backLabel: t('lsExit')),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 24), children: [
            // css `.ls-try`: dashed primary border
            GsPressable(
              key: const ValueKey('tryBtn'),
              onTap: engine.tryPractice,
              child: LsDashedBorder(
                color: tk.primary,
                radius: 14,
                fill: tk.card,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 60),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(children: [
                    LsPlate('scoreboard', color: tk.blue, size: 44),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(t('lsTry'), style: TextStyle(color: tk.text, fontSize: 14, fontWeight: FontWeight.w700)),
                        Text(t('lsTryHint'), style: TextStyle(color: tk.textMuted, fontSize: 12)),
                      ]),
                    ),
                    GsIcon('chevron', size: 18, color: tk.textMuted),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (sessions.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(t('homeNoSession'), style: TextStyle(color: tk.textMuted, fontSize: 13)))),
            for (var i = 0; i < sessions.length; i++) _SessionRow(engine: engine, s: sessions[i], current: i == 0, label: sessions[i].date == iso ? t('lsToday') : t('lsCurrent'), onTap: () => onChoose(sessions[i].id)),
          ]),
        ),
      ]),
    );
  }
}

/// css `.ls-game-row`: 2px border, date box, court name, player count, avatars; the newest one is `.on`
class _SessionRow extends StatelessWidget {
  const _SessionRow({required this.engine, required this.s, required this.current, required this.label, required this.onTap});
  final LiveEngine engine;
  final LiveSession s;
  final bool current;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final d = DateTime.tryParse(s.date);
    final names = engine.byName(s.players);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GsPressable(
        key: ValueKey('pick${s.id}'),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: current ? tk.primary.withValues(alpha: .12) : tk.surface,
            borderRadius: BorderRadius.circular(Gs.rMd),
            border: Border.all(color: current ? tk.primary : tk.border, width: 2),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            if (d != null) ...[_DateBox(d: d), const SizedBox(width: 12)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.courtName.isEmpty ? '–' : s.courtName, style: TextStyle(color: tk.text, fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Row(children: [
                  LsPlate('users', color: tk.primary, size: 26),
                  const SizedBox(width: 10),
                  Text('${s.players.length}', style: TextStyle(color: tk.accent, fontSize: 14, fontWeight: FontWeight.w700)),
                  const Spacer(),
                  if (current) GsPill(label, tone: GsPillTone.green),
                ]),
                const SizedBox(height: 6),
                Wrap(spacing: 12, runSpacing: 6, children: [
                  for (final u in names.take(3)) LivePerson(u, engine.nameOf(u), size: 20, color: tk.text),
                  if (names.length > 3)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), border: Border.all(color: tk.border)),
                      child: Text('+${names.length - 3}', style: TextStyle(color: tk.textMuted, fontSize: 13, fontWeight: FontWeight.w700)),
                    ),
                ]),
              ]),
            ),
            GsIcon('chevron', size: 18, color: tk.textMuted),
          ]),
        ),
      ),
    );
  }
}

/// css `.date-badge`: month + year strip, big day, weekday
class _DateBox extends StatelessWidget {
  const _DateBox({required this.d});
  final DateTime d;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Container(
      width: 70,
      decoration: BoxDecoration(color: tk.bg, borderRadius: BorderRadius.circular(10), border: Border.all(color: tk.border)),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: double.infinity, color: tk.primary, padding: const EdgeInsets.symmetric(vertical: 1), alignment: Alignment.center, child: Text('${_months[d.month - 1]} ${d.year}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700))),
        const SizedBox(height: 2),
        Text('${d.day}', style: TextStyle(color: tk.text, fontSize: 18, fontWeight: FontWeight.w800)),
        Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(_days[d.weekday - 1], style: TextStyle(color: tk.textMuted, fontSize: 12, fontWeight: FontWeight.w700))),
      ]),
    );
  }
}

/// Settings from the menu: format, current game (session), teams playing
class SettingsView extends StatelessWidget {
  const SettingsView({super.key, required this.engine, required this.colors, required this.sessions, required this.onPickSession});
  final LiveEngine engine;
  final TeamColors colors;
  final List<LiveSession> sessions;
  final void Function(String sid) onPickSession;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final g = engine.game!;
    return Scaffold(
      backgroundColor: tk.bg,
      body: Column(children: [
        _bar(context, title: t('lsSettings'), onBack: engine.backToCount, backLabel: t('back')),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 24), children: [
            GsCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                GsSectionTitle(t('lsFormat'), card: true),
                const SizedBox(height: 8),
                LsSegSm<int>([(1, t('lsTabSingle'), boLabel(1)), (2, t('lsTabRematch'), boLabel(2)), (3, t('lsTabBo3'), boLabel(3))], g.bo, engine.setBo),
                Padding(padding: const EdgeInsets.only(top: 8), child: Text(boLabel(g.bo), style: TextStyle(color: tk.textMuted, fontSize: 13))),
              ]),
            ),
            if (!g.test)
              GsCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  GsSectionTitle(t('lsCurrentGame'), card: true),
                  const SizedBox(height: 8),
                  for (final s in sessions)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: GsPressable(
                        key: ValueKey('setSes${s.id}'),
                        onTap: () => onPickSession(s.id),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 56),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: s.id == g.sid ? tk.primary.withValues(alpha: .12) : tk.surface,
                            borderRadius: BorderRadius.circular(Gs.rMd),
                            border: Border.all(color: s.id == g.sid ? tk.primary : tk.border, width: 2),
                          ),
                          child: Row(children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(gsFmtDate(s.date), style: TextStyle(color: tk.text, fontSize: 14, fontWeight: FontWeight.w700)),
                                Text('${s.courtName} · ${s.players.length} ${t('playersWord')}', style: TextStyle(color: tk.textMuted, fontSize: 12)),
                              ]),
                            ),
                            if (s.id == g.sid) GsIcon('check', size: 20, color: tk.accent) else GsIcon('chevron', size: 18, color: tk.textMuted),
                          ]),
                        ),
                      ),
                    ),
                ]),
              ),
            GsCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                GsSectionTitle(t('lsTeamsPlaying'), card: true),
                const SizedBox(height: 8),
                for (final side in ['A', 'B'])
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: side == 'A' ? [colors.aFrom, colors.aTo] : [colors.bFrom, colors.bTo]), borderRadius: BorderRadius.circular(14)),
                    child: Row(children: [
                      Text('${t('lsTeam')} $side'.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1.5)),
                      const SizedBox(width: 10),
                      Expanded(child: Text([for (final u in (side == 'A' ? g.a : g.b)) engine.nameOf(u)].join(' · '), style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600))),
                    ]),
                  ),
              ]),
            ),
            GsCard(
              child: Row(children: [
                GsIcon('sun', size: 16, color: tk.accent),
                const SizedBox(width: 10),
                Expanded(child: Text(t('lsThemeFollow'), style: TextStyle(color: tk.textSecondary, fontSize: 13))),
              ]),
            ),
          ]),
        ),
        _foot(context, GsButton(label: t('done'), icon: 'check', onPressed: engine.backToCount)),
      ]),
    );
  }
}

/// "X is scoring this game": watch it or take over (web _lsOpenSheet), as a core sheet
Future<void> showOtherScorerSheet(BuildContext context, LiveEngine engine, Map<String, dynamic> board, {required VoidCallback onWatch, required VoidCallback onTake}) {
  final sc = board['scorer'] as Map;
  final nm = '${sc['name']}'.isEmpty ? t('lsTkNoName') : '${sc['name']}';
  final ago = (((board['hbMs'] is num ? DateTime.now().millisecondsSinceEpoch - (board['hbMs'] as num) : 0)) / 1000).round().clamp(0, 99999);
  final teams = '${engine.byName(List<String>.from(board['a'] as List)).map(engine.nameOf).join(' & ')} ${board['sa']}–${board['sb']} ${engine.byName(List<String>.from(board['b'] as List)).map(engine.nameOf).join(' & ')}';
  final canTake = engine.inputs.canTake('${board['sid']}');
  return showGsSheet<void>(
    context,
    builder: (c) => GsSheet(
      key: const ValueKey('otherScorerSheet'),
      title: t('lsTkOther', {'name': nm}),
      body: '$teams · ${t('lsTkAgo', {'s': ago})}',
      child: Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Column(children: [
          GsButton(key: const ValueKey('watchBtn'), label: t('lsWatch'), icon: 'watch', onPressed: () {
            Navigator.pop(c);
            onWatch();
          }),
          if (canTake)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: GsButton(key: const ValueKey('takeBtn'), label: t('lsTkBtn'), kind: GsButtonKind.secondary, onPressed: () {
                Navigator.pop(c);
                onTake();
              }),
            ),
          const SizedBox(height: 10),
          GsButton(label: t('cancel'), kind: GsButtonKind.ghost, onPressed: () => Navigator.pop(c)),
        ]),
      ),
    ),
  );
}
