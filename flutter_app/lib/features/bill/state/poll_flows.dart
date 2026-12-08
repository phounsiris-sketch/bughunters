/// Poll flows: vote, confirm (asks first), edit, cancel, delete, answers for others (js polls.js).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/poll_logic.dart';
import '../logic/session_logic.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'bill_providers.dart';

/// Confirm a poll now (also used by the cut-off auto confirm). Returns the new session id.
Future<String> confirmPollNow(WidgetRef ref, String pollId) async {
  final actor = ref.read(actorProvider);
  final look = ref.read(courtLookupProvider);
  final polls = ref.read(pollsProvider).value ?? const <PollDoc>[];
  PollDoc? poll;
  for (final p in polls) {
    if (p.id == pollId) poll = p;
  }
  return ref.read(billServiceProvider).confirmPoll(
        pollId,
        actingUid: actor.uid ?? '',
        canManage: poll != null && actor.canManagePoll(poll),
        groupMin: minPlayersOf(ref.read(currentGroupProvider)),
        courtOf: (id) {
          final c = look.find(id);
          return (court: c, price: look.price(c));
        },
      );
}

class PollFlows {
  PollFlows(this.context, this.ref);
  final BuildContext context;
  final WidgetRef ref;

  void _toast(Object e) {
    if (context.mounted) billToast(context, billErrorText(e));
  }

  /// js respondPoll
  Future<void> vote(PollDoc p, int idx) async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    try {
      await ref.read(billServiceProvider).vote(p, uid, idx, groupMin: minPlayersOf(ref.read(currentGroupProvider)), canManage: ref.read(actorProvider).canManagePoll(p));
    } catch (e) {
      _toast(e);
    }
  }

  /// js askConfirmPoll: asks first (it creates a real session and tells the players)
  Future<void> askConfirm(PollDoc p) async {
    final np = normalizePoll(p);
    final n = np.uidsFor(0).length;
    final when = planLabel(np.date, np.time, np.courtName);
    final ok = await showConfirmSheet(context, title: t('confirmPlanAsk', {'n': n, 'when': when}), yes: t('confirmPlan'));
    if (!ok || !context.mounted) return;
    try {
      final sid = await confirmPollNow(ref, p.id);
      if (!context.mounted) return;
      billToast(context, '${t('planConfirmed')} ✔');
      context.push(Routes.sessionPath(sid));
    } catch (e) {
      _toast(e);
    }
  }

  /// js cancelPoll
  Future<void> cancel(PollDoc p) async {
    final ok = await showConfirmSheet(context, title: '${t('cancelPoll')}?', yes: t('confirm'), danger: true);
    if (!ok || !context.mounted) return;
    try {
      await ref.read(billServiceProvider).cancelPoll(p.id, ref.read(currentUidProvider) ?? '');
      if (context.mounted) billToast(context, t('cancelled'));
    } catch (e) {
      _toast(e);
    }
  }

  /// js deletePoll / deleteSessionAndPoll: the poll alone goes to the trash (30 days, Undo)
  Future<void> delete(PollDoc p, {required bool unconfirm}) async {
    final np = normalizePoll(p);
    final label = planLabel(np.date, np.time, '').trim();
    final ok = await showConfirmSheet(
      context,
      title: unconfirm ? t('unconfirmPollAsk', {'name': label}) : t('deletePollConfirm', {'name': label}),
      yes: unconfirm ? t('unconfirmPollYes') : t('delete'),
      danger: true,
    );
    if (!ok || !context.mounted) return;
    final svc = ref.read(billServiceProvider);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final id = await svc.deletePoll(p, label: label, uid: ref.read(currentUidProvider) ?? '');
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(SnackBar(
        content: Text(t('movedToTrash', {'name': label})),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 8),
        action: SnackBarAction(label: t('undo'), onPressed: () => svc.undo(id).catchError((Object e) => null)),
      ));
    } catch (e) {
      _toast(e);
    }
  }

  Future<void> edit(PollDoc p) async {
    await showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => EditPollSheet(poll: p));
  }

  Future<void> voteForOthers(PollDoc p) async {
    await showModalBottomSheet<void>(context: context, isScrollControlled: true, showDragHandle: true, builder: (_) => VoteForOthersSheet(poll: p));
  }
}

/// js showEditPoll: date, time, court, duration, minimum players, note. A confirmed poll's session follows.
class EditPollSheet extends ConsumerStatefulWidget {
  const EditPollSheet({super.key, required this.poll});
  final PollDoc poll;
  @override
  ConsumerState<EditPollSheet> createState() => _EditState();
}

class _EditState extends ConsumerState<EditPollSheet> {
  late final NormPoll np = normalizePoll(widget.poll);
  late String date = np.date;
  late String time = np.time;
  late double duration = np.duration > 0 ? np.duration : 2;
  late String courtId = np.courtId;
  late int minPlayers = pollMinPlayers(widget.poll, minPlayersOf(ref.read(currentGroupProvider)));
  late final TextEditingController note = TextEditingController(text: widget.poll.note ?? '');
  bool saving = false;

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final look = ref.read(courtLookupProvider);
    final court = look.find(courtId);
    if (date.isEmpty || duration <= 0 || court == null) return billToast(context, t('fillAllFields'));
    final p = widget.poll;
    final upd = <String, dynamic>{
      'date': date,
      'time': time,
      'duration': duration,
      'courtId': court.id,
      'courtName': court.name,
      'minPlayers': minPlayers < 2 ? 2 : minPlayers,
      'note': note.text.trim().isEmpty ? null : note.text.trim(),
    };
    if (isPollOpenStatus(p)) upd['closesAt'] = defaultCloseAt(date, time, DateTime.now().millisecondsSinceEpoch);
    SessionDoc? linked;
    if (p.status == 'confirmed' && (p.sessionId ?? '').isNotEmpty) {
      for (final s in ref.read(sessionsProvider).value ?? const <SessionDoc>[]) {
        if (s.id == p.sessionId) linked = s;
      }
    }
    final sUpd = linked == null ? null : pollSessionChanges(linked, upd, court, look.price);
    setState(() => saving = true);
    try {
      await ref.read(billServiceProvider).editPoll(p.id, upd, sessionChanges: sUpd, sessionId: linked?.id);
      if (!mounted) return;
      final nav = Navigator.of(context);
      billToast(context, '${t('save')} ✔');
      nav.pop();
    } catch (e) {
      if (mounted) {
        setState(() => saving = false);
        billToast(context, billErrorText(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              Text(t('editPoll'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: DateField(label: t('date'), value: date, onChanged: (v) => setState(() => date = v))),
                const SizedBox(width: 12),
                Expanded(child: TimeField(label: t('startTime'), value: time, onChanged: (v) => setState(() => time = v))),
              ]),
              const SizedBox(height: 12),
              CourtField(value: courtId, onChanged: (v) => setState(() => courtId = v)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: DurationField(value: duration, onChanged: (v) => setState(() => duration = v))),
                const SizedBox(width: 12),
                Expanded(
                  child: InputDecorator(
                    decoration: InputDecoration(labelText: t('minPlayersLabel')),
                    child: Row(children: [
                      IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.remove), onPressed: minPlayers > 2 ? () => setState(() => minPlayers--) : null),
                      Expanded(child: Text('$minPlayers', textAlign: TextAlign.center, key: const ValueKey('minPlayersValue'))),
                      IconButton(visualDensity: VisualDensity.compact, icon: const Icon(Icons.add), onPressed: minPlayers < 40 ? () => setState(() => minPlayers++) : null),
                    ]),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              TextField(key: const ValueKey('pollNote'), controller: note, maxLines: 2, decoration: InputDecoration(labelText: t('note'))),
              const SizedBox(height: 16),
              FilledButton(key: const ValueKey('pollSave'), onPressed: saving ? null : _save, child: Text(t('save'))),
            ]),
          ),
        ),
      );
}

/// js showVoteForOthers: the organiser answers for people who replied in chat or have no account.
/// Only rows the organiser changed are written.
class VoteForOthersSheet extends ConsumerStatefulWidget {
  const VoteForOthersSheet({super.key, required this.poll});
  final PollDoc poll;
  @override
  ConsumerState<VoteForOthersSheet> createState() => _VoteOthersState();
}

class _VoteOthersState extends ConsumerState<VoteForOthersSheet> {
  late final NormPoll np = normalizePoll(widget.poll);
  late final Map<String, int> initial = {...np.responses};
  late final Map<String, int> chosen = {...np.responses};
  bool saving = false;

  Future<void> _save() async {
    setState(() => saving = true);
    try {
      await ref.read(billServiceProvider).voteForOthers(
            widget.poll.id,
            initial,
            chosen,
            byUid: ref.read(currentUidProvider) ?? '',
            canManage: ref.read(actorProvider).canManagePoll(widget.poll),
            groupMin: minPlayersOf(ref.read(currentGroupProvider)),
          );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() => saving = false);
        billToast(context, billErrorText(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final roster = ref.watch(rosterProvider);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t('addVotesForOthers'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(t('voteForOthersHint'), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)),
          const SizedBox(height: 8),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final u in roster)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Expanded(child: PersonChip(u.id)),
                    for (var i = 0; i < np.answers.length; i++)
                      Padding(padding: const EdgeInsets.only(left: 4), child: ChoiceChip(key: ValueKey('proxy_${u.id}_$i'), label: Text(answerLabel(np.answers[i])), selected: chosen[u.id] == i, onSelected: (_) => setState(() => chosen[u.id] = i))),
                    Padding(padding: const EdgeInsets.only(left: 4), child: ChoiceChip(key: ValueKey('proxy_${u.id}_none'), label: const Text('—'), selected: !chosen.containsKey(u.id), onSelected: (_) => setState(() => chosen.remove(u.id)))),
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: 12),
          FilledButton(key: const ValueKey('proxySave'), onPressed: saving ? null : _save, child: Text(t('save'))),
        ]),
      ),
    );
  }
}
