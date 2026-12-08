/// Building blocks of the tournament screen: a port of the view functions of js/tournament.js (_tnGame, _tnStandCard,
/// _tnPairCard, _tnBracket, _tnWinner ...). Look = css `.tn-*` (v288); colours come from AppTokens, sizes from Gs, texts from t().
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

import '_contracts.dart';
import 'controller.dart';
import 'engine.dart';
import 'tn_style.dart';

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

/// Spaces [items] by [gap] (css flex `gap`)
List<Widget> tnGap(Iterable<Widget> items, double gap) => [
      for (final (i, w) in items.indexed) ...[if (i > 0) SizedBox(height: gap), w]
    ];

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
    return GsAvatar(name: name.isEmpty ? '?' : name, uid: uid, image: img, size: size);
  }
}

/// Photo AND name (the web PersonChip rule, css `.tn-who`)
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
      Flexible(child: Text(nm, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppTokens.of(context).text, fontWeight: bold ? FontWeight.w700 : FontWeight.w600, fontSize: 13))),
    ]);
  }
}

/// css `.tn-sec`: card, r16, 14 x 16 padding, small upper-case title, 8 between the parts
class TnSection extends StatelessWidget {
  const TnSection({super.key, this.title, required this.child, this.accent = false, this.flat = false, this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 14), this.margin = EdgeInsets.zero});
  final String? title;
  final Widget child;
  final bool accent;

  /// No card around it (inside a sheet, css `.tn-fairsheet .tn-sec`)
  final bool flat;
  final EdgeInsets padding;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    if (flat) {
      return Padding(
        padding: margin,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (title != null) ...[Text(tnCap(title!), style: tnCaption(context)), const SizedBox(height: 8)],
          child,
        ]),
      );
    }
    return GsCard(
      shadow: false,
      margin: margin,
      padding: padding,
      borderColor: accent ? k.accent.withValues(alpha: 0.5) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (title != null) ...[Text(tnCap(title!), style: tnCaption(context)), const SizedBox(height: 8)],
        child,
      ]),
    );
  }
}

/// css `.tn-sec p` (13, secondary) or, small, `.tn-note` (12, muted)
class TnNote extends StatelessWidget {
  const TnNote(this.text, {super.key, this.small = false});
  final String text;
  final bool small;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Text(text, style: TextStyle(color: small ? k.textMuted : k.textSecondary, fontSize: small ? 12 : 13));
  }
}

/// css `.tn-how`: the explanation block on a surface plate
class TnHow extends StatelessWidget {
  const TnHow(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rMd)),
      child: Text(text, style: TextStyle(color: k.textSecondary, fontSize: 13)),
    );
  }
}

/// The tournament buttons. `primary` + big (small: false) = gradient `.tn-btn.big`; `primary` + small = solid `.tn-b.pri`;
/// otherwise `.tn-b` (1.5px muted outline, card fill); `danger` = red outline `.tn-b.dng`. [icon] is a GsIcon name.
class TnBtn extends StatelessWidget {
  const TnBtn(this.label, {super.key, required this.onTap, this.primary = false, this.danger = false, this.icon, this.leading, this.small = true, this.solid = false, this.minHeight, this.compact = false});
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool danger;
  final String? icon;

  /// A custom picture instead of [icon] (the dice, the trophy tile)
  final Widget? leading;
  final bool small;

  /// primary as the solid `.tn-b.pri` at normal size (Save score), not the gradient bar
  final bool solid;

  /// Touch height (44 on the three game buttons, 40 in the playoff strip)
  final double? minHeight;

  /// Label on one line with an ellipsis (the three game buttons share one row)
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final big = primary && !small && !solid;
    final fg = primary ? Colors.white : (danger ? k.red : k.text);
    final deco = big
        ? BoxDecoration(gradient: GsGradients.brand(k), borderRadius: BorderRadius.circular(Gs.rMd))
        : BoxDecoration(
            color: primary ? k.primary : k.card,
            borderRadius: BorderRadius.circular(Gs.rMd),
            border: Border.all(color: primary ? k.primary : (danger ? k.red : k.textMuted), width: 1.5),
          );
    final style = TextStyle(color: fg, fontSize: big ? 15 : (small && !solid ? (compact ? 12.5 : 13) : 14), fontWeight: FontWeight.w700);
    final box = Container(
      constraints: BoxConstraints(minHeight: minHeight ?? 0),
      padding: big ? const EdgeInsets.all(14) : (compact ? const EdgeInsets.symmetric(horizontal: 8, vertical: 6) : (small ? const EdgeInsets.symmetric(horizontal: 12, vertical: 7) : const EdgeInsets.symmetric(horizontal: 14, vertical: 9))),
      decoration: deco,
      child: Row(mainAxisSize: big ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
        if (leading != null) ...[leading!, SizedBox(width: big ? 12 : 5)] else if (icon != null) ...[GsIcon(icon!, size: big ? 20 : 16, color: fg), SizedBox(width: big ? 8 : 5)],
        Flexible(child: Text(label, textAlign: TextAlign.center, maxLines: compact ? 1 : null, overflow: compact ? TextOverflow.ellipsis : null, style: style)),
      ]),
    );
    return Opacity(opacity: onTap == null ? 0.55 : 1, child: GsPressable(onTap: onTap, semanticLabel: label, child: box));
  }
}

/// css `.tn-chip`: round, 1.5px muted outline; on = primary (change-player sheet) or red (why a pair is out)
class TnChip extends StatelessWidget {
  const TnChip(this.label, {super.key, required this.on, required this.onTap, this.leading, this.danger = false, this.minHeight});
  final String label;
  final bool on;
  final VoidCallback onTap;
  final Widget? leading;
  final bool danger;
  final double? minHeight;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final fill = danger ? k.red : k.primary;
    return Semantics(
      button: true,
      selected: on,
      child: GsPressable(
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: minHeight ?? 0),
          padding: EdgeInsets.fromLTRB(leading != null ? 4 : 12, leading != null ? 4 : 6, 12, leading != null ? 4 : 6),
          decoration: BoxDecoration(color: on ? fill : k.card, borderRadius: BorderRadius.circular(Gs.rPill), border: Border.all(color: on ? fill : k.textMuted, width: 1.5)),
          child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            if (leading != null) ...[leading!, const SizedBox(width: 6)],
            Text(label, style: TextStyle(color: on ? Colors.white : k.text, fontSize: 13, fontWeight: FontWeight.w700)),
          ]),
        ),
      ),
    );
  }
}

/// Small coloured pill beside a name: stand-in ("for Nith", gold), out (red), best pick (green) (css `.tn-si`, `.tn-outtag`, `.tn-pick-t`)
class TnTag extends StatelessWidget {
  const TnTag(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final col = color ?? TnColors.warn;
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      decoration: BoxDecoration(color: col.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(Gs.rPill)),
      child: Text(text, style: TextStyle(color: col, fontSize: 11, fontWeight: FontWeight.w800)),
    );
  }
}

// ------------------------------------------------------------------ sides of a game

/// One side of a game as it is played: a stand-in shows a gold tag "for Nith"
class TnSide extends StatelessWidget {
  const TnSide({super.key, required this.c, required this.g, required this.side, this.size = 22, this.column = false});
  final TnController c;
  final J g;
  final String side;
  final double size;

  /// Names one under the other (the bracket boxes) instead of side by side
  final bool column;
  @override
  Widget build(BuildContext context) {
    final on = tourOn(g);
    final arr = side == 'a' ? on.a : on.b;
    if (arr.isEmpty) return const Text('—');
    final t0 = c.T!;
    final who = [
      for (final i in arr)
        Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: TnWho(c: c, uid: tourUid(t0, i, g), size: size)),
          if (tourSubOf(g, i) != null) TnTag(t('tourSubTag', {'name': c.plain(tourSubOf(g, i)!['from'] as int, g)})),
        ]),
    ];
    if (column) return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: tnGap(who, 3));
    return Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: who);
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
  return x.isEmpty ? const SizedBox.shrink() : TnTag(x, color: TnColors.red);
}

String hurtName(TnController c, int i) {
  final h = tourHurtOf(c.T!, i);
  return c.plain(i) + (h == null ? '' : ' (${t('tourWhy_${h['why']}')}${('${h['note'] ?? ''}').isNotEmpty ? ', ${h['note']}' : ''})');
}

Widget hurtTag(TnController c, int i) {
  final h = tourHurtOf(c.T!, i);
  return h == null ? const SizedBox.shrink() : TnTag(t('tourOutTag', {'why': t('tourWhy_${h['why']}')}), color: TnColors.red);
}

// ------------------------------------------------------------------ one game

/// The score box of a side: green tint, the winner's number green and bold (css `.tn-pts` look in the v288 reference)
class _ScoreChip extends StatelessWidget {
  const _ScoreChip(this.text, {required this.win});
  final String text;
  final bool win;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final txt = Theme.of(context).brightness == Brightness.dark ? k.accent : k.accentText(Brightness.light);
    return Container(
      constraints: const BoxConstraints(minWidth: 37),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: k.accent.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(10)),
      child: Text(text, style: TextStyle(color: win ? txt : k.textMuted, fontSize: 18, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()])),
    );
  }
}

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
      lines.add(TnNote('${t('tourResting')} ${rest.isEmpty ? '—' : rest.join(', ')}${outs.isNotEmpty ? ' · ${t('tourRestOut', {'names': outs.join(', ')})}' : ''}', small: true));
    } else if (subs.isNotEmpty) {
      lines.add(TnNote(
        t('tourRestOut', {
          'names': subs.map((x) => tourHurtOf(t0, x['from'] as int) != null ? hurtName(c, x['from'] as int) : '${c.plain(x['from'] as int, g)} (${t('tourWhy_${x['why']}')})').join(', ')
        }),
        small: true,
      ));
    }
    if (wo && g['woHurt'] != null) lines.add(TnNote(t('tourSubWoLine', {'name': c.plain(g['woHurt'] as int, g)}), small: true));
    if (!d) {
      for (final x in subs) {
        final run = tourRowRun(t0, g, x['to'] as int);
        if (run >= 3) lines.add(Text(t('tourSubRow', {'name': c.plain(x['to'] as int, g), 'k': run}), style: const TextStyle(color: TnColors.warn, fontSize: 12, fontWeight: FontWeight.w700)));
      }
      if ((cur || open) && tourAnyOrder(t0, g) && tourAnyOrderCount(t0) >= 2) lines.add(TnNote(t('tourAnyOrder'), small: true));
    }

    // css `.tn-tm`: names left, score chip right; the loser's names fade to .6
    Widget team(String side, bool win, bool lose, int p) => Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(child: Opacity(opacity: lose ? 0.6 : 1, child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [TnSide(c: c, g: g, side: side), outTag(c, p)]))),
          const SizedBox(width: 8),
          _ScoreChip(d ? _show(g, side) : '–', win: win),
        ]);

    final statusText = d
        ? (v ? t('tourOutVoid') : (wo ? t('tourWO') : t('tourFinalScore')))
        : (cur ? t('tourUpNext') : (open ? t('tourReady') : t('tourWaiting')));

    Widget? actions;
    if (org && !wo && !v) {
      if (editing) {
        actions = _Editor(c: c, g: g);
      } else if (d) {
        final key = g['th'] == true ? 'th' : (g['fin'] == true ? 'fin' : '');
        final ser = key.isEmpty ? <J>[] : [for (final x in (t0['po'] as List).cast<J>()) if (x[key] == true) x];
        final rmOk = key.isNotEmpty && ser.indexWhere((x) => identical(x, g)) == 1;
        actions = Wrap(spacing: 8, runSpacing: 8, children: [
          TnBtn(t('tourCorrect'), onTap: () => c.openEdit(gi)),
          if (rmOk) TnBtn(t('tourRmGame'), danger: true, onTap: () => c.askRemove(gi)),
        ]);
      } else if (cur || open) {
        // css `.tn-gbtns .tn-gi { display: none }` up to 440px: the three labels fit in one row without their icons; the swap arrow stays
        final wide = MediaQuery.sizeOf(context).width > 440;
        actions = Row(children: [
          Expanded(child: TnBtn(t('lsTitle'), primary: true, icon: wide ? 'scoreboard' : null, minHeight: 44, compact: true, onTap: () => c.startLive(gi))),
          const SizedBox(width: 6),
          Expanded(child: TnBtn(t('addScore'), icon: wide ? 'pen' : null, minHeight: 44, compact: true, onTap: () => c.openEdit(gi))),
          const SizedBox(width: 6),
          Expanded(child: TnBtn(t('tourSubBtn'), leading: TnSwapIcon(color: k.text), minHeight: 44, compact: true, onTap: () => c.requestSub?.call(gi))),
        ]);
      }
    }

    final dashed = open || wo || v;
    final line = cur || open ? TnColors.curLine : k.border;
    final inner = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: tnGap([
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Flexible(child: Text(label ?? t('tourGame', {'k': idx}), style: TextStyle(color: k.textMuted, fontSize: 12, fontWeight: FontWeight.w700))),
          const SizedBox(width: 8),
          Text(statusText, style: TextStyle(color: k.textMuted, fontSize: 12, fontWeight: !d && !cur && !open ? FontWeight.w600 : FontWeight.w700)),
        ]),
        team('a', aw, bw, _n(g['pa'] ?? -1)),
        team('b', bw, aw, _n(g['pb'] ?? -1)),
        ...lines,
        ?actions,
      ], 6)),
    );
    final deco = BoxDecoration(color: cur ? TnColors.cur : null, borderRadius: BorderRadius.circular(Gs.rMenu), border: dashed ? null : Border.all(color: line, width: Gs.bw));
    return Opacity(
      opacity: v ? 0.7 : ((!d && !cur && !open) ? 0.78 : 1),
      child: dashed ? TnDashedBox(color: line, radius: Gs.rMenu, fill: cur ? TnColors.cur : null, child: inner) : DecoratedBox(decoration: deco, child: inner),
    );
  }
}

class _StpBtn extends StatelessWidget {
  const _StpBtn({required this.icon, required this.label, required this.onTap});
  final String icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Tooltip(
      message: label,
      child: GsPressable(
        onTap: onTap,
        semanticLabel: label,
        child: Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(Gs.rInput), border: Border.all(color: k.textMuted, width: 1.5)),
          child: GsIcon(icon, size: 20, color: k.text),
        ),
      ),
    );
  }
}

/// css `.tn-editor`: dashed rule, two rows with a minus / number / plus, Save and Cancel
class _Editor extends StatelessWidget {
  const _Editor({required this.c, required this.g});
  final TnController c;
  final J g;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final e = c.edit!;
    Widget stepper(String side, int sc) => Row(children: [
          Expanded(child: TnSide(c: c, g: g, side: side)),
          _StpBtn(icon: 'minus', label: t('tourMinus'), onTap: () => c.adjust(side, -1)),
          const SizedBox(width: 6),
          SizedBox(width: 30, child: Text('$sc', textAlign: TextAlign.center, style: TextStyle(color: k.text, fontSize: 20, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()]))),
          const SizedBox(width: 6),
          _StpBtn(icon: 'plus', label: t('tourPlus'), onTap: () => c.adjust(side, 1)),
        ]);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(height: 1, child: TnDashedBox(color: k.border, width: 1, dash: 4, gap: 3)),
        const SizedBox(height: 10),
        ...tnGap([
          stepper('a', e.sa),
          stepper('b', e.sb),
          if (e.err.isNotEmpty) Text(e.err, style: TextStyle(color: k.red, fontSize: 13, fontWeight: FontWeight.w700)),
          Wrap(spacing: 8, runSpacing: 8, children: [
            TnBtn(t('tourSave'), primary: true, small: false, solid: true, onTap: c.saveScore),
            TnBtn(t('cancel'), small: false, onTap: c.cancelEdit),
          ]),
        ], 8),
      ]),
    );
  }
}

// ------------------------------------------------------------------ tables

/// css `.tn-tab` cell: heads 11 / upper case / muted, body 13 / 600
Widget _cell(BuildContext context, String s, {bool head = false, bool left = false, Color? color}) {
  final k = AppTokens.of(context);
  return Padding(
    padding: EdgeInsets.symmetric(horizontal: 6, vertical: head ? 4 : 7),
    child: Text(
      head ? tnCap(s) : s,
      textAlign: left ? TextAlign.left : TextAlign.right,
      style: head
          ? TextStyle(color: k.textMuted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.55)
          : TextStyle(color: color ?? k.text, fontSize: 13, fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()]),
    ),
  );
}

TableBorder _rules(BuildContext context) => TableBorder(horizontalInside: BorderSide(color: AppTokens.of(context).border, width: Gs.bw));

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
        _cell(context, '#', head: true, left: true),
        _cell(context, t('tourPlayer'), head: true, left: true),
        _cell(context, t('tourColP'), head: true),
        _cell(context, t('tourColW'), head: true),
        _cell(context, t('tourColL'), head: true),
        _cell(context, '+/−', head: true),
      ]),
    ];
    for (var i = 0; i < r.length; i++) {
      final s = r[i], d = (s['pf'] as int) - (s['pa'] as int), id = s['id'] as int;
      final top = f2 ? (ph >= 1 && q < r.length ? i < q : ph >= 1) : (ph >= 1 && (i < 2 || i >= r.length - 2));
      final below = f2 && ph >= 1 && q < r.length && i >= q;
      final k2 = tourPlayedSubs(t0, id);
      final tc = below ? k.textMuted : null;
      rows.add(TableRow(
        decoration: BoxDecoration(
          color: top ? k.accent.withValues(alpha: 0.12) : null,
          border: f2 && ph >= 1 && q < r.length && i == q - 1 ? Border(bottom: BorderSide(color: k.primary, width: 2)) : null,
        ),
        children: [
          _cell(context, '${i + 1}', color: k.textMuted, left: true),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
            child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
              TnWho(c: c, uid: tourUid(t0, id)),
              hurtTag(c, id),
              if (k2 > 0) TnTag(t('tourSubPlus', {'k': k2})),
            ]),
          ),
          _cell(context, '${s['p']}', color: tc),
          _cell(context, '${s['w']}', color: tc),
          _cell(context, '${s['l']}', color: tc),
          _cell(context, _signed(d), color: tc),
        ],
      ));
    }
    return TnSection(
      title: t('tourStandTitle'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: MediaQuery.sizeOf(context).width - 66),
            child: Table(
              border: _rules(context),
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              columnWidths: const {0: FixedColumnWidth(34), 1: FlexColumnWidth(), 2: FixedColumnWidth(38), 3: FixedColumnWidth(38), 4: FixedColumnWidth(38), 5: FixedColumnWidth(52)},
              children: rows,
            ),
          ),
        ),
        const SizedBox(height: 8),
        TnNote(f2 ? t(q < r.length ? 'tourStandHintQ' : 'tourStandHintAll', {'q': q}) : t('tourStandHint'), small: true),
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
      final inner = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: tnGap([
          Row(children: [
            Text(tnCap(t('tourPairN', {'n': p['seed']})), style: TextStyle(color: k.accent, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.66)),
            const Spacer(),
            Text(t('tourPairRk', {'a': ranks[0], 'b': ranks[1], 'd': _signed(diff)}), style: TextStyle(color: k.textMuted, fontSize: 12)),
          ]),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: tnGap([
            for (final i in m) Row(mainAxisSize: MainAxisSize.min, children: [TnWho(c: c, uid: tourUid(t0, i)), hurtTag(c, i)]),
          ], 4)),
          if (out != null)
            Row(children: [outTag(c, kk), const Spacer(), if (live) TnBtn(t('tourOutBack'), onTap: () => c.askUndoOut(kk))])
          else if (live)
            (c.out != null && c.out!.p == kk) ? _OutPanel(c: c) : Align(alignment: Alignment.centerLeft, child: TnBtn(t('tourOutBtn'), onTap: () => c.outOpen(kk))),
        ], 6)),
      );
      children.add(Opacity(
        opacity: out != null ? 0.8 : 1,
        child: out != null
            ? TnDashedBox(color: k.border, radius: Gs.rMenu, child: inner)
            : DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(Gs.rMenu), border: Border.all(color: k.border, width: Gs.bw)), child: inner),
      ));
    }
    if (f2 && _n(t0['n']) > tourQ(t0)) {
      final below = tourStats(t0).skip(tourQ(t0)).map((x) => c.plain(x['id'] as int)).join(', ');
      children.add(TnNote(t('tourBelowLine', {'names': below}), small: true));
    }
    return TnSection(title: t('tourPairsTitle'), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: tnGap(children, 8)));
  }
}

/// css `.tn-outpanel`: dashed rule above, label, reasons, note, Save / Cancel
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
    final k = AppTokens.of(context);
    final c = widget.c, o = c.out!;
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(height: 1, child: TnDashedBox(color: k.border)),
        const SizedBox(height: 8),
        ...tnGap([
          Text(tnCap(t('tourOutWhy')), style: tnCaption(context, size: 11, weight: FontWeight.w800, spacing: 0.05)),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final w in tourWhy) TnChip(t('tourWhy_$w'), on: o.why == w, danger: true, onTap: () => c.outWhy(w))]),
          TextField(
            controller: _ctl,
            maxLength: 60,
            onChanged: (v) => o.note = v.length > 60 ? v.substring(0, 60) : v,
            decoration: InputDecoration(hintText: t('tourOutNote'), isDense: true, counterText: ''),
          ),
          Row(children: [
            Expanded(child: TnBtn(t('tourOutSave'), danger: true, small: false, onTap: c.saveOut)),
            const SizedBox(width: 8),
            Expanded(child: TnBtn(t('cancel'), small: false, onTap: c.outCancel)),
          ]),
        ], 8),
      ]),
    );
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
      TableRow(children: [_cell(context, '#', head: true, left: true), _cell(context, t('tourColPair'), head: true, left: true), _cell(context, t('tourColW'), head: true), _cell(context, t('tourColL'), head: true), _cell(context, '+/−', head: true)]),
      for (var i = 0; i < pt.length; i++)
        TableRow(decoration: BoxDecoration(color: i == 0 && (pt[i]['w'] as int) + (pt[i]['l'] as int) > 0 ? k.accent.withValues(alpha: 0.12) : null), children: [
          _cell(context, '${i + 1}', color: k.textMuted, left: true),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
            child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [Text(c.pairPlain((pairs[pt[i]['i'] as int]['m'] as List).cast<int>()), style: TextStyle(color: k.text, fontSize: 13, fontWeight: FontWeight.w600)), outTag(c, pt[i]['i'] as int)]),
          ),
          _cell(context, '${pt[i]['w']}'),
          _cell(context, '${pt[i]['l']}'),
          _cell(context, _signed(pt[i]['d'] as int)),
        ]),
    ];
    return Table(border: _rules(context), defaultVerticalAlignment: TableCellVerticalAlignment.middle, columnWidths: const {0: FixedColumnWidth(34), 1: FlexColumnWidth(), 2: FixedColumnWidth(38), 3: FixedColumnWidth(38), 4: FixedColumnWidth(52)}, children: rows);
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
        TableRow(decoration: BoxDecoration(border: Border(top: BorderSide(color: k.border, width: Gs.bw))), children: [
          Center(child: a(i)),
          for (var j = 0; j < n; j++)
            if (i == j)
              Center(child: Text('·', style: TextStyle(color: k.textMuted)))
            else
              () {
                final q = key(i, j), p = pc[q] ?? 0, o = oc[q] ?? 0;
                if (p == 0 && o == 0) return Center(child: Text('–', style: TextStyle(color: TnColors.warn, fontSize: 12, fontWeight: FontWeight.w600)));
                return Center(
                  child: Text.rich(TextSpan(children: [
                    if (p > 0) TextSpan(text: 'P${p > 1 ? p : ''}', style: TextStyle(color: k.accent, fontWeight: FontWeight.w800)),
                    if (p > 0 && o > 0) const TextSpan(text: ' '),
                    if (o > 0) TextSpan(text: 'v${o > 1 ? o : ''}', style: TextStyle(color: k.textMuted, fontWeight: FontWeight.w600)),
                  ]), style: const TextStyle(fontSize: 12)),
                );
              }(),
        ]),
    ];
    return TnSection(
      flat: true,
      title: t('tourMeetTitle'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: tnGap([
        TnNote(t('tourMeetHint', {'a': m['cover'], 'b': m['total'], 'c': m['partners']}), small: true),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(defaultColumnWidth: FixedColumnWidth(av + 22), defaultVerticalAlignment: TableCellVerticalAlignment.middle, children: rows),
        ),
      ], 8)),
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
      flat: true,
      title: t('tourRestTitle'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: tnGap([
        TnNote(t('tourRestHint', {'p': g * 4 / n, 'r': g - g * 4 / n, 'mr': r.rest, 'mp': r.play}), small: true),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Column(children: tnGap([
            for (var p = 0; p < n; p++)
              Row(children: [
                SizedBox(width: 104, child: TnWho(c: c, uid: tourUid(t0, p))),
                for (final gm in games)
                  Container(
                    width: 20,
                    height: 14,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(color: [...(gm['a'] as List), ...(gm['b'] as List)].contains(p) ? k.primaryLight : k.surface, borderRadius: BorderRadius.circular(5)),
                  ),
                const SizedBox(width: 8),
                () {
                  final pl = games.where((x) => [...(x['a'] as List), ...(x['b'] as List)].contains(p)).length;
                  return SizedBox(width: 64, child: Text(t('tourPlayRest', {'p': pl, 'r': g - pl}), textAlign: TextAlign.right, style: TextStyle(color: k.textMuted, fontSize: 11)));
                }(),
              ]),
          ], 5)),
        ),
      ], 8)),
    );
  }
}

// ------------------------------------------------------------------ bracket

/// css `.tn-pb`: a bracket box, r14; `fin` = 2px gold, `cur` = amber (the game that is up next)
class _Pb extends StatelessWidget {
  const _Pb({required this.children, this.cur = false, this.fin = false});
  final List<Widget> children;
  final bool cur;
  final bool fin;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final line = cur ? TnColors.curLine : (fin ? TnColors.gold : k.border);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: cur ? TnColors.cur : (fin ? TnColors.goldBg : k.card),
        borderRadius: BorderRadius.circular(Gs.rMenu),
        border: Border.all(color: line, width: fin || cur ? 2 : Gs.bw),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: tnGap(children, 6)),
    );
  }
}

/// css `.tn-pbt`
class _PbTitle extends StatelessWidget {
  const _PbTitle(this.left, [this.right = '', this.rightColor]);
  final String left;
  final String right;
  final Color? rightColor;
  @override
  Widget build(BuildContext context) {
    final s = tnCaption(context, size: 11, weight: FontWeight.w800);
    return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Flexible(child: Text(tnCap(left), style: s)),
      if (right.isNotEmpty) ...[const SizedBox(width: 6), Text(tnCap(right), style: s.copyWith(color: rightColor ?? s.color))],
    ]);
  }
}

/// css `.tn-pr`: one side of a bracket game: names one under the other, score or pips on the right
class _PbRow extends StatelessWidget {
  const _PbRow({required this.c, required this.g, required this.side, required this.right, required this.win, required this.lose, this.first = false});
  final TnController c;
  final J g;
  final String side;
  final Widget right;
  final bool win;
  final bool lose;
  final bool first;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final pi = _n((side == 'a' ? g['pa'] : g['pb']) ?? -1);
    return Opacity(
      opacity: lose ? 0.55 : 1,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: first ? null : BoxDecoration(border: Border(top: BorderSide(color: k.border, width: Gs.bw))),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: tnGap([TnSide(c: c, g: g, side: side, column: true), outTag(c, pi)], 3))),
          const SizedBox(width: 6),
          right,
        ]),
      ),
    );
  }
}

TextStyle _psStyle(AppTokens k, bool win) => TextStyle(color: win ? k.accent : k.textMuted, fontSize: 18, fontWeight: FontWeight.w900, fontFeatures: const [FontFeature.tabularFigures()]);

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
    Widget score(String side, bool win) => Text(d ? _show(g, side) : '–', style: _psStyle(k, win));
    return _Pb(cur: cur, children: [
      _PbTitle(c.labText(g['lab']), d ? (v ? t('tourOutVoid') : (g['wo'] == true ? t('tourWO') : t('tourFinalScore'))) : (cur ? t('tourUpNext') : t('tourWaiting'))),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _PbRow(c: c, g: g, side: 'a', right: score('a', aw), win: aw, lose: bw, first: true),
        _PbRow(c: c, g: g, side: 'b', right: score('b', bw), win: bw, lose: aw),
      ]),
    ]);
  }
}

List<J> _ser(J t, String key) => [for (final g in (t['po'] as List).cast<J>()) if (g[key] == true) g];

/// css `.tn-fmt`: "Format: Best of 3 v"
class TnFormatChip extends StatelessWidget {
  const TnFormatChip({super.key, required this.c, required this.keyName});
  final TnController c;
  final String keyName;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final f = tourSerFmt(c.T!, keyName);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Align(
      alignment: Alignment.centerLeft,
      child: Semantics(
        button: true,
        label: t('tourFmtChipAria', {'s': c.serName(keyName), 'f': t('tourFmtName$f')}),
        child: GsPressable(
          onTap: () => c.requestFormat?.call(keyName),
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rPill), border: Border.all(color: k.border, width: Gs.bw)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(t('tourFmtLabel'), style: TextStyle(color: k.textMuted, fontSize: 13)),
              const SizedBox(width: 6),
              Text(t('tourFmtShort$f'), style: TextStyle(color: dark ? k.accent : k.accentText(Brightness.light), fontSize: 13, fontWeight: FontWeight.w800)),
              const SizedBox(width: 2),
              Transform.rotate(angle: 1.5708, child: GsIcon('chevron', size: 14, color: k.textMuted)),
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
    final chip = c.canRun && tourCanFormat(t0, keyName) ? TnFormatChip(c: c, keyName: keyName) : null;
    final ttl = t('${isF ? 'tourFinalBo' : 'tourThirdBo'}$fmt');
    if (f.isEmpty) {
      return _Pb(cur: cur, fin: isF, children: [
        _PbTitle(ttl),
        Text(t(isF ? 'tourFinalTbd' : 'tourThirdTbd'), style: TextStyle(color: k.textMuted, fontSize: 13, fontStyle: FontStyle.italic)),
        ?chip,
      ]);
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
    Widget row(String side, int wins, bool win, int pi, {bool firstRow = false}) => _PbRow(
          c: c,
          g: kk,
          side: side,
          first: firstRow,
          right: Row(mainAxisSize: MainAxisSize.min, children: [if (win && isF) const TnCrown(width: 24), pips(wins)]),
          win: win,
          lose: dec && !vd && !win,
        );
    Widget? pts;
    if (fmt == 2 && !vd && w.wa == 1 && w.wb == 1) {
      final pp = tourSerPoints(t0, keyName), tie = pp.pa == pp.pb;
      pts = Text('${t('tourSerPts', {'a': pp.pa, 'b': pp.pb})} ${t(tie ? 'tourSerPtsTie' : 'tourSerPtsWin')}', style: TextStyle(color: tie ? TnColors.warn : k.textSecondary, fontSize: 12));
    }
    return _Pb(cur: cur, fin: isF, children: [
      _PbTitle(ttl, dec && !vd ? t(isF ? 'tourChampion' : 'tourPlace3') : (vd ? t('tourOutVoid') : ''), k.accent),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        row('a', w.wa, wn == 'a', _n(first['pa'] ?? -1), firstRow: true),
        row('b', w.wb, wn == 'b', _n(first['pb'] ?? -1)),
      ]),
      ?pts,
      Text('${[for (var i = 0; i < f.length; i++) 'G${i + 1} ${gameTxt(f[i])}'].join(' · ')} · ${t('tourFirstTo$fmt')}', style: TextStyle(color: k.textMuted, fontSize: 11)),
      ?chip,
    ]);
  }
}

/// css `.tn-pip`: 12px circle, 2px muted ring, filled when won
class _Pip extends StatelessWidget {
  const _Pip(this.on);
  final bool on;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Container(
      width: 12,
      height: 12,
      margin: const EdgeInsets.only(left: 4),
      decoration: BoxDecoration(shape: BoxShape.circle, color: on ? k.accent : Colors.transparent, border: Border.all(color: on ? k.accent : k.textMuted, width: 2)),
    );
  }
}

class TnBracket extends StatelessWidget {
  const TnBracket({super.key, required this.c, required this.ng});
  final TnController c;
  final J? ng;
  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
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
        : (third != null ? TnSemiBox(c: c, g: third, cur: identical(third, ng)) : Text(t('tourThirdTbd'), style: TextStyle(color: k.textMuted, fontSize: 13, fontStyle: FontStyle.italic)));
    return TnSection(
      title: t('tourBracketTitle'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: tnGap([
        TnSemiBox(c: c, g: po[0], cur: identical(po[0], ng)),
        TnSemiBox(c: c, g: po[1], cur: identical(po[1], ng)),
        TnSeriesBox(c: c, keyName: 'fin', cur: curIn(tourFinals(t0))),
        if (!f2) Padding(padding: const EdgeInsets.only(top: 4), child: Text(tnCap(t('tourThirdTitle')), style: tnCaption(context, size: 11, weight: FontWeight.w800))),
        thirdBox,
      ], 8)),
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

/// css `.tn-win` (v257): spotlight, rays and confetti, crown, gold / silver / bronze plinths levelled 2nd - 1st - 3rd, final score, share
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
    final ring = <List<BoxShadow>>[
      [const BoxShadow(color: Color(0xFFF6C431), spreadRadius: 3), const BoxShadow(color: Color(0x99F6C431), blurRadius: 14)],
      [const BoxShadow(color: Color(0xFFC7CEDA), spreadRadius: 2)],
      [const BoxShadow(color: Color(0xFFD08A47), spreadRadius: 2)],
    ];
    Widget place(int pl, String lab) {
      final pair = order[pl] >= 0 && order[pl] < p.length ? p[order[pl]] : null;
      final m = pair == null ? <int>[] : (pair['m'] as List).cast<int>();
      final h = pl == 0 ? 108.0 : (pl == 1 ? 80.0 : 60.0), metal = hofMetal[pl];
      return Expanded(
        flex: pl == 0 ? 13 : 10,
        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
          if (pl == 0) const Padding(padding: EdgeInsets.only(bottom: 2), child: TnCrown()),
          Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final i in m)
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 62),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Container(
                        margin: EdgeInsets.all(pl == 0 ? 3 : 2),
                        decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: ring[pl]),
                        child: TnAvatar(uid: tourUid(t0, i), name: c.plain(i), url: c.users[tourUid(t0, i)]?.avatarUrl, size: pl == 0 ? 46 : 34),
                      ),
                      const SizedBox(height: 4),
                      Text(c.plain(i), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(color: k.text, fontWeight: FontWeight.w700, fontSize: 11)),
                    ]),
                  ),
                ),
              ),
          ]),
          if (m.isEmpty) Text('—', style: TextStyle(color: k.textMuted)),
          if (order[pl] >= 0) outTag(c, order[pl]),
          const SizedBox(height: 6),
          Container(
            height: h,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [metal[1], metal[2]]),
              borderRadius: const BorderRadius.only(topLeft: Radius.circular(12), topRight: Radius.circular(12), bottomLeft: Radius.circular(3), bottomRight: Radius.circular(3)),
              border: Border.all(color: Colors.white.withValues(alpha: 0.55), width: 1.5),
              boxShadow: const [BoxShadow(color: Color(0x40000000), offset: Offset(0, 6), blurRadius: 14)],
            ),
            child: SizedBox.expand(
              child: Stack(alignment: Alignment.center, children: [
                // inset 0 10px 0 -4px rgba(255,255,255,.35): the bright lip along the top edge
                Positioned(top: 0, left: 4, right: 4, height: 6, child: DecoratedBox(decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.35), borderRadius: const BorderRadius.vertical(bottom: Radius.circular(6))))),
                Text(lab, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800, shadows: [Shadow(color: Color(0x80502800), offset: Offset(0, 2))])),
              ]),
            ),
          ),
        ]),
      );
    }

    final places = [
      if (order.length > 1) place(1, t('tourPlace2')),
      place(0, t('tourPlace1')),
      if (order.length > 2) place(2, t('tourPlace3')),
    ];
    final rec = c.winnerRecord();
    final grp = c.groupName;
    return ClipRRect(
      borderRadius: BorderRadius.circular(Gs.rLg),
      child: DecoratedBox(
        decoration: BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(Gs.rLg), border: Border.all(color: k.border, width: Gs.bw)),
        child: Stack(children: [
          const TnWinBackdrop(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: tnGap([
              Text(tnCap(t('tourWinnerTitle')), textAlign: TextAlign.center, style: TextStyle(color: TnColors.gold, fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 0.84)),
              Column(children: tnGap([
                Text('${t('tourTitle')} · ${tnFmtDate('${c.session['date'] ?? ''}')}', textAlign: TextAlign.center, style: TextStyle(color: k.textMuted, fontSize: 12)),
                if (grp.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                    decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rPill), border: Border.all(color: k.border, width: Gs.bw)),
                    child: Text(grp, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: k.text, fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
              ], 6)),
              Padding(padding: const EdgeInsets.only(top: 4), child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: places)),
              if (rec != null && (rec['finalScore'] as String).isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rLg), border: Border.all(color: k.border, width: Gs.bw)),
                  child: Column(children: tnGap([
                    Text(tnCap(t((rec['n'] as int) != 6 && (rec['n'] as int) != 7 ? 'hofFinalLine' : 'hofRoundRobin')), style: tnCaption(context, size: 11)),
                    Text(rec['finalScore'] as String, style: TextStyle(color: k.text, fontSize: 34, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()])),
                    if ((rec['finalGames'] as List).isNotEmpty)
                      Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                        for (final g in (rec['finalGames'] as List))
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(color: k.primary, borderRadius: BorderRadius.circular(Gs.rPill)),
                            child: Text('$g', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
                          ),
                      ]),
                  ], 6)),
                ),
              if (onShare != null) Center(child: Padding(padding: const EdgeInsets.only(top: 2), child: TnBtn(t('hofShareBtn'), icon: 'shareOut', small: false, onTap: onShare))),
            ], 8)),
          ),
        ]),
      ),
    );
  }
}

int _n(Object? x) => (x as num).toInt();
