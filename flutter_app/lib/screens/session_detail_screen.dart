import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logic/auth_errors.dart';
import '../logic/format.dart';
import '../logic/session_logic.dart';
import '../models/models.dart';
import '../state/providers.dart';
import '../widgets/session_card.dart';

String _typeLabel(String t) {
  switch (t) {
    case 'md':
      return "Men's doubles";
    case 'wd':
      return "Women's doubles";
    case 'xd':
      return 'Mixed doubles';
    case 'singles':
      return 'Singles';
    default:
      return 'Game';
  }
}

class SessionDetailScreen extends ConsumerWidget {
  const SessionDetailScreen({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = session;
    final names = ref.watch(userNamesProvider).value ?? const <String, String>{};
    final matches = ref.watch(sessionMatchesProvider('${s.groupId}|${s.id}'));
    final phase = sessionPhase(s, DateTime.now());
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(longDate(s.date))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  DateTile(iso: s.date),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StatusChip(label: phaseLabel(s, phase), highlight: phase == SessionPhase.live),
                        const SizedBox(height: 6),
                        Text('${s.time.isEmpty ? '-' : s.time}  •  ${hoursText(s.durationHours)}'),
                        Text(s.courtName.isEmpty ? 'No court set' : s.courtName),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const _Heading('Players'),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final uid in s.players) Chip(label: Text(playerName(names, uid))),
              if (s.players.isEmpty) Text('No players yet', style: TextStyle(color: scheme.onSurfaceVariant)),
            ],
          ),
          const _Heading('Games'),
          matches.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => Padding(
              padding: const EdgeInsets.all(16),
              child: Text(dbErrorText(e), style: TextStyle(color: scheme.error)),
            ),
            data: (list) {
              if (list.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    s.hasTournament
                        ? 'No saved games. This session has a tournament; tournament games are not shown in this prototype yet.'
                        : 'No games saved for this session yet.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                );
              }
              return Column(
                children: [
                  for (final m in list) _MatchCard(match: m, names: names),
                  if (s.hasTournament)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Tournament games are not shown in this prototype yet.',
                        style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      );
}

class _MatchCard extends StatelessWidget {
  const _MatchCard({required this.match, required this.names});
  final MatchRecord match;
  final Map<String, String> names;

  String _team(List<String> uids) =>
      uids.isEmpty ? '-' : uids.map((u) => playerName(names, u)).join(' & ');

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final score = matchScore(match.games);
    final winner = matchWinner(score);
    TextStyle side(bool won) => TextStyle(
          fontSize: 15,
          fontWeight: won ? FontWeight.w800 : FontWeight.w500,
          color: won ? scheme.primary : scheme.onSurface,
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StatusChip(label: _typeLabel(match.type)),
                const SizedBox(width: 8),
                if (!match.confirmed)
                  Text('not confirmed yet', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_team(match.teamA), style: side(winner == 'A')),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text('vs', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                      ),
                      Text(_team(match.teamB), style: side(winner == 'B')),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${score.a} – ${score.b}',
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            if (gamesText(match.games).isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(gamesText(match.games), style: TextStyle(color: scheme.onSurfaceVariant)),
            ],
          ],
        ),
      ),
    );
  }
}
