import 'package:material_ui/material_ui.dart';

import '../logic/format.dart';
import '../logic/session_logic.dart';
import '../models/models.dart';

/// Calendar-style date tile used on cards and the detail header.
class DateTile extends StatelessWidget {
  const DateTile({super.key, required this.iso});
  final String iso;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 56,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(monthShort(iso).toUpperCase(),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: scheme.onPrimaryContainer)),
          Text(dayOfMonth(iso),
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: scheme.onPrimaryContainer)),
        ],
      ),
    );
  }
}

String phaseLabel(Session s, SessionPhase phase) {
  if (s.status == 'cancelled') return 'Cancelled';
  switch (phase) {
    case SessionPhase.live:
      return 'Playing now';
    case SessionPhase.soon:
      return 'Upcoming';
    case SessionPhase.over:
      return 'Done';
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, this.highlight = false});
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: highlight ? scheme.primary : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: highlight ? scheme.onPrimary : scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class SessionCard extends StatelessWidget {
  const SessionCard({super.key, required this.session, required this.phase, this.onTap});
  final Session session;
  final SessionPhase phase;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final scheme = Theme.of(context).colorScheme;
    final muted = TextStyle(color: scheme.onSurfaceVariant);
    final timeText = s.time.isEmpty ? '-' : s.time;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              DateTile(iso: s.date),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            longDate(s.date),
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                          ),
                        ),
                        StatusChip(label: phaseLabel(s, phase), highlight: phase == SessionPhase.live),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('$timeText  •  ${hoursText(s.durationHours)}', style: muted),
                    Text(s.courtName.isEmpty ? 'No court set' : s.courtName, style: muted),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(Icons.group_outlined, size: 16, color: scheme.onSurfaceVariant),
                        const SizedBox(width: 4),
                        Text('${s.players.length} players', style: muted),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
