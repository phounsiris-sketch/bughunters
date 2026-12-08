// "Edit session" sheet: date, time, court, duration, players (js showSessionDetailsModal).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/session_logic.dart';
import '../state/bill_providers.dart';
import '../state/flows.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

Future<void> showSessionDetailsSheet(BuildContext context, SessionDoc s) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => SessionDetailsSheet(session: s),
  );
}

class SessionDetailsSheet extends ConsumerStatefulWidget {
  const SessionDetailsSheet({super.key, required this.session});
  final SessionDoc session;
  @override
  ConsumerState<SessionDetailsSheet> createState() => _State();
}

class _State extends ConsumerState<SessionDetailsSheet> {
  late String date = widget.session.date;
  late String time = widget.session.time;
  late double duration = widget.session.duration > 0 ? widget.session.duration : 2;
  late String courtId = widget.session.courtId;
  late List<String> players = [...widget.session.players];
  bool saving = false;

  Future<void> _save() async {
    final look = ref.read(courtLookupProvider);
    final court = look.find(courtId);
    if (date.isEmpty || duration <= 0 || court == null || players.isEmpty) {
      billToast(context, t('fillAllFields'));
      return;
    }
    final s = widget.session;
    final actor = ref.read(actorProvider);
    final money = ref.read(groupMoneyProvider);
    final svc = ref.read(billServiceProvider);
    final picked = await resolvePlayers(context, ref, s, players);
    if (picked == null || !mounted) return;
    setState(() => saving = true);
    final data = detailsToData(
      s: s,
      date: date,
      time: time,
      duration: duration,
      court: court,
      price: look.price(court),
      players: picked.players,
      recomputeBill: s.calculated && actor.canEditBill(s),
      roundTo: money.roundTo,
    );
    try {
      await svc.updateSession(s.id, data, ex: picked.ex);
      final by = ref.read(currentUidProvider) ?? '';
      final ok = await svc.afterPlayers(s, picked.ex, by);
      if (!mounted) return;
      final nav = Navigator.of(context);
      billToast(context, ok ? '${t('save')} ✔' : t('pollSwapFail'));
      nav.pop();
    } catch (e) {
      if (mounted) {
        setState(() => saving = false);
        billToast(context, billErrorText(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text(t('editSession'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: DateField(fieldKey: const ValueKey('sheetDate'), label: t('date'), value: date, onChanged: (v) => setState(() => date = v))),
              const SizedBox(width: 12),
              Expanded(child: TimeField(fieldKey: const ValueKey('sheetTime'), label: t('startTime'), value: time, onChanged: (v) => setState(() => time = v))),
            ]),
            const SizedBox(height: 12),
            CourtField(value: courtId, onChanged: (v) => setState(() => courtId = v)),
            const SizedBox(height: 12),
            DurationField(value: duration, onChanged: (v) => setState(() => duration = v)),
            const SizedBox(height: 12),
            Text('${t('players')} (${players.length})', style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            PlayerPicker(selected: players, extra: widget.session.players, onToggle: (u) => setState(() => players.contains(u) ? players.remove(u) : players.add(u))),
            const SizedBox(height: 16),
            FilledButton(key: const ValueKey('sheetSave'), onPressed: saving ? null : _save, child: Text(t('save'))),
          ]),
        ),
      ),
    );
  }
}
