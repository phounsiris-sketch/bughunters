// New poll: 2 steps (when and where, then answers and play mode) (web page-poll-create, js renderPollCreateForm).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/format.dart';
import '../logic/poll_logic.dart';
import '../state/bill_providers.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'session_create_screen.dart' show PlanFact, WizBar;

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
    // the header bar and the bottom bar are drawn by the app shell
    return Scaffold(
      body: courts.isEmpty
          ? StateMessage(icon: 'court', text: t('noCourtsYet'), action: GsButton(label: '${t('configuration')} → ${t('tabCourts')}', kind: GsButtonKind.secondary, expand: false, onPressed: () => context.push(Routes.configPath('courts'))))
          : ListView(padding: const EdgeInsets.fromLTRB(Gs.s4, Gs.s3, Gs.s4, 96), children: [
              BillCrumb([(t('navGames'), () => context.go(Routes.gamesPath()))], t('createPoll')),
              WizBar(step: step - 1, labels: [t('wzWhenWhere'), t('wzVoteOptions')]),
              const SizedBox(height: Gs.s3),
              if (step == 1) ..._one() else ..._two(k, court, minPlayersOf(group)),
            ]),
    );
  }

  List<Widget> _one() => [
        BillCard(
          title: t('plan'),
          icon: 'calendar',
          child: Column(children: [
            DayStrip(selected: date, onPick: (d) => setState(() => date = d)),
            const SizedBox(height: Gs.groupGap),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: DateField(fieldKey: const ValueKey('pollDate'), label: t('date'), value: date, onChanged: (v) => setState(() => date = v))),
              const SizedBox(width: 12),
              Expanded(child: TimeField(fieldKey: const ValueKey('pollTime'), label: t('startTime'), value: time, onChanged: (v) => setState(() => time = v))),
            ]),
            const SizedBox(height: Gs.groupGap),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 2, child: CourtField(value: courtId, showPrice: false, onChanged: (v) => setState(() => courtId = v))),
              const SizedBox(width: 12),
              Expanded(child: DurationField(value: duration, onChanged: (v) => setState(() => duration = v))),
            ]),
          ]),
        ),
        KeyedSubtree(key: const ValueKey('wizNext'), child: GsButton(label: '${t('wzNext')}  ›', onPressed: () => setState(() => step = 2))),
      ];

  List<Widget> _two(AppTokens k, CourtDoc? court, int groupMin) => [
        BillCard(child: Wrap(spacing: 16, runSpacing: 8, children: [PlanFact('calendar', fmtDate(date), k.shareGreen), PlanFact('clock', time, k.red), PlanFact('pin', court?.name ?? '', k.shareGreen)])),
        PlayModeFields(mode: mode, gameType: gameType, onMode: (v) => setState(() => mode = v), onGameType: (v) => setState(() => gameType = v)),
        BillCard(
          child: GsInput(key: const ValueKey('pollNote'), group: false, label: t('pollNote'), hint: t('pollNotePlaceholder'), initialValue: note, onChanged: (v) => note = v),
        ),
        BillCard(
          title: t('answers'),
          icon: 'vote',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < answers.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: Gs.s2),
                child: Row(children: [
                  Container(width: 18, height: 18, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: k.textMuted, width: Gs.bwStrong))),
                  const SizedBox(width: Gs.s2),
                  Expanded(child: GsInput(key: ValueKey('answer_${i}_${answers.length}'), group: false, initialValue: answers[i], onChanged: (v) => answers[i] = v)),
                  if (i >= 2) ...[const SizedBox(width: Gs.s2), RoundIconButton(icon: 'close', tooltip: t('delete'), onTap: () => setState(() => answers.removeAt(i)))],
                ]),
              ),
            Padding(padding: const EdgeInsets.only(bottom: Gs.s3), child: Text(t('firstAnswerJoins', {'n': groupMin}), style: TextStyle(fontSize: Gs.tMd - 2, color: k.textMuted))),
            if (answers.length < 4) KeyedSubtree(key: const ValueKey('addAnswer'), child: GsButton(kind: GsButtonKind.secondary, label: '+ ${t('addAnswer')}', onPressed: () => setState(() => answers.add('')))),
          ]),
        ),
        RepeatField(repeat: repeat, repeatN: repeatN, onRepeat: (v) => setState(() => repeat = v), onN: (v) => setState(() => repeatN = v)),
        Row(children: [
          Expanded(child: KeyedSubtree(key: const ValueKey('wizBack'), child: GsButton(kind: GsButtonKind.secondary, label: '‹  ${t('wzBack')}', onPressed: () => setState(() => step = 1)))),
          const SizedBox(width: Gs.s3),
          Expanded(flex: 2, child: KeyedSubtree(key: const ValueKey('createPoll'), child: GsButton(label: t('createPoll'), loading: saving, onPressed: saving ? null : () => _submit(groupMin)))),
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
