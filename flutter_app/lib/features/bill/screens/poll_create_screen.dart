// New poll: 2 steps (when and where, then answers and play mode) (web page-poll-create, js renderPollCreateForm).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/format.dart';
import '../logic/poll_logic.dart';
import '../state/bill_providers.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'session_create_screen.dart' show WizBar;

class PollCreateScreen extends ConsumerStatefulWidget {
  const PollCreateScreen({super.key});
  @override
  ConsumerState<PollCreateScreen> createState() => _State();
}

class _State extends ConsumerState<PollCreateScreen> {
  int step = 1;
  String date = todayIso();
  String time = '18:00';
  double duration = 2;
  String? courtId;
  String note = '';
  late List<String> answers = [t('answerJoin'), t('answerSkip')];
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
    final group = ref.watch(currentGroupProvider);
    if (courts.isNotEmpty && (courtId == null || !courts.any((c) => c.id == courtId))) courtId = courts.first.id;
    final court = look.find(courtId);
    return Scaffold(
      appBar: AppBar(title: Text(t('createPoll'))),
      body: courts.isEmpty
          ? StateMessage(icon: Icons.sports_tennis, text: t('noCourtsYet'), action: OutlinedButton(onPressed: () => context.push(Routes.configPath('courts')), child: Text('${t('configuration')} → ${t('tabCourts')}')))
          : ListView(padding: const EdgeInsets.all(16), children: [
              WizBar(step: step - 1, labels: [t('wzWhenWhere'), t('wzVoteOptions')]),
              const SizedBox(height: 12),
              if (step == 1) ..._one() else ..._two(k, court, minPlayersOf(group)),
            ]),
    );
  }

  List<Widget> _one() => [
        BillCard(
          title: t('plan'),
          icon: Icons.calendar_today_outlined,
          child: Column(children: [
            DayStrip(selected: date, onPick: (d) => setState(() => date = d)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: DateField(fieldKey: const ValueKey('pollDate'), label: t('date'), value: date, onChanged: (v) => setState(() => date = v))),
              const SizedBox(width: 12),
              Expanded(child: TimeField(fieldKey: const ValueKey('pollTime'), label: t('startTime'), value: time, onChanged: (v) => setState(() => time = v))),
            ]),
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 2, child: CourtField(value: courtId, showPrice: false, onChanged: (v) => setState(() => courtId = v))),
              const SizedBox(width: 12),
              Expanded(child: DurationField(value: duration, onChanged: (v) => setState(() => duration = v))),
            ]),
          ]),
        ),
        FilledButton(key: const ValueKey('wizNext'), onPressed: () => setState(() => step = 2), child: Text('${t('wzNext')}  ›')),
      ];

  List<Widget> _two(AppTokens k, CourtDoc? court, int groupMin) => [
        BillCard(child: Wrap(spacing: 16, runSpacing: 4, children: [IconStat(Icons.calendar_today_outlined, fmtDate(date)), IconStat(Icons.schedule, time), IconStat(Icons.place_outlined, court?.name ?? '')])),
        PlayModeFields(mode: mode, gameType: gameType, onMode: (v) => setState(() => mode = v), onGameType: (v) => setState(() => gameType = v)),
        BillCard(
          child: TextFormField(key: const ValueKey('pollNote'), initialValue: note, decoration: InputDecoration(labelText: t('pollNote'), hintText: t('pollNotePlaceholder')), onChanged: (v) => note = v),
        ),
        BillCard(
          title: t('answers'),
          icon: Icons.how_to_vote_outlined,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < answers.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Icon(Icons.radio_button_unchecked, size: 18, color: k.textMuted),
                  const SizedBox(width: 8),
                  Expanded(child: TextFormField(key: ValueKey('answer_${i}_${answers.length}'), initialValue: answers[i], onChanged: (v) => answers[i] = v)),
                  if (i >= 2) IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => answers.removeAt(i))),
                ]),
              ),
            Text(t('firstAnswerJoins', {'n': groupMin}), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)),
            if (answers.length < 4) OutlinedButton(key: const ValueKey('addAnswer'), onPressed: () => setState(() => answers.add('')), child: Text('+ ${t('addAnswer')}')),
          ]),
        ),
        RepeatField(repeat: repeat, repeatN: repeatN, onRepeat: (v) => setState(() => repeat = v), onN: (v) => setState(() => repeatN = v)),
        Row(children: [
          Expanded(child: OutlinedButton(key: const ValueKey('wizBack'), onPressed: () => setState(() => step = 1), child: Text('‹  ${t('wzBack')}'))),
          const SizedBox(width: 12),
          Expanded(child: FilledButton(key: const ValueKey('createPoll'), onPressed: saving ? null : () => _submit(groupMin), child: Text(t('createPoll')))),
        ]),
      ];

  Future<void> _submit(int groupMin) async {
    final trimmed = answers.map((a) => a.trim()).toList();
    final look = ref.read(courtLookupProvider);
    if (courtId == null || date.isEmpty || time.isEmpty) return billToast(context, t('fillAllOptions'));
    if (trimmed.length < 2 || trimmed.any((a) => a.isEmpty)) return billToast(context, t('fillAllFields'));
    final gid = ref.read(currentGroupIdProvider);
    final uid = ref.read(currentUidProvider);
    if (gid == null || uid == null) return;
    setState(() => saving = true);
    final weeks = repeatWeeks(repeat, repeatN);
    final docs = buildPollDocs(
      uid: uid,
      date: date,
      time: time,
      duration: duration,
      court: look.find(courtId),
      courtId: courtId!,
      answers: trimmed,
      note: note,
      mode: mode,
      gameType: gameType,
      minPlayers: groupMin,
      repeat: repeat,
      repeatN: repeatN,
      nowMs: DateTime.now().millisecondsSinceEpoch,
    );
    try {
      await ref.read(billServiceProvider).createPolls(gid, docs);
      if (!mounted) return;
      billToast(context, '${t('draftCreated')}${weeks > 1 ? ' ×$weeks' : ''}');
      context.go('/polls');
    } catch (e) {
      if (mounted) {
        setState(() => saving = false);
        billToast(context, billErrorText(e));
      }
    }
  }
}
