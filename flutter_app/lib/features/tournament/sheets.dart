/// Dialogs and bottom sheets of the tournament screen: the yes/no question, Change player, series format, rules (i)
/// and Fairness. Ports of askConfirm, tourOpenSub, tourOpenFmt, tourOpenInfo and tourOpenFair.
library;

import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

import 'controller.dart';
import 'engine.dart';
import 'info_model.dart';
import 'tn_style.dart';
import 'widgets.dart';

/// js askConfirm: a yes / no question as a bottom sheet (css `.sheet.ask`): tinted round icon, title, optional detail pill,
/// body, a full-width answer (gradient, or red for danger) and a quiet Cancel. kind ask | warn | danger.
Future<bool> showTnAsk(BuildContext context, TnAsk a) async {
  final r = await showGsSheet<bool>(
    context,
    builder: (ctx) {
      final k = AppTokens.of(ctx);
      final b = Theme.of(ctx).brightness;
      final danger = a.kind == 'danger', warn = a.kind == 'warn';
      final tint = danger ? k.red : (warn ? k.orange : k.accent);
      final ink = danger ? k.dangerText(b) : (warn ? k.orange : k.accentText(b));
      return TnScope(child: GsSheet(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(
            child: Container(
              width: 60,
              height: 60,
              margin: const EdgeInsets.only(top: 6, bottom: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: tint.withValues(alpha: warn ? 0.18 : 0.16), shape: BoxShape.circle),
              child: GsIcon(danger ? 'trash' : (warn ? 'warning' : 'question'), size: 28, color: ink),
            ),
          ),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Text(a.title, textAlign: TextAlign.center, style: GsText.sheetTitle.copyWith(color: k.text, fontSize: 17))),
          if (a.detail != null)
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(color: k.chipBg, borderRadius: BorderRadius.circular(Gs.rPill), border: Border.all(color: k.controlBorder, width: Gs.bw)),
                child: Text(a.detail!, textAlign: TextAlign.center, style: TextStyle(color: k.text, fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            ),
          if (a.body != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(a.body!, textAlign: TextAlign.center, style: TextStyle(color: k.textSecondary, fontSize: 14))),
          const SizedBox(height: 20),
          _AskBtn(a.yes, danger: danger, onTap: () => Navigator.pop(ctx, true)),
          const SizedBox(height: 8),
          _AskBtn(a.no, quiet: true, onTap: () => Navigator.pop(ctx, false)),
        ]),
      ));
    },
  );
  return r == true;
}

/// css `.ask-btns button`: 50 high, r14, 16 / 700; quiet = the Cancel text button
class _AskBtn extends StatelessWidget {
  const _AskBtn(this.label, {required this.onTap, this.danger = false, this.quiet = false});
  final String label;
  final VoidCallback onTap;
  final bool danger;
  final bool quiet;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return GsPressable(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 50),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(Gs.s3),
        decoration: BoxDecoration(
          color: danger ? TnColors.dangerSolid : null,
          gradient: danger || quiet ? null : GsGradients.brand(k),
          borderRadius: BorderRadius.circular(Gs.rMenu),
        ),
        child: Text(label, textAlign: TextAlign.center, style: TextStyle(color: quiet ? k.textSecondary : Colors.white, fontSize: 16, fontWeight: quiet ? FontWeight.w600 : FontWeight.w700)),
      ),
    );
  }
}

/// A sheet body: title centred, content left-aligned with 10 between the parts (css `.tn-subwrap .sheet`)
Widget _sheetFrame(BuildContext ctx, String title, List<Widget> children) => GsSheet(
      title: title,
      align: CrossAxisAlignment.stretch,
      child: Padding(padding: const EdgeInsets.only(top: 10), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: tnGap(children, 10))),
    );

Future<T?> _sheet<T>(BuildContext context, WidgetBuilder b) => showGsSheet<T>(context, builder: (ctx) => TnScope(child: b(ctx)));

// ------------------------------------------------------------------ rules (i)

Future<void> showTnInfo(BuildContext context, TnController c) {
  final tt = c.T, n = tt != null ? (tt['n'] as num).toInt() : c.players.length;
  final per = tt != null ? tourPerMatch(c.sess, c.realMatches).per : 0;
  final m = tourInfoModel(n, tt, per);
  return _sheet<void>(context, (ctx) {
    final k = AppTokens.of(ctx);
    return _sheetFrame(ctx, m.title, [
      if (m.sub.isNotEmpty) Text(m.sub, textAlign: TextAlign.center, style: TextStyle(color: k.textMuted, fontSize: 12)),
      for (final s in m.secs)
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: tnGap([
          if (s.h.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(tnCap(s.h), style: TextStyle(color: k.accentText(Theme.of(ctx).brightness), fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.72))),
          for (final p in s.p) Text(p, style: TextStyle(color: k.text, fontSize: 14, height: 1.45)),
        ], 4)),
      TnBtn(t('close'), primary: true, small: false, onTap: () => Navigator.pop(ctx)),
    ]);
  });
}

// ------------------------------------------------------------------ fairness

Future<void> showTnFair(BuildContext context, TnController c) => _sheet<void>(context, (ctx) {
      return _sheetFrame(ctx, t('tourFairTitle'), [
        TnMeetCard(c: c),
        TnRestCard(c: c),
        TnBtn(t('close'), primary: true, small: false, onTap: () => Navigator.pop(ctx)),
      ]);
    });

// ------------------------------------------------------------------ series format

Future<void> showTnFormat(BuildContext context, TnController c, String key) {
  final tt = c.T;
  if (tt == null || !tourCanFormat(tt, key)) return Future.value();
  final cur = tourSerFmt(tt, key);
  return _sheet<void>(context, (ctx) {
    final k = AppTokens.of(ctx);
    return _sheetFrame(ctx, t('tourFmtTitle', {'s': c.serName(key)}), [
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: tnGap([
        for (final f in const [1, 2, 3])
          GsPressable(
            onTap: () {
              Navigator.pop(ctx);
              c.askFormat(key, f);
            },
            child: Container(
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: f == cur ? k.accent.withValues(alpha: 0.12) : k.card, borderRadius: BorderRadius.circular(Gs.rMenu), border: Border.all(color: f == cur ? k.accent : k.border, width: 1.5)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // css `.tn-fo-dot`: 20px ring, filled centre when chosen
                Container(
                  width: 20,
                  height: 20,
                  margin: const EdgeInsets.only(top: 2),
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: f == cur ? k.accent : k.textMuted, width: 2)),
                  child: f == cur ? Center(child: Container(width: 8, height: 8, decoration: BoxDecoration(color: k.accent, shape: BoxShape.circle))) : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: tnGap([
                    Text.rich(TextSpan(children: [
                      TextSpan(text: t('tourFmtName$f')),
                      if (f == 3) TextSpan(text: '  ${t('tourFmtDefault')}', style: TextStyle(color: k.textMuted, fontSize: 11, fontWeight: FontWeight.w700)),
                    ]), style: TextStyle(color: k.text, fontSize: 14, fontWeight: FontWeight.w700)),
                    Text(t('tourFmtDesc$f'), style: TextStyle(color: k.textSecondary, fontSize: 12)),
                  ], 3)),
                ),
              ]),
            ),
          ),
      ], 8)),
      TnBtn(t('cancel'), small: false, onTap: () => Navigator.pop(ctx)),
    ]);
  });
}

// ------------------------------------------------------------------ change player

/// [on] = who is on court now (positions); null = from the saved game
Future<void> showTnSub(BuildContext context, TnController c, int gi, {List<int>? on}) {
  final tt = c.T;
  if (tt == null) return Future.value();
  final all = tourAll(tt);
  if (gi < 0 || gi >= all.length) return Future.value();
  final g = all[gi];
  if (tourDone(g) || g['wo'] == true || g['v'] == true) return Future.value();
  final onList = on ?? [...tourOn(g).a, ...tourOn(g).b];
  var from = -1, to = -1;
  var why = 'injury', note = '', allGames = true, picked = false;
  final noteCtl = TextEditingController();
  return _sheet<void>(context, (ctx) {
    return StatefulBuilder(builder: (ctx, setS) {
      final k = AppTokens.of(ctx);
      final lab = g['ph'] == 'rot' ? t('tourGame', {'k': gi + 1}) : c.labText(g['lab']);
      final lbl = TextStyle(color: k.text, fontSize: 13, fontWeight: FontWeight.w700);
      final kids = <Widget>[
        Text(t('tourSubWho'), style: lbl),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final i in onList)
            TnChip(c.plain(i), on: from == i, minHeight: 44, leading: TnAvatar(uid: tourUid(tt, i), name: c.plain(i), url: c.users[tourUid(tt, i)]?.avatarUrl, size: 28), onTap: () {
              setS(() {
                if (from != i) {
                  from = i;
                  picked = false;
                }
              });
            }),
        ]),
      ];
      if (from >= 0) {
        final el = tourEligible(tt, g, from, onList);
        final auto = tourAutoPick(tt, g, from, c.posName, onList);
        if (!picked || !el.contains(to)) {
          to = auto;
          picked = false;
        }
        final ranked = tourRankEligible(tt, g, from, c.posName, onList);
        const ok = Color(0xFF22C55E); // css `.tn-pick.on`
        kids.addAll([
          Text(t('tourOutWhy'), style: lbl),
          Wrap(spacing: 8, runSpacing: 6, children: [for (final w in tourWhy) TnChip(t('tourWhy_$w'), on: why == w, minHeight: 44, onTap: () => setS(() => why = w))]),
          TextField(
            controller: noteCtl,
            maxLength: 60,
            onChanged: (v) => note = v,
            decoration: InputDecoration(hintText: t('tourOutNote'), isDense: true, counterText: ''),
          ),
          Text(t('tourSubIn'), style: lbl),
          if (el.isEmpty)
            Text(t('tourSubNone'), style: TextStyle(color: k.red, fontSize: 13, fontWeight: FontWeight.w700))
          else
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: tnGap([
              for (final i in ranked)
                GsPressable(
                  onTap: () => setS(() {
                    to = i;
                    picked = true;
                  }),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: to == i ? ok.withValues(alpha: 0.10) : k.card, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: to == i ? ok : k.border, width: 1.5)),
                    child: Row(children: [
                      TnAvatar(uid: tourUid(tt, i), name: c.plain(i), url: c.users[tourUid(tt, i)]?.avatarUrl, size: 28),
                      const SizedBox(width: 10),
                      Expanded(child: Text(c.plain(i), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: k.text, fontSize: 14, fontWeight: FontWeight.w700))),
                      Text(t('tourSubPlayed', {'k': tourPlayed(tt, i)}), style: TextStyle(color: k.textMuted, fontSize: 12)),
                      if (i == auto) TnTag(t('tourSubPicked'), color: ok),
                    ]),
                  ),
                ),
            ], 6)),
          Text(t('tourSubFor'), style: lbl),
          Wrap(spacing: 8, runSpacing: 6, children: [
            TnChip(t('tourSubOne'), on: !allGames, minHeight: 44, onTap: () => setS(() => allGames = false)),
            TnChip(t('tourSubAll', {'name': c.plain(from)}), on: allGames, minHeight: 44, onTap: () => setS(() => allGames = true)),
          ]),
        ]);
      } else {
        kids.add(TnNote(t('tourSubPick')));
      }
      kids.add(Row(children: [
        Expanded(
          child: TnBtn(t('tourSubGo'), primary: true, small: false, solid: true, minHeight: 44, onTap: from < 0 ? null : () {
            final f = from, tt0 = to, w = why, nn = note, al = allGames;
            Navigator.pop(ctx);
            c.askSub(gi, from: f, to: tt0, why: w, note: nn, all: al);
          }),
        ),
        const SizedBox(width: 8),
        Expanded(child: TnBtn(t('cancel'), small: false, minHeight: 44, onTap: () => Navigator.pop(ctx))),
      ]));
      return _sheetFrame(ctx, t('tourSubTitle', {'game': lab}), kids);
    });
  }).whenComplete(noteCtl.dispose);
}
