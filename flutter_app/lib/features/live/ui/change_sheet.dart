// The Change player sheet of a tournament game (js lsChangeOpen / _lsChgDraw, keys lsChg*): who goes out, "this match
// only / all matches left", the ranked substitutes ("Best pick", "k played"), and a walkover when nobody is free.
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../engine/live_engine.dart';

/// Opens the sheet for the engine's [LiveEngine.chg]. It closes itself when the engine closes the sheet.
Future<void> showChangeSheet(BuildContext context, LiveEngine engine) async {
  await showGsSheet<void>(
    context,
    builder: (ctx) => ListenableBuilder(
      listenable: engine,
      builder: (ctx, _) {
        if (engine.chg == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (ctx.mounted && Navigator.of(ctx).canPop()) Navigator.of(ctx).pop();
          });
        }
        return ChangeSheetBody(engine: engine);
      },
    ),
  );
  engine.changeClose(); // dismissed by a tap outside or a swipe
}

class ChangeSheetBody extends StatelessWidget {
  const ChangeSheetBody({super.key, required this.engine});
  final LiveEngine engine;

  Widget _head(AppTokens k, String text) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(text.toUpperCase(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: k.textMuted, letterSpacing: .5)),
      );

  /// css `.ls-chg-chip`: pill, 40 high, avatar 26 + name; `.on` = accent ring
  Widget _chip(AppTokens k, {required bool on, required VoidCallback onTap, required Widget child, Key? key}) => GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
          decoration: BoxDecoration(
            color: k.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: on ? k.accent : k.border, width: on ? 2 : 1.5),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [child]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final g = engine.game, c = engine.chg;
    if (g == null || c == null) return const SizedBox.shrink();
    final on = [...g.a, ...g.b];
    final kids = <Widget>[
      Text(t('lsChgTitle'), textAlign: TextAlign.center, style: GsText.sheetTitle.copyWith(color: k.text)),
      const SizedBox(height: 8),
      _head(k, t('lsChgOut')),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final u in on)
          _chip(k, key: ValueKey('chgOut$u'), on: u == c.out, onTap: () => engine.changeOut(u), child: Row(mainAxisSize: MainAxisSize.min, children: [
            GsPersonAvatar(uid: u, size: 26),
            const SizedBox(width: 6),
            Text(engine.nameOf(u), style: TextStyle(color: k.text, fontWeight: FontWeight.w600)),
          ])),
      ]),
      _head(k, t('lsChgScope')),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final all in const [false, true])
          Builder(builder: (_) {
            final sel = c.all == all;
            return GestureDetector(
              key: ValueKey(all ? 'chgAll' : 'chgOne'),
              behavior: HitTestBehavior.opaque,
              onTap: () => engine.changeScope(all),
              child: Container(
                constraints: const BoxConstraints(minHeight: 40),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(999), border: Border.all(color: sel ? k.accent : k.border, width: sel ? 2 : 1.5)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [Text(t(all ? 'lsChgAllLeft' : 'lsChgOne'), style: TextStyle(color: k.text, fontWeight: FontWeight.w600))]),
              ),
            );
          }),
      ]),
    ];
    if (c.out == null) {
      kids.addAll([const SizedBox(height: 8), Text(t('lsChgPick'), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted))]);
    } else {
      final tc = engine.changeCands();
      final list = tc?.cands ?? const <({String u, int k})>[];
      kids.addAll([_head(k, t('lsChgIn')), const SizedBox(height: 8)]);
      for (final x in list) {
        final best = x.u == tc?.best;
        kids.add(Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: GestureDetector(
            key: ValueKey('chgIn${x.u}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => engine.changeIn(x.u),
            child: Container(
              constraints: const BoxConstraints(minHeight: 46),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: best ? k.accent : k.border, width: best ? 2 : 1)),
              child: Row(children: [
                Expanded(child: GsPersonName(x.u, size: 30)),
                Text.rich(TextSpan(children: [
                  if (best) TextSpan(text: '${t('lsChgBest')} ', style: TextStyle(color: k.accent, fontWeight: FontWeight.w700)),
                  TextSpan(text: t('lsChgPlayed', {'k': x.k})),
                ]), style: TextStyle(fontSize: 12, color: k.textMuted)),
              ]),
            ),
          ),
        ));
      }
      if (list.isEmpty) {
        kids.addAll([
          Text(t('tourSubNone'), style: TextStyle(fontSize: Gs.tXs, color: k.textMuted)),
          const SizedBox(height: 8),
          GsButton(key: const ValueKey('chgWalkover'), label: t('lsChgWalkover'), kind: GsButtonKind.secondary, onPressed: () => _walkover(context)),
        ]);
      }
    }
    kids.addAll([const SizedBox(height: 8), GsButton(key: const ValueKey('chgClose'), label: t('close'), kind: GsButtonKind.secondary, onPressed: engine.changeClose)]);
    return GsSheet(align: CrossAxisAlignment.stretch, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: kids));
  }

  /// js lsChangeWalkover: close this sheet, the tournament's stand-in sheet asks, and the game ends as a walkover
  Future<void> _walkover(BuildContext context) async {
    final g = engine.game, port = engine.tourPort;
    if (g == null || port == null || g.tour == null) return;
    final nav = Navigator.of(context, rootNavigator: true).context;
    final tour = g.tour!, a = [...g.a], b = [...g.b];
    engine.changeClose();
    final done = await port.walkover(nav, tour, a, b);
    if (done) await engine.exit();
  }
}
