import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../engine/live_engine.dart';
import '../logic/live_rules.dart';
import 'live_support.dart';

/// "+ Add player" (v277): someone who may edit the session adds a session player or a group member (who joins the session first).
/// Guests (manual players) are created in Settings > Players (P1); the web's inline guest field needs the manual-player write of P1.
Future<void> showAddPlayerSheet(BuildContext context, LiveEngine engine) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _AddSheet(engine: engine),
    );

class _AddSheet extends StatefulWidget {
  const _AddSheet({required this.engine});
  final LiveEngine engine;
  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  String q = '';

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
            Padding(padding: const EdgeInsets.only(top: 12, bottom: 4), child: Text('$title (${l.length})', style: TextStyle(color: tk.textMuted, fontWeight: FontWeight.w700))),
            for (final u in l)
              ListTile(
                key: ValueKey('add$u'),
                dense: true,
                leading: LiveAvatar(e.nameOf(u), uid: u, size: 30),
                title: Text(e.nameOf(u), style: TextStyle(color: tk.text)),
                trailing: const Icon(Icons.add),
                onTap: () async {
                  final nav = Navigator.of(context);
                  final ok = await e.addPickedPlayer(u);
                  if (ok) nav.pop();
                },
              ),
          ]);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        color: tk.card,
        padding: const EdgeInsets.all(16),
        child: ListView(shrinkWrap: true, children: [
          Text(t('lsAddPlayerBtn'), style: TextStyle(color: tk.text, fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('addSearch'),
            decoration: InputDecoration(hintText: t('lsAddSearch'), prefixIcon: const Icon(Icons.search)),
            onChanged: (v) => setState(() => q = v),
          ),
          section(t('lsAddInSession'), lists.inSession),
          section(t('lsAddGroup'), lists.group),
          if (lists.inSession.isEmpty && lists.group.isEmpty) Padding(padding: const EdgeInsets.all(12), child: Text(t('lsAddNone'), style: TextStyle(color: tk.textMuted))),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: () => Navigator.pop(context), child: Text(t('close'))),
        ]),
      ),
    );
  }
}
