import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../engine/live_engine.dart';
import 'count_view.dart' show boLabel;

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
      appBar: AppBar(
        backgroundColor: tk.surface,
        foregroundColor: tk.text,
        leading: IconButton(icon: const Icon(Icons.arrow_back), tooltip: t('lsExit'), onPressed: onClose),
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('lsPickGame'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          Text(t('lsPickGameHint'), style: TextStyle(fontSize: 12, color: tk.textMuted)),
        ]),
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          color: tk.card,
          child: ListTile(
            key: const ValueKey('tryBtn'),
            leading: Icon(Icons.scoreboard_outlined, color: tk.accent),
            title: Text(t('lsTry'), style: TextStyle(color: tk.text, fontWeight: FontWeight.w800)),
            subtitle: Text(t('lsTryHint'), style: TextStyle(color: tk.textMuted)),
            trailing: const Icon(Icons.chevron_right),
            onTap: engine.tryPractice,
          ),
        ),
        if (sessions.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(t('homeNoSession'), style: TextStyle(color: tk.textMuted)))),
        for (var i = 0; i < sessions.length; i++)
          Card(
            color: tk.card,
            child: ListTile(
              key: ValueKey('pick${sessions[i].id}'),
              title: Text(sessions[i].courtName.isEmpty ? '–' : sessions[i].courtName, style: TextStyle(color: tk.text, fontWeight: FontWeight.w700)),
              subtitle: Text('${sessions[i].date} · ${sessions[i].players.length} ${t('playersWord')}', style: TextStyle(color: tk.textMuted)),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                if (i == 0) Chip(label: Text(sessions[i].date == iso ? t('lsToday') : t('lsCurrent'))),
                const Icon(Icons.chevron_right),
              ]),
              onTap: () => onChoose(sessions[i].id),
            ),
          ),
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
      appBar: AppBar(backgroundColor: tk.surface, foregroundColor: tk.text, leading: IconButton(icon: const Icon(Icons.arrow_back), tooltip: t('back'), onPressed: engine.backToCount), title: Text(t('lsSettings'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          color: tk.card,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('lsFormat'), style: TextStyle(color: tk.text, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              SegmentedButton<int>(
                showSelectedIcon: false,
                segments: [ButtonSegment(value: 1, label: Text(t('lsTabSingle'))), ButtonSegment(value: 2, label: Text(t('lsTabRematch'))), ButtonSegment(value: 3, label: Text(t('lsTabBo3')))],
                selected: {g.bo},
                onSelectionChanged: (v) => engine.setBo(v.first),
              ),
              Padding(padding: const EdgeInsets.only(top: 6), child: Text(boLabel(g.bo), style: TextStyle(color: tk.textMuted))),
            ]),
          ),
        ),
        if (!g.test)
          Card(
            color: tk.card,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t('lsCurrentGame'), style: TextStyle(color: tk.text, fontWeight: FontWeight.w800)),
                for (final s in sessions)
                  ListTile(
                    key: ValueKey('setSes${s.id}'),
                    dense: true,
                    leading: Icon(s.id == g.sid ? Icons.radio_button_checked : Icons.radio_button_off, color: tk.accent),
                    title: Text(s.date, style: TextStyle(color: tk.text, fontWeight: FontWeight.w700)),
                    subtitle: Text('${s.courtName} · ${s.players.length} ${t('playersWord')}', style: TextStyle(color: tk.textMuted)),
                    onTap: () => onPickSession(s.id),
                  ),
              ]),
            ),
          ),
        Card(
          color: tk.card,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('lsTeamsPlaying'), style: TextStyle(color: tk.text, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              for (final side in ['A', 'B'])
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(gradient: LinearGradient(colors: side == 'A' ? [colors.aFrom, colors.aTo] : [colors.bFrom, colors.bTo]), borderRadius: BorderRadius.circular(14)),
                  child: Row(children: [
                    Text('${t('lsTeam')} $side', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                    const SizedBox(width: 10),
                    Expanded(child: Text([for (final u in (side == 'A' ? g.a : g.b)) engine.nameOf(u)].join(' · '), style: const TextStyle(color: Colors.white))),
                  ]),
                ),
            ]),
          ),
        ),
        Card(color: tk.card, child: Padding(padding: const EdgeInsets.all(12), child: Row(children: [Icon(Icons.wb_sunny_outlined, size: 14, color: tk.accent), const SizedBox(width: 8), Expanded(child: Text(t('lsThemeFollow'), style: TextStyle(color: tk.textSecondary)))]))),
      ]),
      bottomNavigationBar: SafeArea(child: Padding(padding: const EdgeInsets.all(12), child: FilledButton.icon(onPressed: engine.backToCount, icon: const Icon(Icons.check), label: Text(t('done'))))),
    );
  }
}

/// "X is scoring this game": watch it or take over (web _lsOpenSheet)
Future<void> showOtherScorerSheet(BuildContext context, LiveEngine engine, Map<String, dynamic> board, {required VoidCallback onWatch, required VoidCallback onTake}) {
  final tk = AppTokens.of(context);
  final sc = board['scorer'] as Map;
  final nm = '${sc['name']}'.isEmpty ? t('lsTkNoName') : '${sc['name']}';
  final ago = (((board['hbMs'] is num ? DateTime.now().millisecondsSinceEpoch - (board['hbMs'] as num) : 0)) / 1000).round().clamp(0, 99999);
  final teams = '${engine.byName(List<String>.from(board['a'] as List)).map(engine.nameOf).join(' & ')} ${board['sa']}–${board['sb']} ${engine.byName(List<String>.from(board['b'] as List)).map(engine.nameOf).join(' & ')}';
  final canTake = engine.inputs.canTake('${board['sid']}');
  return showModalBottomSheet<void>(
    context: context,
    builder: (c) => Container(
      key: const ValueKey('otherScorerSheet'),
      color: tk.card,
      padding: const EdgeInsets.all(20),
      child: SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Icon(Icons.scoreboard_outlined, size: 28, color: tk.accent),
          const SizedBox(height: 8),
          Text(t('lsTkOther', {'name': nm}), textAlign: TextAlign.center, style: TextStyle(color: tk.text, fontSize: 17, fontWeight: FontWeight.w800)),
          Text('$teams · ${t('lsTkAgo', {'s': ago})}', textAlign: TextAlign.center, style: TextStyle(color: tk.textMuted)),
          const SizedBox(height: 14),
          FilledButton.icon(key: const ValueKey('watchBtn'), onPressed: () { Navigator.pop(c); onWatch(); }, icon: const Icon(Icons.scoreboard_outlined, size: 16), label: Text(t('lsWatch'))),
          if (canTake) Padding(padding: const EdgeInsets.only(top: 8), child: OutlinedButton(key: const ValueKey('takeBtn'), onPressed: () { Navigator.pop(c); onTake(); }, child: Text(t('lsTkBtn')))),
          TextButton(onPressed: () => Navigator.pop(c), child: Text(t('cancel'))),
        ]),
      ),
    ),
  );
}
