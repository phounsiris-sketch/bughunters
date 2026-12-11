import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../engine/live_engine.dart';
import '../logic/live_rules.dart';
import 'live_support.dart';

/// "+ Add player" (v277): someone who may edit the session adds a session player or a group member (who joins the session first).
/// The inline guest field (js lsAddGuest) creates a manual player of the group; a running tournament blocks adding (lsAddTourBlock).
/// Look: css `.ls-addsheet` inside the core sheet.
Future<void> showAddPlayerSheet(BuildContext context, LiveEngine engine) => showGsSheet<void>(context, builder: (_) => _AddSheet(engine: engine));

class _AddSheet extends StatefulWidget {
  const _AddSheet({required this.engine});
  final LiveEngine engine;
  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  String q = '';
  final guest = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    guest.dispose();
    super.dispose();
  }

  void _toast(String key) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t(key))));

  Future<void> _addGuest() async {
    final e = widget.engine;
    if (busy) return;
    if (e.addBlockedByTour) {
      _toast('lsAddTourBlock');
      return;
    }
    setState(() => busy = true);
    final nav = Navigator.of(context);
    final r = await e.addGuestPlayer(guest.text);
    if (!mounted) return;
    setState(() => busy = false);
    switch (r) {
      case AddGuestResult.ok:
        nav.pop();
      case AddGuestResult.empty:
        _toast('name');
      case AddGuestResult.exists:
        _toast('playerExists');
      case AddGuestResult.failed:
        _toast('errGeneric');
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.engine, tk = AppTokens.of(context);
    final g = e.game!;
    final s = e.inputs.session(g.sid);
    final line = e.line;
    final lists = lsAddLists(s?.players ?? const [], [...line.a, ...line.b], e.inputs.roster?.call() ?? const [], q, e.nameOf);
    Widget section(String title, List<String> l) => l.isEmpty
        ? const SizedBox.shrink()
        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // css `.ls-add-h`
            Padding(padding: const EdgeInsets.only(top: 6, bottom: 4), child: Text('$title (${l.length})'.toUpperCase(), style: TextStyle(color: tk.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: .5))),
            for (final u in l)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: GsPressable(
                  key: ValueKey('add$u'),
                  onTap: () async {
                    if (!(s?.players.contains(u) ?? false) && e.addBlockedByTour) {
                      _toast('lsAddTourBlock');
                      return;
                    }
                    final nav = Navigator.of(context);
                    final ok = await e.addPickedPlayer(u);
                    if (ok) nav.pop();
                  },
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 46),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: tk.surface, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: tk.border)),
                    child: Row(children: [
                      LiveAvatar(e.nameOf(u), uid: u, size: 30),
                      const SizedBox(width: 10),
                      Expanded(child: Text(e.nameOf(u), style: TextStyle(color: tk.text, fontSize: 14, fontWeight: FontWeight.w600))),
                      Container(width: 18, height: 18, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: tk.primary.withValues(alpha: .8)), child: const GsIcon('plus', size: 12, color: Colors.white)),
                    ]),
                  ),
                ),
              ),
          ]);
    return GsSheet(
      title: t('lsAddPlayerBtn'),
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: SizedBox(width: double.infinity, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GsInput(key: const ValueKey('addSearch'), hint: t('lsAddSearch'), group: false, onChanged: (v) => setState(() => q = v)),
          const SizedBox(height: 8),
          section(t('lsAddInSession'), lists.inSession),
          section(t('lsAddGroup'), lists.group),
          if (lists.inSession.isEmpty && lists.group.isEmpty) Padding(padding: const EdgeInsets.all(12), child: Text(t('lsAddNone'), style: TextStyle(color: tk.textMuted, fontSize: 13))),
          if (e.canAddGuest) ...[
            const SizedBox(height: 12),
            // css `.ls-add-guest`: heading, then the name field and the Add button on one row
            Text(t('lsAddGuest').toUpperCase(), style: TextStyle(color: tk.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: .5)),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: GsInput(key: const ValueKey('guestName'), controller: guest, hint: t('name'), group: false, maxLength: 40)),
              const SizedBox(width: 8),
              GsButton(key: const ValueKey('guestAdd'), label: t('lsAddDo'), expand: false, onPressed: busy ? null : _addGuest),
            ]),
          ],
          const SizedBox(height: 12),
          GsButton(label: t('close'), kind: GsButtonKind.secondary, onPressed: () => Navigator.pop(context)),
        ])),
      ),
    );
  }
}
