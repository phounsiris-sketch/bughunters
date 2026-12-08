// New session: 2-step form, nothing is saved until "Create session" (web page-session-create, js renderSessionCreateForm).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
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
    // the header bar and the bottom bar are drawn by the app shell
    return Scaffold(
      body: courts.isEmpty
          ? StateMessage(icon: 'court', text: t('noCourtsYet'), action: GsButton(label: '${t('configuration')} → ${t('tabCourts')}', kind: GsButtonKind.secondary, expand: false, onPressed: () => context.push(Routes.configPath('courts'))))
          : ListView(padding: const EdgeInsets.fromLTRB(Gs.s4, Gs.s3, Gs.s4, 96), children: [
              BillCrumb([(t('navGames'), () => context.go(Routes.gamesPath()))], t('newSession')),
              _Wiz(step: step - 1, labels: [t('wzWhenWhere'), t('wzWhoPlays')]),
              const SizedBox(height: Gs.s3),
              if (step == 1) ..._stepOne() else ..._stepTwo(k, court),
            ]),
    );
  }

  List<Widget> _stepOne() => [
        BillCard(
          title: t('plan'),
          icon: 'calendar',
          child: Column(children: [
            DayStrip(selected: date, onPick: (d) => setState(() => date = d)),
            const SizedBox(height: Gs.groupGap),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: DateField(fieldKey: const ValueKey('createDate'), label: t('date'), value: date, onChanged: (v) => setState(() => date = v))),
              const SizedBox(width: 12),
              Expanded(child: TimeField(fieldKey: const ValueKey('createTime'), label: t('startTime'), value: time, onChanged: (v) => setState(() => time = v))),
            ]),
            const SizedBox(height: Gs.groupGap),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 2, child: CourtField(value: courtId, showPrice: false, onChanged: (v) => setState(() => courtId = v))),
              const SizedBox(width: 12),
              Expanded(child: DurationField(value: duration, onChanged: (v) => setState(() => duration = v))),
            ]),
          ]),
        ),
        PlayModeFields(mode: mode, gameType: gameType, onMode: (v) => setState(() => mode = v), onGameType: (v) => setState(() => gameType = v)),
        KeyedSubtree(key: const ValueKey('wizNext'), child: GsButton(label: '${t('wzNext')}  ›', onPressed: () => setState(() => step = 2))),
      ];

  List<Widget> _stepTwo(AppTokens k, CourtDoc? court) => [
        BillCard(
          child: Wrap(spacing: 16, runSpacing: 8, children: [PlanFact('calendar', fmtDate(date), k.shareGreen), PlanFact('clock', time, k.red), PlanFact('pin', court?.name ?? '', k.shareGreen)]),
        ),
        BillCard(
          title: '${t('players')} (${players.length})',
          icon: 'users',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PlayerPicker(selected: players, onToggle: (u) => setState(() => players.contains(u) ? players.remove(u) : players.add(u))),
            const SizedBox(height: Gs.s3),
            Text(t('newSessionHint'), style: TextStyle(fontSize: Gs.tMd - 2, color: k.textMuted)),
          ]),
        ),
        RepeatField(repeat: repeat, repeatN: repeatN, onRepeat: (v) => setState(() => repeat = v), onN: (v) => setState(() => repeatN = v)),
        Row(children: [
          Expanded(child: KeyedSubtree(key: const ValueKey('wizBack'), child: GsButton(kind: GsButtonKind.secondary, label: '‹  ${t('wzBack')}', onPressed: () => setState(() => step = 1)))),
          const SizedBox(width: Gs.s3),
          Expanded(flex: 2, child: KeyedSubtree(key: const ValueKey('createSession'), child: GsButton(label: t('createSession'), loading: saving, onPressed: saving ? null : _submit))),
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

/// A line of the step-2 summary: icon plate and an accent text
class PlanFact extends StatelessWidget {
  const PlanFact(this.icon, this.text, this.color, {super.key});
  final String icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconPlate(icon, size: 32, color: color),
      const SizedBox(width: 10),
      Flexible(child: Text(text, style: TextStyle(fontSize: Gs.tMd, fontWeight: FontWeight.w600, color: k.accentText(Theme.of(context).brightness)))),
    ]);
  }
}

/// Step bar of the create flows (js wizBarHtml, css `.wiz-bar`): one 4 px segment per step, a label under each,
/// the active step in accent
class _Wiz extends StatelessWidget {
  const _Wiz({required this.step, required this.labels});
  final int step;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final b = Theme.of(context).brightness;
    return Column(children: [
      Row(children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0) const SizedBox(width: Gs.s3),
          Expanded(child: AnimatedContainer(duration: Gs.dur, height: 4, decoration: BoxDecoration(color: i <= step ? k.primary : k.border, borderRadius: BorderRadius.circular(2)))),
        ],
      ]),
      const SizedBox(height: Gs.s2),
      Row(children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(child: Text('${i + 1} ${labels[i]}', textAlign: i == 0 ? TextAlign.left : TextAlign.right, style: TextStyle(fontSize: Gs.tMd - 2, fontWeight: i == step ? FontWeight.w600 : FontWeight.w400, color: i == step ? k.accentText(b) : k.textMuted))),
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
