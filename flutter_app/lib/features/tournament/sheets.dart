/// Dialogs and bottom sheets of the tournament screen: the yes/no question, Change player, series format, rules (i)
/// and Fairness. Ports of askConfirm, tourOpenSub, tourOpenFmt, tourOpenInfo and tourOpenFair.
library;

import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import 'controller.dart';
import 'engine.dart';
import 'info_model.dart';
import 'widgets.dart';

/// js askConfirm: a yes / no question. kind ask | warn | danger.
Future<bool> showTnAsk(BuildContext context, TnAsk a) async {
  final k = AppTokens.of(context);
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: k.card,
      title: Text(a.title, style: TextStyle(color: k.text, fontWeight: FontWeight.w800, fontSize: 17)),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (a.detail != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(a.detail!, style: TextStyle(color: a.kind == 'warn' ? k.orange : k.textSecondary, fontWeight: FontWeight.w700))),
          if (a.body != null) Text(a.body!, style: TextStyle(color: k.textSecondary, height: 1.4)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(a.no)),
        FilledButton(
          style: a.kind == 'danger' ? FilledButton.styleFrom(backgroundColor: k.red) : (a.kind == 'warn' ? FilledButton.styleFrom(backgroundColor: k.orange) : null),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(a.yes),
        ),
      ],
    ),
  );
  return r == true;
}

Widget _sheetFrame(BuildContext ctx, String title, List<Widget> children) {
  final k = AppTokens.of(ctx);
  return SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 12 + MediaQuery.viewInsetsOf(ctx).bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(child: Container(width: 40, height: 4, margin: const EdgeInsets.only(bottom: 10), decoration: BoxDecoration(color: k.border, borderRadius: BorderRadius.circular(2)))),
          Text(title, style: TextStyle(color: k.text, fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          ...children,
        ]),
      ),
    ),
  );
}

Future<T?> _sheet<T>(BuildContext context, WidgetBuilder b) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: AppTokens.of(context).card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: b,
    );

// ------------------------------------------------------------------ rules (i)

Future<void> showTnInfo(BuildContext context, TnController c) {
  final tt = c.T, n = tt != null ? (tt['n'] as num).toInt() : c.players.length;
  final per = tt != null ? tourPerMatch(c.sess, c.realMatches).per : 0;
  final m = tourInfoModel(n, tt, per);
  return _sheet<void>(context, (ctx) {
    final k = AppTokens.of(ctx);
    return _sheetFrame(ctx, m.title, [
      if (m.sub.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(m.sub, style: TextStyle(color: k.textMuted))),
      for (final s in m.secs)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (s.h.isNotEmpty) Text(s.h, style: TextStyle(color: k.accent, fontWeight: FontWeight.w800)),
            for (final p in s.p) Padding(padding: const EdgeInsets.only(top: 4), child: Text(p, style: TextStyle(color: k.textSecondary, height: 1.4))),
          ]),
        ),
      TnBtn(t('close'), primary: true, onTap: () => Navigator.pop(ctx)),
    ]);
  });
}

// ------------------------------------------------------------------ fairness

Future<void> showTnFair(BuildContext context, TnController c) => _sheet<void>(context, (ctx) {
      return _sheetFrame(ctx, t('tourFairTitle'), [
        TnMeetCard(c: c),
        TnRestCard(c: c),
        TnBtn(t('close'), primary: true, onTap: () => Navigator.pop(ctx)),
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
      for (final f in const [1, 2, 3])
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: InkWell(
            borderRadius: BorderRadius.circular(Gs.rMd),
            onTap: () {
              Navigator.pop(ctx);
              c.askFormat(key, f);
            },
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: f == cur ? k.primary : k.border, width: f == cur ? 2 : 1)),
              child: Row(children: [
                Icon(f == cur ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: f == cur ? k.primary : k.textMuted),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${t('tourFmtName$f')}${f == 3 ? '  (${t('tourFmtDefault')})' : ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text(t('tourFmtDesc$f'), style: TextStyle(color: k.textMuted, fontSize: 12)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      TnBtn(t('cancel'), onTap: () => Navigator.pop(ctx)),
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
      final kids = <Widget>[
        Text(t('tourSubWho'), style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final i in onList)
            TnChip(c.plain(i), on: from == i, leading: TnAvatar(uid: tourUid(tt, i), name: c.plain(i), url: c.users[tourUid(tt, i)]?.avatarUrl, size: 22), onTap: () {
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
        kids.addAll([
          const SizedBox(height: 12),
          Text(t('tourOutWhy'), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [for (final w in tourWhy) TnChip(t('tourWhy_$w'), on: why == w, onTap: () => setS(() => why = w))]),
          const SizedBox(height: 8),
          TextField(
            controller: noteCtl,
            maxLength: 60,
            onChanged: (v) => note = v,
            decoration: InputDecoration(hintText: t('tourOutNote'), isDense: true, counterText: ''),
          ),
          const SizedBox(height: 8),
          Text(t('tourSubIn'), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          if (el.isEmpty)
            Text(t('tourSubNone'), style: TextStyle(color: k.orange))
          else
            for (final i in ranked)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: InkWell(
                  borderRadius: BorderRadius.circular(Gs.rMd),
                  onTap: () => setS(() {
                    to = i;
                    picked = true;
                  }),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: to == i ? k.primary : k.border, width: to == i ? 2 : 1)),
                    child: Row(children: [
                      TnAvatar(uid: tourUid(tt, i), name: c.plain(i), url: c.users[tourUid(tt, i)]?.avatarUrl, size: 28),
                      const SizedBox(width: 8),
                      Expanded(child: Text(c.plain(i), style: const TextStyle(fontWeight: FontWeight.w700))),
                      Text(t('tourSubPlayed', {'k': tourPlayed(tt, i)}), style: TextStyle(color: k.textMuted, fontSize: 12)),
                      if (i == auto) TnTag(t('tourSubPicked'), color: k.accent),
                    ]),
                  ),
                ),
              ),
          const SizedBox(height: 8),
          Text(t('tourSubFor'), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            TnChip(t('tourSubOne'), on: !allGames, onTap: () => setS(() => allGames = false)),
            TnChip(t('tourSubAll', {'name': c.plain(from)}), on: allGames, onTap: () => setS(() => allGames = true)),
          ]),
        ]);
      } else {
        kids.addAll([const SizedBox(height: 8), TnNote(t('tourSubPick'))]);
      }
      kids.addAll([
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: TnBtn(t('tourSubGo'), primary: true, onTap: from < 0 ? null : () {
              final f = from, tt0 = to, w = why, nn = note, al = allGames;
              Navigator.pop(ctx);
              c.askSub(gi, from: f, to: tt0, why: w, note: nn, all: al);
            }),
          ),
          const SizedBox(width: 8),
          Expanded(child: TnBtn(t('cancel'), onTap: () => Navigator.pop(ctx))),
        ]),
      ]);
      return _sheetFrame(ctx, t('tourSubTitle', {'game': lab}), kids);
    });
  }).whenComplete(noteCtl.dispose);
}
