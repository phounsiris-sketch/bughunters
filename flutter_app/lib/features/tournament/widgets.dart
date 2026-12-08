/// Building blocks of the tournament screen: a port of the view functions of js/tournament.js (_tnGame, _tnStandCard,
/// _tnPairCard, _tnBracket, _tnWinner ...). All colours come from the core tokens (AppTokens), all texts from t().
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import '_contracts.dart';
import 'controller.dart';
import 'engine.dart';

// ------------------------------------------------------------------ small pieces

/// Steady colour for a player without a photo (js _hofColor: same player, same colour)
const List<Color> hofInitColors = [
  Color(0xFF7C3AED), Color(0xFF0D9488), Color(0xFFDB2777), Color(0xFF2563EB), Color(0xFFEA580C), Color(0xFF16A34A), Color(0xFF9333EA), Color(0xFF0891B2),
];
Color hofColor(String? uid) {
  var h = 0;
  for (final u in (uid == null || uid.isEmpty ? '?' : uid).codeUnits) {
    h = (h * 31 + u) & 0xFFFFFFFF;
  }
  return hofInitColors[h % hofInitColors.length];
}

/// Round photo, or the first letter on a coloured circle
class TnAvatar extends ConsumerWidget {
  const TnAvatar({super.key, required this.uid, required this.name, this.url, this.size = 24});
  final String uid;
  final String name;
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ImageProvider? img;
    if (url != null && url!.isNotEmpty) img = ref.watch(tnImageProvider(url!)).value;
    final letter = (name.isEmpty ? '?' : name.characters.first).toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: hofColor(uid), image: img == null ? null : DecorationImage(image: img, fit: BoxFit.cover)),
      alignment: Alignment.center,
      child: img == null ? Text(letter, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: size * 0.5)) : null,
    );
  }
}

/// Photo AND name (the web PersonChip rule)
class TnWho extends StatelessWidget {
  const TnWho({super.key, required this.c, required this.uid, this.size = 22, this.bold = false});
  final TnController c;
  final String uid;
  final double size;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final nm = c.nameOf(uid);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      TnAvatar(uid: uid, name: nm, url: c.users[uid]?.avatarUrl, size: size),
      const SizedBox(width: 6),
      Flexible(child: Text(nm, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w600, fontSize: 14))),
    ]);
  }
}

class TnSection extends StatelessWidget {
  const TnSection({super.key, this.title, required this.child, this.accent = false, this.padding = const EdgeInsets.all(14)});
  final String? title;
  final Widget child;
  final bool accent;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: padding,
      decoration: BoxDecoration(
        color: k.card,
        borderRadius: BorderRadius.circular(Gs.rLg),
        border: Border.all(color: accent ? k.accent.withValues(alpha: 0.5) : k.border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (title != null) ...[Text(title!, style: TextStyle(color: k.text, fontSize: 16, fontWeight: FontWeight.w800)), const SizedBox(height: 8)],
        child,
      ]),
    );
  }
}

class TnNote extends StatelessWidget {
  const TnNote(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(text, style: TextStyle(color: AppTokens.of(context).textSecondary, fontSize: 13, height: 1.35)),
      );
}

/// Small action button (the web .tn-b)
class TnBtn extends StatelessWidget {
  const TnBtn(this.label, {super.key, required this.onTap, this.primary = false, this.danger = false, this.icon, this.small = true});
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool danger;
  final IconData? icon;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final fg = primary ? Colors.white : (danger ? k.red : k.text);
    final bg = primary ? k.primary : (danger ? k.red.withValues(alpha: 0.12) : k.chipBg);
    return Material(
      color: onTap == null ? bg.withValues(alpha: 0.5) : bg,
      borderRadius: BorderRadius.circular(Gs.rMd),
      child: InkWell(
        borderRadius: BorderRadius.circular(Gs.rMd),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: small ? 10 : 14),
          child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icon != null) ...[Icon(icon, size: 16, color: fg), const SizedBox(width: 6)],
            Flexible(child: Text(label, textAlign: TextAlign.center, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: small ? 13 : 15))),
          ]),
        ),
      ),
    );
  }
}

class TnChip extends StatelessWidget {
  const TnChip(this.label, {super.key, required this.on, required this.onTap, this.leading});
  final String label;
  final bool on;
  final VoidCallback onTap;
  final Widget? leading;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        borderRadius: BorderRadius.circular(Gs.rPill),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: on ? k.primary.withValues(alpha: 0.2) : k.chipBg,
            borderRadius: BorderRadius.circular(Gs.rPill),
            border: Border.all(color: on ? k.primary : k.border),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (leading != null) ...[leading!, const SizedBox(width: 6)],
            Text(label, style: TextStyle(color: k.text, fontSize: 13, fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
          ]),
        ),
      ),
    );
  }
}

class TnTag extends StatelessWidget {
  const TnTag(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final col = color ?? k.orange;
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: col.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(Gs.rPill)),
      child: Text(text, style: TextStyle(color: col, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }
}

// ------------------------------------------------------------------ sides of a game

/// One side of a game as it is played: a stand-in shows a gold tag "for Nith"
class TnSide extends StatelessWidget {
  const TnSide({super.key, required this.c, required this.g, required this.side, this.size = 22});
  final TnController c;
  final J g;
  final String side;
  final double size;
  @override
  Widget build(BuildContext context) {
    final on = tourOn(g);
    final arr = side == 'a' ? on.a : on.b;
    if (arr.isEmpty) return const Text('—');
    final t0 = c.T!;
    return Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
      for (final i in arr)
        Row(mainAxisSize: MainAxisSize.min, children: [
          TnWho(c: c, uid: tourUid(t0, i, g), size: size),
          if (tourSubOf(g, i) != null) TnTag(t('tourSubTag', {'name': c.plain(tourSubOf(g, i)!['from'] as int, g)})),
        ]),
    ]);
  }
}

String _show(J g, String side) {
  if (!tourDone(g) || g['v'] == true) return '–';
  final win = side == 'a' ? (g['sa'] as num) > (g['sb'] as num) : (g['sb'] as num) > (g['sa'] as num);
  if (g['wo'] == true) return win ? t('tourWO') : '–';
  return '${side == 'a' ? g['sa'] : g['sb']}';
}

String gameTxt(J g) => !tourDone(g) ? '–' : (g['v'] == true ? t('tourOutVoid') : (g['wo'] == true ? t('tourWO') : '${g['sa']}–${g['sb']}'));

String outText(TnController c, int p) {
  final o = p >= 0 ? tourOutOf(c.T!, p) : null;
  if (o == null) return '';
  final note = '${o['note'] ?? ''}';
  return t('tourOutTag', {'why': t('tourWhy_${o['why']}')}) + (note.isNotEmpty ? ' ($note)' : '');
}

Widget outTag(TnController c, int p) {
  final x = outText(c, p);
  return x.isEmpty ? const SizedBox.shrink() : TnTag(x, color: const Color(0xFFDC2626));
}

String hurtName(TnController c, int i) {
  final h = tourHurtOf(c.T!, i);
  return c.plain(i) + (h == null ? '' : ' (${t('tourWhy_${h['why']}')}${('${h['note'] ?? ''}').isNotEmpty ? ', ${h['note']}' : ''})');
}

Widget hurtTag(TnController c, int i) {
  final h = tourHurtOf(c.T!, i);
  return h == null ? const SizedBox.shrink() : TnTag(t('tourOutTag', {'why': t('tourWhy_${h['why']}')}), color: const Color(0xFFDC2626));
}

// ------------------------------------------------------------------ one game

class TnGameCard extends StatelessWidget {
  const TnGameCard({super.key, required this.c, required this.g, required this.idx, required this.cur, this.label});
  final TnController c;
  final J g;
  final int idx;
  final bool cur;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final t0 = c.T!;
    final d = tourDone(g);
    final v = g['v'] == true, wo = g['wo'] == true;
    final aw = d && !v && (g['sa'] as num) > (g['sb'] as num), bw = d && !v && (g['sb'] as num) > (g['sa'] as num);
    final gi = tourAll(t0).indexWhere((x) => identical(x, g));
    final editing = c.edit != null && c.edit!.gi == gi;
    final open = !d && !cur && tourAnyOrder(t0, g);
    final org = c.canRun;
    final border = cur ? k.primary : (open ? k.accent.withValues(alpha: 0.6) : k.border);

    final on = tourOn(g);
    final onList = [...on.a, ...on.b];
    final rest = <String>[], outs = <String>[];
    if (g['ph'] == 'rot') {
      for (var i = 0; i < _n(t0['n']); i++) {
        if (!onList.contains(i)) {
          final subbed = ((g['subs'] as List?) ?? const []).any((x) => x['from'] == i);
          if (tourHurtOf(t0, i) != null && (!d || subbed)) {
            outs.add(hurtName(c, i));
          } else {
            rest.add(c.plain(i, g));
          }
        }
      }
    }
    final subs = ((g['subs'] as List?) ?? const []).cast<Map>();

    final lines = <Widget>[];
    if (g['ph'] == 'rot') {
      lines.add(TnNote('${t('tourResting')} ${rest.isEmpty ? '—' : rest.join(', ')}${outs.isNotEmpty ? ' · ${t('tourRestOut', {'names': outs.join(', ')})}' : ''}'));
    } else if (subs.isNotEmpty) {
      lines.add(TnNote(t('tourRestOut', {
        'names': subs.map((x) => tourHurtOf(t0, x['from'] as int) != null ? hurtName(c, x['from'] as int) : '${c.plain(x['from'] as int, g)} (${t('tourWhy_${x['why']}')})').join(', ')
      })));
    }
    if (wo && g['woHurt'] != null) lines.add(TnNote(t('tourSubWoLine', {'name': c.plain(g['woHurt'] as int, g)})));
    if (!d) {
      for (final x in subs) {
        final run = tourRowRun(t0, g, x['to'] as int);
        if (run >= 3) lines.add(Text(t('tourSubRow', {'name': c.plain(x['to'] as int, g), 'k': run}), style: TextStyle(color: k.orange, fontSize: 12)));
      }
      if ((cur || open) && tourAnyOrder(t0, g) && tourAnyOrderCount(t0) >= 2) lines.add(TnNote(t('tourAnyOrder')));
    }

    Widget team(String side, bool win, int p) => Container(
          margin: const EdgeInsets.only(top: 6),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: d ? (win ? k.stSettled.withValues(alpha: 0.14) : k.chipBg.withValues(alpha: 0.5)) : k.chipBg,
            borderRadius: BorderRadius.circular(Gs.rMd),
          ),
          child: Row(children: [
            Expanded(child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [TnSide(c: c, g: g, side: side), outTag(c, p)])),
            const SizedBox(width: 8),
            Text(d ? _show(g, side) : '–', style: TextStyle(color: k.text, fontSize: 20, fontWeight: win ? FontWeight.w800 : FontWeight.w500, fontFeatures: const [FontFeature.tabularFigures()])),
          ]),
        );

    final statusText = d
        ? (v ? t('tourOutVoid') : (wo ? t('tourWO') : t('tourFinalScore')))
        : (cur ? t('tourUpNext') : (open ? t('tourReady') : t('tourWaiting')));

    Widget actions = const SizedBox.shrink();
    if (org && !wo && !v) {
      if (editing) {
        actions = _Editor(c: c, g: g);
      } else if (d) {
        final key = g['th'] == true ? 'th' : (g['fin'] == true ? 'fin' : '');
        final ser = key.isEmpty ? <J>[] : [for (final x in (t0['po'] as List).cast<J>()) if (x[key] == true) x];
        final rmOk = key.isNotEmpty && ser.indexWhere((x) => identical(x, g)) == 1;
        actions = Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            TnBtn(t('tourCorrect'), onTap: () => c.openEdit(gi)),
            if (rmOk) TnBtn(t('tourRmGame'), danger: true, onTap: () => c.askRemove(gi)),
          ]),
        );
      } else if (cur || open) {
        actions = Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            Expanded(child: TnBtn(t('lsTitle'), primary: true, icon: Icons.scoreboard_outlined, onTap: () => c.startLive(gi))),
            const SizedBox(width: 6),
            Expanded(child: TnBtn(t('addScore'), icon: Icons.edit_outlined, onTap: () => c.openEdit(gi))),
            const SizedBox(width: 6),
            Expanded(child: TnBtn(t('tourSubBtn'), icon: Icons.swap_horiz, onTap: () => c.requestSub?.call(gi))),
          ]),
        );
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: k.surface,
        borderRadius: BorderRadius.circular(Gs.rLg),
        border: Border.all(color: border, width: cur ? 2 : 1),
      ),
      child: Opacity(
        opacity: (!d && !cur && !open) ? 0.72 : 1,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Flexible(child: Text(label ?? t('tourGame', {'k': idx}), style: TextStyle(color: k.textSecondary, fontSize: 12, fontWeight: FontWeight.w700))),
            Text(statusText, style: TextStyle(color: cur ? k.accent : k.textMuted, fontSize: 12, fontWeight: FontWeight.w700)),
          ]),
          team('a', aw, _n(g['pa'] ?? -1)),
          team('b', bw, _n(g['pb'] ?? -1)),
          ...lines,
          actions,
        ]),
      ),
    );
  }
}

class _Editor extends StatelessWidget {
  const _Editor({required this.c, required this.g});
  final TnController c;
  final J g;
  @override
  Widget build(BuildContext context) {
    final e = c.edit!;
    Widget stepper(String side, int sc) => Container(
          margin: const EdgeInsets.only(top: 8),
          child: Row(children: [
            Expanded(child: TnSide(c: c, g: g, side: side)),
            IconButton(tooltip: t('tourMinus'), onPressed: () => c.adjust(side, -1), icon: const Icon(Icons.remove_circle_outline)),
            SizedBox(width: 36, child: Text('$sc', textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
            IconButton(tooltip: t('tourPlus'), onPressed: () => c.adjust(side, 1), icon: const Icon(Icons.add_circle_outline)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      stepper('a', e.sa),
      stepper('b', e.sb),
      if (e.err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(e.err, style: TextStyle(color: AppTokens.of(context).red, fontWeight: FontWeight.w700))),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: TnBtn(t('tourSave'), primary: true, onTap: c.saveScore)),
        const SizedBox(width: 8),
        Expanded(child: TnBtn(t('cancel'), onTap: c.cancelEdit)),
      ]),
    ]);
  }
}

// ------------------------------------------------------------------ tables

Widget _cell(String s, {bool head = false, bool left = false, Color? color, bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
      child: Text(s, textAlign: left ? TextAlign.left : TextAlign.center, style: TextStyle(color: color, fontSize: 13, fontWeight: head || bold ? FontWeight.w800 : FontWeight.w500)),
    );

String _signed(int d) => '${d > 0 ? '+' : ''}$d';

class TnStandCard extends StatelessWidget {
  const TnStandCard({super.key, required this.c, required this.ph});
  final TnController c;
  final int ph;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final t0 = c.T!;
    final r = tourStats(t0), q = tourQ(t0), f2 = tourFmt(t0) == 2;
    final rows = <TableRow>[
      TableRow(children: [
        _cell('#', head: true),
        _cell(t('tourPlayer'), head: true, left: true),
        _cell(t('tourColP'), head: true),
        _cell(t('tourColW'), head: true),
        _cell(t('tourColL'), head: true),
        _cell('+/−', head: true),
      ]),
    ];
    for (var i = 0; i < r.length; i++) {
      final s = r[i], d = (s['pf'] as int) - (s['pa'] as int), id = s['id'] as int;
      final top = f2 ? (ph >= 1 && q < r.length ? i < q : ph >= 1) : (ph >= 1 && (i < 2 || i >= r.length - 2));
      final k2 = tourPlayedSubs(t0, id);
      rows.add(TableRow(
        decoration: BoxDecoration(
          color: top ? k.accent.withValues(alpha: 0.10) : null,
          border: f2 && ph >= 1 && q < r.length && i == q - 1 ? Border(bottom: BorderSide(color: k.accent, width: 2)) : null,
        ),
        children: [
          _cell('${i + 1}', color: k.textMuted),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
              TnWho(c: c, uid: tourUid(t0, id)),
              hurtTag(c, id),
              if (k2 > 0) TnTag(t('tourSubPlus', {'k': k2})),
            ]),
          ),
          _cell('${s['p']}'),
          _cell('${s['w']}'),
          _cell('${s['l']}'),
          _cell(_signed(d)),
        ],
      ));
    }
    return TnSection(
      title: t('tourStandTitle'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: MediaQuery.sizeOf(context).width - 60),
            child: Table(
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              columnWidths: const {0: FixedColumnWidth(32), 1: FlexColumnWidth(), 2: FixedColumnWidth(36), 3: FixedColumnWidth(36), 4: FixedColumnWidth(36), 5: FixedColumnWidth(48)},
              children: rows,
            ),
          ),
        ),
        TnNote(f2 ? t(q < r.length ? 'tourStandHintQ' : 'tourStandHintAll', {'q': q}) : t('tourStandHint')),
      ]),
    );
  }
}

/// A stand-in's rotation games for someone else (js _tnStandTag)
int tourPlayedSubs(J t, int i) => tourGames(t).where((g) => tourDone(g) && g['wo'] != true && g['v'] != true && tourSubOf(g, i) != null).length;

String tourPairsList(int q) => [for (var k = 1; k <= q / 2; k++) '#$k+#${q + 1 - k}'].join(', ');

class TnPairCard extends StatelessWidget {
  const TnPairCard({super.key, required this.c, required this.pairs});
  final TnController c;
  final List<J> pairs;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final t0 = c.T!;
    final live = c.canRun && t0['drawn'] == true && !tourComplete(t0);
    final f2 = tourFmt(t0) == 2;
    final children = <Widget>[
      TnNote(f2 ? t('tourPairsHintQ', {'list': tourPairsList(tourQ(t0))}) : t(_n(t0['n']) == 8 ? 'tourPairsHint8' : 'tourPairsHint6')),
    ];
    for (var kk = 0; kk < pairs.length; kk++) {
      final p = pairs[kk], m = (p['m'] as List).cast<int>(), out = tourOutOf(t0, kk);
      final diff = p['diff'] as int, ranks = (p['ranks'] as List).cast<int>();
      children.add(Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: out != null ? k.red.withValues(alpha: 0.5) : k.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            TnTag(t('tourPairN', {'n': p['seed']}), color: k.accent),
            const Spacer(),
            Text(t('tourPairRk', {'a': ranks[0], 'b': ranks[1], 'd': _signed(diff)}), style: TextStyle(color: k.textMuted, fontSize: 12)),
          ]),
          const SizedBox(height: 6),
          Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            for (final i in m) Row(mainAxisSize: MainAxisSize.min, children: [TnWho(c: c, uid: tourUid(t0, i)), hurtTag(c, i)]),
          ]),
          if (out != null) ...[
            const SizedBox(height: 6),
            Row(children: [outTag(c, kk), const Spacer(), if (live) TnBtn(t('tourOutBack'), onTap: () => c.askUndoOut(kk))]),
          ] else if (live) ...[
            const SizedBox(height: 6),
            if (c.out != null && c.out!.p == kk) _OutPanel(c: c) else TnBtn(t('tourOutBtn'), onTap: () => c.outOpen(kk)),
          ],
        ]),
      ));
    }
    if (f2 && _n(t0['n']) > tourQ(t0)) {
      final below = tourStats(t0).skip(tourQ(t0)).map((x) => c.plain(x['id'] as int)).join(', ');
      children.add(TnNote(t('tourBelowLine', {'names': below})));
    }
    return TnSection(title: t('tourPairsTitle'), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children));
  }
}

class _OutPanel extends StatefulWidget {
  const _OutPanel({required this.c});
  final TnController c;
  @override
  State<_OutPanel> createState() => _OutPanelState();
}

class _OutPanelState extends State<_OutPanel> {
  late final TextEditingController _ctl = TextEditingController(text: widget.c.out?.note ?? '');
  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c, o = c.out!;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(t('tourOutWhy'), style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      Wrap(spacing: 8, runSpacing: 6, children: [for (final w in tourWhy) TnChip(t('tourWhy_$w'), on: o.why == w, onTap: () => c.outWhy(w))]),
      const SizedBox(height: 8),
      TextField(
        controller: _ctl,
        maxLength: 60,
        onChanged: (v) => o.note = v.length > 60 ? v.substring(0, 60) : v,
        decoration: InputDecoration(hintText: t('tourOutNote'), isDense: true, counterText: ''),
      ),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: TnBtn(t('tourOutSave'), danger: true, onTap: c.saveOut)),
        const SizedBox(width: 8),
        Expanded(child: TnBtn(t('cancel'), onTap: c.outCancel)),
      ]),
    ]);
  }
}

/// Round-robin table of the three pairs (top 6)
class TnPairTable extends StatelessWidget {
  const TnPairTable({super.key, required this.c, required this.pairs});
  final TnController c;
  final List<J> pairs;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final pt = tourPairTable(c.T!);
    final rows = <TableRow>[
      TableRow(children: [_cell('#', head: true), _cell(t('tourColPair'), head: true, left: true), _cell(t('tourColW'), head: true), _cell(t('tourColL'), head: true), _cell('+/−', head: true)]),
      for (var i = 0; i < pt.length; i++)
        TableRow(decoration: BoxDecoration(color: i == 0 && (pt[i]['w'] as int) + (pt[i]['l'] as int) > 0 ? k.accent.withValues(alpha: 0.1) : null), children: [
          _cell('${i + 1}', color: k.textMuted),
          Padding(padding: const EdgeInsets.all(6), child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [Text(c.pairPlain((pairs[pt[i]['i'] as int]['m'] as List).cast<int>())), outTag(c, pt[i]['i'] as int)])),
          _cell('${pt[i]['w']}'),
          _cell('${pt[i]['l']}'),
          _cell(_signed(pt[i]['d'] as int)),
        ]),
    ];
    return Table(columnWidths: const {0: FixedColumnWidth(32), 1: FlexColumnWidth(), 2: FixedColumnWidth(36), 3: FixedColumnWidth(36), 4: FixedColumnWidth(48)}, children: rows);
  }
}

// ------------------------------------------------------------------ fairness (partners and rest)

class TnMeetCard extends StatelessWidget {
  const TnMeetCard({super.key, required this.c});
  final TnController c;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final t0 = c.T!, m = tourMeet(t0), n = _n(t0['n']), av = n > 10 ? 16.0 : 22.0;
    final pc = m['pc'] as Map<String, int>, oc = m['oc'] as Map<String, int>;
    String key(int a, int b) => a < b ? '$a-$b' : '$b-$a';
    Widget a(int i) => Padding(padding: const EdgeInsets.all(2), child: TnAvatar(uid: tourUid(t0, i), name: c.plain(i), url: c.users[tourUid(t0, i)]?.avatarUrl, size: av));
    final rows = <TableRow>[
      TableRow(children: [const SizedBox(), for (var j = 0; j < n; j++) Center(child: a(j))]),
      for (var i = 0; i < n; i++)
        TableRow(children: [
          Center(child: a(i)),
          for (var j = 0; j < n; j++)
            if (i == j)
              Center(child: Text('·', style: TextStyle(color: k.textDim)))
            else
              () {
                final q = key(i, j), p = pc[q] ?? 0, o = oc[q] ?? 0;
                if (p == 0 && o == 0) return Center(child: Text('–', style: TextStyle(color: k.orange)));
                return Center(
                  child: Text.rich(TextSpan(children: [
                    if (p > 0) TextSpan(text: 'P${p > 1 ? p : ''}', style: TextStyle(color: k.accent, fontWeight: FontWeight.w800)),
                    if (p > 0 && o > 0) const TextSpan(text: ' '),
                    if (o > 0) TextSpan(text: 'v${o > 1 ? o : ''}', style: TextStyle(color: k.textMuted)),
                  ]), style: const TextStyle(fontSize: 11)),
                );
              }(),
        ]),
    ];
    return TnSection(
      title: t('tourMeetTitle'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TnNote(t('tourMeetHint', {'a': m['cover'], 'b': m['total'], 'c': m['partners']})),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(defaultColumnWidth: FixedColumnWidth(av + 22), defaultVerticalAlignment: TableCellVerticalAlignment.middle, children: rows),
        ),
      ]),
    );
  }
}

class TnRestCard extends StatelessWidget {
  const TnRestCard({super.key, required this.c});
  final TnController c;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final t0 = c.T!, games = tourGames(t0), g = games.length, n = _n(t0['n']), r = tourRuns(games, n);
    return TnSection(
      title: t('tourRestTitle'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TnNote(t('tourRestHint', {'p': g * 4 / n, 'r': g - g * 4 / n, 'mr': r.rest, 'mp': r.play})),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Column(children: [
            for (var p = 0; p < n; p++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  SizedBox(width: 130, child: TnWho(c: c, uid: tourUid(t0, p))),
                  for (final gm in games)
                    Container(
                      width: 12,
                      height: 12,
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      decoration: BoxDecoration(
                        color: [...(gm['a'] as List), ...(gm['b'] as List)].contains(p) ? k.accent : Colors.transparent,
                        border: Border.all(color: k.border),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  const SizedBox(width: 8),
                  () {
                    final pl = games.where((x) => [...(x['a'] as List), ...(x['b'] as List)].contains(p)).length;
                    return Text(t('tourPlayRest', {'p': pl, 'r': g - pl}), style: TextStyle(color: k.textMuted, fontSize: 11));
                  }(),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ bracket

class _PbRow extends StatelessWidget {
  const _PbRow({required this.c, required this.g, required this.side, required this.right, required this.win, required this.lose});
  final TnController c;
  final J g;
  final String side;
  final Widget right;
  final bool win;
  final bool lose;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final pi = _n((side == 'a' ? g['pa'] : g['pb']) ?? -1);
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: win ? k.stSettled.withValues(alpha: 0.14) : k.chipBg.withValues(alpha: lose ? 0.4 : 1), borderRadius: BorderRadius.circular(Gs.rMd)),
      child: Row(children: [
        Expanded(child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [TnSide(c: c, g: g, side: side), outTag(c, pi)])),
        right,
      ]),
    );
  }
}

class TnSemiBox extends StatelessWidget {
  const TnSemiBox({super.key, required this.c, required this.g, required this.cur});
  final TnController c;
  final J g;
  final bool cur;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final d = tourDone(g), v = g['v'] == true;
    final aw = d && !v && (g['sa'] as num) > (g['sb'] as num), bw = d && !v && (g['sb'] as num) > (g['sa'] as num);
    Widget score(String side) => Text(d ? _show(g, side) : '–', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800));
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: cur ? k.primary : k.border, width: cur ? 2 : 1)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(c.labText(g['lab']), style: TextStyle(color: k.textSecondary, fontSize: 12, fontWeight: FontWeight.w700)),
          Text(d ? (v ? t('tourOutVoid') : (g['wo'] == true ? t('tourWO') : t('tourFinalScore'))) : (cur ? t('tourUpNext') : t('tourWaiting')), style: TextStyle(color: k.textMuted, fontSize: 12)),
        ]),
        _PbRow(c: c, g: g, side: 'a', right: score('a'), win: aw, lose: bw),
        _PbRow(c: c, g: g, side: 'b', right: score('b'), win: bw, lose: aw),
      ]),
    );
  }
}

List<J> _ser(J t, String key) => [for (final g in (t['po'] as List).cast<J>()) if (g[key] == true) g];

class TnFormatChip extends StatelessWidget {
  const TnFormatChip({super.key, required this.c, required this.keyName});
  final TnController c;
  final String keyName;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final f = tourSerFmt(c.T!, keyName);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        button: true,
        label: t('tourFmtChipAria', {'s': c.serName(keyName), 'f': t('tourFmtName$f')}),
        child: InkWell(
          borderRadius: BorderRadius.circular(Gs.rPill),
          onTap: () => c.requestFormat?.call(keyName),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: k.chipBg, borderRadius: BorderRadius.circular(Gs.rPill), border: Border.all(color: k.border)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(t('tourFmtLabel'), style: TextStyle(color: k.textMuted, fontSize: 12)),
              const SizedBox(width: 6),
              Text(t('tourFmtShort$f'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              const Icon(Icons.arrow_drop_down, size: 18),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A series box: key "fin" = the final, "th" = 3rd place. Format 1 / 2 / 3 matches.
class TnSeriesBox extends StatelessWidget {
  const TnSeriesBox({super.key, required this.c, required this.keyName, required this.cur});
  final TnController c;
  final String keyName;
  final bool cur;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final t0 = c.T!, f = _ser(t0, keyName), isF = keyName == 'fin', fmt = tourSerFmt(t0, keyName);
    final chip = c.canRun && tourCanFormat(t0, keyName) ? TnFormatChip(c: c, keyName: keyName) : const SizedBox.shrink();
    final ttl = t('${isF ? 'tourFinalBo' : 'tourThirdBo'}$fmt');
    Widget wrap(List<Widget> ch) => Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: k.surface,
            borderRadius: BorderRadius.circular(Gs.rMd),
            border: Border.all(color: cur ? k.primary : (isF ? const Color(0xFFF6C431) : k.border), width: cur || isF ? 2 : 1),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: ch),
        );
    if (f.isEmpty) {
      return wrap([Text(ttl, style: TextStyle(color: k.textSecondary, fontSize: 12, fontWeight: FontWeight.w700)), const SizedBox(height: 6), Text(t(isF ? 'tourFinalTbd' : 'tourThirdTbd')), chip]);
    }
    final w = keyName == 'fin' ? tourFinalWins(t0) : tourThirdWins(t0);
    final dec = keyName == 'fin' ? tourFinalDecided(t0) : tourThirdDecided(t0);
    final first = f[0], vd = first['v'] == true;
    final wn = dec && !vd ? tourSerWinner(t0, keyName) : '';
    final kk = f.where((g) => !tourDone(g)).isNotEmpty ? f.firstWhere((g) => !tourDone(g)) : f.last;
    Widget pips(int n) => Row(mainAxisSize: MainAxisSize.min, children: [
          _Pip(n >= 1),
          if (fmt != 1) _Pip(n >= 2),
        ]);
    Widget row(String side, int wins, bool win, int pi) => _PbRow(
          c: c,
          g: kk,
          side: side,
          right: Row(mainAxisSize: MainAxisSize.min, children: [if (win && isF) const Icon(Icons.emoji_events, color: Color(0xFFF6C431), size: 18), pips(wins)]),
          win: win,
          lose: dec && !vd && !win,
        );
    Widget pts = const SizedBox.shrink();
    if (fmt == 2 && !vd && w.wa == 1 && w.wb == 1) {
      final pp = tourSerPoints(t0, keyName), tie = pp.pa == pp.pb;
      pts = Padding(padding: const EdgeInsets.only(top: 6), child: Text('${t('tourSerPts', {'a': pp.pa, 'b': pp.pb})} ${t(tie ? 'tourSerPtsTie' : 'tourSerPtsWin')}', style: TextStyle(color: tie ? k.orange : k.textSecondary, fontSize: 12)));
    }
    return wrap([
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Flexible(child: Text(ttl, style: TextStyle(color: k.textSecondary, fontSize: 12, fontWeight: FontWeight.w700))),
        Text(dec && !vd ? t(isF ? 'tourChampion' : 'tourPlace3') : (vd ? t('tourOutVoid') : ''), style: TextStyle(color: k.accent, fontSize: 12, fontWeight: FontWeight.w800)),
      ]),
      row('a', w.wa, wn == 'a', _n(first['pa'] ?? -1)),
      row('b', w.wb, wn == 'b', _n(first['pb'] ?? -1)),
      pts,
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text('${[for (var i = 0; i < f.length; i++) 'G${i + 1} ${gameTxt(f[i])}'].join(' · ')} · ${t('tourFirstTo$fmt')}', style: TextStyle(color: k.textMuted, fontSize: 11)),
      ),
      chip,
    ]);
  }
}

class _Pip extends StatelessWidget {
  const _Pip(this.on);
  final bool on;
  @override
  Widget build(BuildContext context) => Container(
        width: 14,
        height: 14,
        margin: const EdgeInsets.only(left: 4),
        decoration: BoxDecoration(shape: BoxShape.circle, color: on ? AppTokens.of(context).accent : Colors.transparent, border: Border.all(color: AppTokens.of(context).accent)),
      );
}

class TnBracket extends StatelessWidget {
  const TnBracket({super.key, required this.c, required this.ng});
  final TnController c;
  final J? ng;
  @override
  Widget build(BuildContext context) {
    final t0 = c.T!, kind = tourKind(t0);
    if (kind == 'rr' || t0['drawn'] != true) return const SizedBox.shrink();
    bool curIn(List<J> l) => ng != null && l.any((g) => identical(g, ng));
    if (kind == 'final') return TnSection(title: t('tourFinalTitle'), child: TnSeriesBox(c: c, keyName: 'fin', cur: curIn(tourFinals(t0))));
    final po = (t0['po'] as List).cast<J>();
    if (po.length < 2) return const SizedBox.shrink();
    final f2 = tourFmt(t0) == 2;
    final third = po.length > 2 ? po[2] : null;
    final thirdBox = f2
        ? TnSeriesBox(c: c, keyName: 'th', cur: curIn(tourThirds(t0)))
        : (third != null ? TnSemiBox(c: c, g: third, cur: identical(third, ng)) : Text(t('tourThirdTbd')));
    return TnSection(
      title: t('tourBracketTitle'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TnSemiBox(c: c, g: po[0], cur: identical(po[0], ng)),
        TnSemiBox(c: c, g: po[1], cur: identical(po[1], ng)),
        TnSeriesBox(c: c, keyName: 'fin', cur: curIn(tourFinals(t0))),
        if (!f2) Text(t('tourThirdTitle'), style: const TextStyle(fontWeight: FontWeight.w700)),
        thirdBox,
      ]),
    );
  }
}

// ------------------------------------------------------------------ winner podium

/// Gold, silver, bronze: light, mid, dark (js HOF_METAL)
const List<List<Color>> hofMetal = [
  [Color(0xFFFFF0A8), Color(0xFFF6C431), Color(0xFFB97A0B)],
  [Color(0xFFF7F9FC), Color(0xFFC7CEDA), Color(0xFF8B94A6)],
  [Color(0xFFF6C394), Color(0xFFD08A47), Color(0xFF8F5322)],
];

class TnPodium extends StatelessWidget {
  const TnPodium({super.key, required this.c, this.onShare});
  final TnController c;
  final VoidCallback? onShare;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final t0 = c.T!, order = tourOrder(t0);
    if (order == null) return const SizedBox.shrink();
    final p = tourPairs(t0);
    Widget place(int pl, String lab) {
      if (pl >= order.length) return const SizedBox.shrink();
      final pair = order[pl] >= 0 && order[pl] < p.length ? p[order[pl]] : null;
      final m = pair == null ? <int>[] : (pair['m'] as List).cast<int>();
      final h = pl == 0 ? 170.0 : (pl == 1 ? 132.0 : 110.0), metal = hofMetal[pl];
      return Expanded(
        flex: pl == 0 ? 5 : 4,
        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
          if (pl == 0) const Icon(Icons.workspace_premium, color: Color(0xFFF6C431), size: 40),
          for (final i in m)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Column(children: [
                TnAvatar(uid: tourUid(t0, i), name: c.plain(i), url: c.users[tourUid(t0, i)]?.avatarUrl, size: pl == 0 ? 46 : 34),
                const SizedBox(height: 3),
                Text(c.plain(i), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(color: k.text, fontWeight: FontWeight.w800, fontSize: pl == 0 ? 14 : 12)),
              ]),
            ),
          if (m.isEmpty) const Text('—'),
          if (order[pl] >= 0) outTag(c, order[pl]),
          const SizedBox(height: 4),
          Container(
            height: h,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [metal[1], metal[2]]),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
              border: Border.all(color: Colors.white.withValues(alpha: 0.55), width: 2),
            ),
            alignment: Alignment.topCenter,
            padding: const EdgeInsets.only(top: 8),
            child: Column(children: [
              Container(height: 8, margin: const EdgeInsets.symmetric(horizontal: 6), decoration: BoxDecoration(color: metal[0], borderRadius: BorderRadius.circular(4))),
              const SizedBox(height: 6),
              Text('${pl + 1}', style: const TextStyle(color: Color(0x99502800), fontSize: 30, fontWeight: FontWeight.w900)),
              Text(lab, style: const TextStyle(color: Color(0xCC502800), fontSize: 12, fontWeight: FontWeight.w800)),
            ]),
          ),
        ]),
      );
    }

    final rec = c.winnerRecord();
    return TnSection(
      accent: true,
      title: t('tourWinnerTitle'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${t('tourTitle')} · ${c.session['date'] ?? ''}${c.groupName.isNotEmpty ? ' · ${c.groupName}' : ''}', style: TextStyle(color: k.textMuted, fontSize: 12)),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          place(1, t('tourPlace2')),
          place(0, t('tourPlace1')),
          place(2, t('tourPlace3')),
        ]),
        if (rec != null && (rec['finalScore'] as String).isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: k.border)),
            child: Column(children: [
              Text(t((rec['n'] as int) != 6 && (rec['n'] as int) != 7 ? 'hofFinalLine' : 'hofRoundRobin').toUpperCase(), style: TextStyle(color: k.textMuted, fontSize: 11, fontWeight: FontWeight.w700)),
              Text(rec['finalScore'] as String, style: TextStyle(color: k.text, fontSize: 38, fontWeight: FontWeight.w900)),
              if ((rec['finalGames'] as List).isNotEmpty)
                Wrap(spacing: 8, children: [
                  for (final g in (rec['finalGames'] as List))
                    Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: k.primary, borderRadius: BorderRadius.circular(Gs.rPill)), child: Text('$g', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
                ]),
            ]),
          ),
        ],
        if (onShare != null) ...[const SizedBox(height: 10), Align(alignment: Alignment.centerLeft, child: TnBtn(t('hofShareBtn'), icon: Icons.ios_share, onTap: onShare))],
      ]),
    );
  }
}

int _n(Object? x) => (x as num).toInt();
