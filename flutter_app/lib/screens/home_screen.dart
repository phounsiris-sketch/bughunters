import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logic/auth_errors.dart';
import '../logic/session_logic.dart';
import '../models/models.dart';
import '../state/providers.dart';
import '../widgets/session_card.dart';
import 'session_detail_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(myGroupsProvider);
    final group = ref.watch(currentGroupProvider);
    final all = groups.value ?? const <GroupInfo>[];

    return Scaffold(
      appBar: AppBar(
        title: all.length > 1 && group != null
            ? DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: group.id,
                  items: [for (final g in all) DropdownMenuItem(value: g.id, child: Text(g.name))],
                  onChanged: (id) => ref.read(selectedGroupProvider.notifier).select(id),
                ),
              )
            : Text(group?.name ?? 'Godsmash'),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      body: groups.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _Message(icon: Icons.cloud_off, text: dbErrorText(e)),
        data: (_) => group == null
            ? const _Message(
                icon: Icons.group_off_outlined,
                text: 'You are not in a group yet. Join a group in the web app first.',
              )
            : _SessionsBody(group: group),
      ),
    );
  }
}

class _SessionsBody extends ConsumerWidget {
  const _SessionsBody({required this.group});
  final GroupInfo group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = ref.watch(sessionsProvider(group.id));
    return sessions.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => _Message(icon: Icons.cloud_off, text: dbErrorText(e)),
      data: (list) {
        final split = splitSessions(list, DateTime.now());
        if (split.upcoming.isEmpty && split.recent.isEmpty) {
          return const _Message(
            icon: Icons.event_busy_outlined,
            text: 'No sessions in the last 30 days and nothing coming up.',
          );
        }
        void open(Session s) => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => SessionDetailScreen(session: s)),
            );
        final now = DateTime.now();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            if (split.upcoming.isNotEmpty) const _Heading('Upcoming'),
            for (final s in split.upcoming)
              SessionCard(session: s, phase: sessionPhase(s, now), onTap: () => open(s)),
            if (split.recent.isNotEmpty) const _Heading('Recent (last 30 days)'),
            for (final s in split.recent)
              SessionCard(session: s, phase: sessionPhase(s, now), onTap: () => open(s)),
          ],
        );
      },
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

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: scheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
