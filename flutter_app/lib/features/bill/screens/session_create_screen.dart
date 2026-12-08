// New session: 2-step form, nothing is saved until "Create session" (web page-session-create, js renderSessionCreateForm).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/format.dart';
import '../logic/poll_logic.dart';
import '../logic/session_logic.dart';
import '../state/bill_providers.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

class SessionCreateScreen extends ConsumerStatefulWidget {
  const SessionCreateScreen({super.key});
  @override
  ConsumerState<SessionCreateScreen> createState() => _State();
}

class _State extends ConsumerState<SessionCreateScreen> {
  int step = 1;
  String date = todayIso();
  String time = '18:00';
  double duration = 2;
  String? courtId;
  final List<String> players = [];
  String mode = 'competition';
  String gameType = 'md';
  String repeat = 'none';
  int repeatN = 4;
  bool saving = false;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final courts = ref.watch(groupCourtListProvider);
    final look = ref.watch(courtLookupProvider);
    if (courts.isNotEmpty && (courtId == null || !courts.any((c) => c.id == courtId))) courtId = courts.first.id;
    final court = look.find(courtId);
    return Scaffold(
      appBar: AppBar(title: Text(t('newSession'))),
      body: courts.isEmpty
          ? StateMessage(icon: Icons.sports_tennis, text: t('noCourtsYet'), action: OutlinedButton(onPressed: () => context.push(Routes.configPath('courts')), child: Text('${t('configuration')} → ${t('tabCourts')}')))
          : ListView(padding: const EdgeInsets.all(16), children: [
              _Wiz(step: step - 1, labels: [t('wzWhenWhere'), t('wzWhoPlays')]),
              const SizedBox(height: 12),
              if (step == 1) ..._stepOne() else ..._stepTwo(k, court),
            ]),
    );
  }

  List<Widget> _stepOne() => [
        BillCard(
          title: t('plan'),
          icon: Icons.calendar_today_outlined,
          child: Column(children: [
            DayStrip(selected: date, onPick: (d) => setState(() => date = d)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: DateField(fieldKey: const ValueKey('createDate'), label: t('date'), value: date, onChanged: (v) => setState(() => date = v))),
              const SizedBox(width: 12),
              Expanded(child: TimeField(fieldKey: const ValueKey('createTime'), label: t('startTime'), value: time, onChanged: (v) => setState(() => time = v))),
            ]),
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 2, child: CourtField(value: courtId, showPrice: false, onChanged: (v) => setState(() => courtId = v))),
              const SizedBox(width: 12),
              Expanded(child: DurationField(value: duration, onChanged: (v) => setState(() => duration = v))),
            ]),
          ]),
        ),
        PlayModeFields(mode: mode, gameType: gameType, onMode: (v) => setState(() => mode = v), onGameType: (v) => setState(() => gameType = v)),
        FilledButton(key: const ValueKey('wizNext'), onPressed: () => setState(() => step = 2), child: Text('${t('wzNext')}  ›')),
      ];

  List<Widget> _stepTwo(AppTokens k, CourtDoc? court) => [
        BillCard(
          child: Wrap(spacing: 16, runSpacing: 4, children: [IconStat(Icons.calendar_today_outlined, fmtDate(date)), IconStat(Icons.schedule, time), IconStat(Icons.place_outlined, court?.name ?? '')]),
        ),
        BillCard(
          title: '${t('players')} (${players.length})',
          icon: Icons.people_outline,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PlayerPicker(selected: players, onToggle: (u) => setState(() => players.contains(u) ? players.remove(u) : players.add(u))),
            const SizedBox(height: 8),
            Text(t('newSessionHint'), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)),
          ]),
        ),
        RepeatField(repeat: repeat, repeatN: repeatN, onRepeat: (v) => setState(() => repeat = v), onN: (v) => setState(() => repeatN = v)),
        Row(children: [
          Expanded(child: OutlinedButton(key: const ValueKey('wizBack'), onPressed: () => setState(() => step = 1), child: Text('‹  ${t('wzBack')}'))),
          const SizedBox(width: 12),
          Expanded(child: FilledButton(key: const ValueKey('createSession'), onPressed: saving ? null : _submit, child: Text(t('createSession')))),
        ]),
      ];

  Future<void> _submit() async {
    final look = ref.read(courtLookupProvider);
    final court = look.find(courtId);
    if (date.isEmpty || time.isEmpty || duration <= 0 || court == null) {
      billToast(context, t('fillAllFields'));
      return;
    }
    if (players.isEmpty) {
      billToast(context, t('pickPlayersFirst'));
      return;
    }
    final gid = ref.read(currentGroupIdProvider);
    final uid = ref.read(currentUidProvider);
    if (gid == null || uid == null) return;
    setState(() => saving = true);
    final docs = buildSessionDocs(
      uid: uid,
      date: date,
      time: time,
      duration: duration,
      court: court,
      price: look.price(court),
      players: players,
      mode: mode,
      gameType: gameType,
      repeat: repeat,
      repeatN: repeatN,
      nowMs: DateTime.now().millisecondsSinceEpoch,
    );
    final weeks = repeatWeeks(repeat, repeatN);
    try {
      final ids = await ref.read(billServiceProvider).createSessions(gid, docs);
      if (!mounted) return;
      billToast(context, '${t('sessionCreated')}${weeks > 1 ? ' ×$weeks' : ''} ✔');
      if (weeks > 1) {
        context.go('/sessions');
      } else {
        context.pushReplacement(Routes.sessionPath(ids.first));
      }
    } catch (e) {
      if (mounted) {
        setState(() => saving = false);
        billToast(context, billErrorText(e));
      }
    }
  }
}

/// Step bar of the create flows (js wizBarHtml)
class _Wiz extends StatelessWidget {
  const _Wiz({required this.step, required this.labels});
  final int step;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Column(children: [
      Row(children: [
        for (var i = 0; i < labels.length; i++) Expanded(child: Container(height: 4, margin: const EdgeInsets.symmetric(horizontal: 2), decoration: BoxDecoration(color: i <= step ? k.primary : k.chipBg, borderRadius: BorderRadius.circular(2)))),
      ]),
      const SizedBox(height: 6),
      Row(children: [
        for (var i = 0; i < labels.length; i++) Expanded(child: Text('${i + 1} ${labels[i]}', style: TextStyle(fontSize: Gs.tXs, fontWeight: i == step ? FontWeight.w700 : FontWeight.w400, color: i == step ? k.text : k.textMuted))),
      ]),
    ]);
  }
}

/// Exported for the poll form
class WizBar extends StatelessWidget {
  const WizBar({super.key, required this.step, required this.labels});
  final int step;
  final List<String> labels;
  @override
  Widget build(BuildContext context) => _Wiz(step: step, labels: labels);
}
