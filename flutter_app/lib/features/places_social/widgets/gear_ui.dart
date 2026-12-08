import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import 'ps_ui.dart';
import '../_contracts.dart';
import '../logic/buddy_logic.dart';
import '../logic/market_logic.dart';
import '../logic/photo_logic.dart';
import '../providers.dart';
import '../strings.dart';
import 'court_ui.dart' show fmtMoney;

/// Gear on a profile (js profile.js gearCardHtml). [editable] = my own profile: add / edit / sold / remove from sale.
/// Exposed for P1's profile and user pages: `GearCard(uid: uid, editable: true)`.
class GearCard extends ConsumerWidget {
  const GearCard({super.key, required this.uid, this.editable = false});
  final String uid;
  final bool editable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = sortGear(ref.watch(gearOfUserProvider(uid)).value ?? const <GearDoc>[]);
    final shown = list.where((g) => !g.sold).toList();
    final selling = list.where((g) => g.forSale).length;
    final tk = AppTokens.of(context);
    final b = Theme.of(context).brightness;
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PsCardTitle(t(editable ? 'myGear' : 'gear'), icon: 'shuttle', trailing: editable && selling > 0 ? GsPill(t('sellingN', {'n': selling, 'max': maxListings}), tone: GsPillTone.teal) : null),
        if (shown.isEmpty) Padding(padding: const EdgeInsets.only(bottom: Gs.s3), child: Text(t(editable ? 'noGearYet' : 'noGear'), style: GsText.body.copyWith(color: tk.textMuted))),
        for (var i = 0; i < shown.length; i++)
          Builder(builder: (_) {
            final g = shown[i];
            return PsRow(
              last: i == shown.length - 1 && !(editable && canAddGear(list.length)),
              onTap: editable ? () => showGearForm(context, existing: g, mine: list) : null,
              child: Row(children: [
                GsImage(g.photo, size: 48, placeholder: g.kind == 'shoes' ? 'user' : g.kind == 'other' ? 'other' : 'shuttle'),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${g.name}${g.main ? '  ·  ${t('mainItem')}' : ''}', style: GsText.body.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: tk.text)),
                    const SizedBox(height: 2),
                    Text(
                      [
                        t('gearKind_${g.kind}'),
                        if (g.brand.isNotEmpty) g.brand,
                        if (g.weight.isNotEmpty) g.weight,
                        if (g.string.isNotEmpty) '${g.string}${g.tension.isNotEmpty ? ' ${g.tension} lbs' : ''}',
                        if (g.shoeSize.isNotEmpty) 'EU ${g.shoeSize}',
                      ].join(' · '),
                      style: GsText.small.copyWith(color: tk.textMuted),
                    ),
                    if (g.forSale)
                      Text('${t('forSale')}${g.salePrice != null ? ' ${fmtMoney(g.salePrice!, Currency.parse(g.saleCurrency).symbol)}' : ''} · ${t(g.saleScope == 'public' ? 'saleScope_public' : 'saleScope_groups')}', style: GsText.small.copyWith(fontWeight: FontWeight.w600, color: tk.accentText(b))),
                  ]),
                ),
                if (editable && g.forSale)
                  PopupMenuButton<String>(
                    icon: GsIcon('settings', size: 20, color: tk.textSecondary),
                    onSelected: (v) => v == 'sold' ? markGearSold(context, ref, g) : removeFromSale(context, ref, g),
                    itemBuilder: (_) => [PopupMenuItem(value: 'sold', child: Text(t('markSold'))), PopupMenuItem(value: 'off', child: Text(t('removeSale')))],
                  ),
              ]),
            );
          }),
        if (editable && canAddGear(list.length)) ...[const SizedBox(height: Gs.s2), PsDashedAdd('+ ${t('addGear')}', muted: true, onTap: () => showGearForm(context, mine: list))],
      ]),
    );
  }
}

/// Sold: the item leaves the market AND my gear list (deleted), with its photo
Future<void> markGearSold(BuildContext context, WidgetRef ref, GearDoc g) async {
  if (!await askSheet(context, t('markSoldQ'), danger: true, yes: t('confirm'))) return;
  if (!context.mounted) return;
  final repos = ref.read(reposProvider);
  final photos = ref.read(photoServiceProvider);
  await runWrite(context, () async {
    await repos.gear.remove(g.id);
    await photos.discard(garbageOnReplace(g.photo, null));
  }, ok: '${t('soldWord')} ✔');
}

Future<void> removeFromSale(BuildContext context, WidgetRef ref, GearDoc g) async {
  if (!await askSheet(context, t('confirmRemoveSale'), danger: true, yes: t('confirm'))) return;
  if (!context.mounted) return;
  final repos = ref.read(reposProvider);
  await runWrite(context, () => repos.gear.patch(g.id, {'forSale': false}), ok: '${t('removeSale')} ✔');
}

/// js showGearModal: add or edit. At most 10 gadgets (one photo each), at most 3 for sale.
Future<void> showGearForm(BuildContext context, {GearDoc? existing, required List<GearDoc> mine}) =>
    showSheet<void>(context, (c) => _GearForm(existing: existing, mine: mine));

class _GearForm extends ConsumerStatefulWidget {
  const _GearForm({this.existing, required this.mine});
  final GearDoc? existing;
  final List<GearDoc> mine;
  @override
  ConsumerState<_GearForm> createState() => _GearFormState();
}

class _GearFormState extends ConsumerState<_GearForm> {
  late String kind = widget.existing?.kind ?? 'racket';
  late final name = TextEditingController(text: widget.existing?.name ?? '');
  late bool main = widget.existing?.main ?? !widget.mine.any((x) => x.kind == 'racket' && x.main);
  late bool forSale = widget.existing?.forSale ?? false;
  late final price = TextEditingController(text: widget.existing?.salePrice == null ? '' : '${widget.existing!.salePrice!.round()}');
  late String scope = widget.existing?.saleScope == 'public' ? 'public' : 'groups';
  late String saleCity = (widget.existing?.raw['saleCity'] as String?) ?? ref.read(publicCityProvider).replaceFirst('all', 'Vientiane');
  late final brand = TextEditingController(text: widget.existing?.brand ?? '');
  late String weight = widget.existing?.weight ?? '';
  late final tension = TextEditingController(text: widget.existing?.tension ?? '');
  late final stringName = TextEditingController(text: widget.existing?.string ?? '');
  late final shoe = TextEditingController(text: widget.existing?.shoeSize ?? '');
  late final note = TextEditingController(text: widget.existing?.note ?? '');
  Uint8List? newPhoto;
  late String? photoRef = widget.existing?.photo;
  bool removed = false;
  bool saving = false;

  Future<void> _pick() async {
    final b = await pickPhoto();
    if (b != null) {
      setState(() {
        newPhoto = b;
        removed = false;
      });
    }
  }

  Future<void> _save() async {
    final g = widget.existing;
    final uid = ref.read(currentUidProvider) ?? '';
    final me = ref.read(myUserDocProvider);
    final grp = ref.read(currentGroupProvider);
    final nm = name.text.trim();
    if (nm.isEmpty) return showToast(context, t('name'));
    if (forSale && !canListMore(widget.mine, editingId: g?.id, wasForSale: g?.forSale ?? false)) return showToast(context, t('tooManyListings', {'max': maxListings}));
    final tn = int.tryParse(tension.text.trim());
    if (kind == 'racket' && tn != null && (tn < 18 || tn > 35)) return showToast(context, '${t('tension')} 18–35');
    if (g == null && !canAddGear(widget.mine.length)) return showToast(context, tx('fl_p6_photoFailed'));
    setState(() => saving = true);
    final repos = ref.read(reposProvider);
    final photos = ref.read(photoServiceProvider);
    final ok = await runWrite(context, () async {
      String? ref0 = removed ? null : photoRef;
      if (newPhoto != null) ref0 = await photos.put(uid, PhotoKind.gear, newPhoto!);
      final data = gearData(
        uid: uid, kind: kind, name: nm, main: main, brand: brand.text.trim(), note: note.text.trim(),
        weight: weight, string: stringName.text.trim(), tension: tn, shoeSize: int.tryParse(shoe.text.trim()),
        forSale: forSale, salePrice: parseMoney(price.text), saleScope: scope, saleCity: forSale ? saleCity : null,
        saleCurrency: (grp?.currency ?? Currency.lak).wire, sellerName: me?.name, photo: ref0,
        listedAt: (g?.raw['listedAt'] as num?)?.toInt(), nowMs: nowMs(), wasForSale: g?.forSale ?? false,
      );
      final id = g?.id ?? repos.gear.newId();
      final ops = <WriteOp>[SetOp('gear/$id', data)];
      // only one main racket and one main pair of shoes
      if (main) {
        for (final x in widget.mine) {
          if (x.id != id && x.kind == kind && x.main) ops.add(UpdateOp('gear/${x.id}', {'main': false}));
        }
      }
      await repos.writer.commitBatch(ops);
      if (g != null && (newPhoto != null || removed)) await photos.discard(garbageOnReplace(g.photo, ref0));
    }, ok: '${t('save')} ✔');
    if (!mounted) return;
    setState(() => saving = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.existing;
    final hasPhoto = newPhoto != null || (!removed && photoRef != null);
    final tk = AppTokens.of(context);
    return SizedBox(
      height: MediaQuery.of(context).size.height * .9,
      child: ListView(padding: const EdgeInsets.symmetric(horizontal: 18), children: [
        PsFormTitle(t(g != null ? 'editGear' : 'addGear')),
        GsSegmented<String>(options: {for (final k in ['racket', 'shoes', 'other']) k: t('gearKind_$k')}, value: kind, onChanged: (v) => setState(() => kind = v)),
        const SizedBox(height: Gs.groupGap),
        GsInput(label: '${t('name')} *', controller: name, inputFormatters: [LengthLimitingTextInputFormatter(40)]),
        Row(children: [
          if (newPhoto != null)
            ClipRRect(borderRadius: BorderRadius.circular(Gs.rInput), child: Image.memory(newPhoto!, width: 72, height: 72, fit: BoxFit.cover))
          else
            GsImage(removed ? null : photoRef, size: 72, placeholder: 'camera'),
          const SizedBox(width: 12),
          Expanded(child: GsButton(label: t(hasPhoto ? 'changePhoto' : 'addPhoto'), icon: 'camera', kind: GsButtonKind.secondary, onPressed: _pick)),
          if (hasPhoto)
            GsPressable(
              onTap: () => setState(() {
                newPhoto = null;
                removed = true;
              }),
              child: Padding(padding: const EdgeInsets.only(left: 10), child: Text(t('removePhoto'), style: GsText.btnSm.copyWith(color: tk.dangerText(Theme.of(context).brightness)))),
            ),
        ]),
        const SizedBox(height: Gs.s3),
        PsSwitchRow(title: t('mainItem'), subtitle: t('mainItemHint'), value: main, onChanged: (v) => setState(() => main = v)),
        PsSwitchRow(title: t('forSale'), subtitle: t('forSaleHint'), value: forSale, onChanged: (v) => setState(() => forSale = v)),
        const SizedBox(height: Gs.s2),
        if (forSale) ...[
          GsInput(label: '${t('salePrice')} (${(ref.watch(currentGroupProvider)?.currency ?? Currency.lak).symbol})', controller: price, keyboardType: TextInputType.number),
          GsSegmented<String>(options: {'groups': t('saleScope_groups'), 'public': t('saleScope_public')}, value: scope, onChanged: (v) => setState(() => scope = v)),
          PsHint(t('saleScopeHint')),
          const SizedBox(height: Gs.groupGap),
          PsSelect<String>(label: t('city'), value: saleCity, items: {for (final c in City.all) c: t(City.i18nKey(c))}, onChanged: (v) => setState(() => saleCity = v)),
        ],
        PsMore(
          title: t('moreDetails'),
          children: [
            GsInput(label: t('brand'), hint: 'Yonex, Li-Ning, Victor', controller: brand),
            if (kind == 'racket') ...[
              PsSelect<String>(label: t('racketWeight'), value: weight, items: {'': '—', for (final w in ['2U', '3U', '4U', '5U']) w: w}, onChanged: (v) => setState(() => weight = v)),
              GsInput(label: '${t('tension')} (lbs)', controller: tension, keyboardType: TextInputType.number),
              GsInput(label: t('stringName'), hint: 'BG80', controller: stringName),
            ] else if (kind == 'shoes')
              GsInput(label: '${t('shoeSize')} (EU)', controller: shoe, keyboardType: TextInputType.number),
            GsInput(label: t('note'), controller: note, inputFormatters: [LengthLimitingTextInputFormatter(100)]),
          ],
        ),
        const SizedBox(height: Gs.s2),
        GsButton(label: t('save'), loading: saving, onPressed: saving ? null : _save),
        if (g != null) ...[
          const SizedBox(height: Gs.s2),
          GsButton(
            label: t('delete'),
            kind: GsButtonKind.danger,
            onPressed: () async {
              if (!await askSheet(context, '${t('delete')}?', danger: true, yes: t('delete'))) return;
              if (!context.mounted) return;
              final repos = ref.read(reposProvider);
              final photos = ref.read(photoServiceProvider);
              final ok = await runWrite(context, () async {
                await repos.gear.remove(g.id);
                await photos.discard(garbageOnReplace(g.photo, null));
              });
              if (ok && context.mounted) Navigator.pop(context);
            },
          ),
        ],
        const SizedBox(height: 24),
      ]),
    );
  }
}

/// Story photos under a profile: up to 5, kept until removed (js profile.js storyCardHtml). Who sees them: users.vis.story.
/// Exposed for P1: `StoryCard(uid: uid, editable: isMe)`.
class StoryCard extends ConsumerWidget {
  const StoryCard({super.key, required this.uid, this.editable = false});
  final String uid;
  final bool editable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUidProvider) ?? '';
    final u = ref.watch(usersByIdProvider)[uid];
    if (u == null) return const SizedBox.shrink();
    final list = storyFromRaw(u.raw['story']).take(PhotoLimits.story).toList();
    final gid = ref.watch(currentGroupIdProvider);
    final inGroup = gid != null && (ref.watch(groupMembersProvider(gid)).value ?? const <MemberDoc>[]).any((m) => m.uid == uid && m.isActive);
    if (!editable && (list.isEmpty || !canSeeField(u, 'story', me: me, inMyGroup: inGroup))) return const SizedBox.shrink();
    final vis = (u.vis['story'] as String?) ?? visDefault['story']!;
    final tk = AppTokens.of(context);
    final addTile = editable && list.length < PhotoLimits.story;
    final cells = <Widget>[
      for (var i = 0; i < list.length; i++)
        ClipRRect(
          borderRadius: BorderRadius.circular(Gs.rInput),
          child: Container(
            decoration: BoxDecoration(color: tk.surface, border: Border.all(color: tk.border), borderRadius: BorderRadius.circular(Gs.rInput)),
            child: Stack(fit: StackFit.expand, children: [
              GestureDetector(onTap: () => _view(context, list[i].img), child: GsImage(list[i].img, width: 80, height: 100, radius: 0)),
              if (editable)
                Positioned(
                  right: 3,
                  top: 3,
                  child: GsPressable(
                    onTap: () => _remove(context, ref, u, list, i),
                    semanticLabel: t('delete'),
                    child: Container(width: 22, height: 22, alignment: Alignment.center, decoration: const BoxDecoration(color: Color(0x99000000), shape: BoxShape.circle), child: const GsIcon('close', size: 12, color: Colors.white)),
                  ),
                ),
            ]),
          ),
        ),
      if (addTile)
        GsPressable(
          onTap: () => _add(context, ref, u, list),
          child: CustomPaint(
            painter: _TileDash(tk.border),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              GsIcon('plus', size: 18, color: tk.textSecondary),
              const SizedBox(height: 2),
              Text(t('addPhoto'), textAlign: TextAlign.center, style: GsText.small.copyWith(color: tk.textSecondary)),
            ]),
          ),
        ),
    ];
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PsCardTitle('${t('storyTitle')}${editable ? '  ${list.length}/${PhotoLimits.story}' : ''}', icon: 'camera'),
        if (editable)
          Padding(
            padding: const EdgeInsets.only(bottom: Gs.s3),
            child: PsSelect<String>(
              pill: true,
              value: vis,
              items: {for (final x in ['everyone', 'groups', 'me']) x: t('vis_$x')},
              onChanged: (v) {
                final repos = ref.read(reposProvider);
                runWrite(context, () => repos.users.patch(uid, {'vis': {...visDefault, ...u.vis, 'story': v}}), ok: '${t('save')} ✔');
              },
            ),
          ),
        if (cells.isNotEmpty) GridView.count(crossAxisCount: 5, mainAxisSpacing: 6, crossAxisSpacing: 6, childAspectRatio: 3 / 4, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), padding: EdgeInsets.zero, children: cells),
        if (editable && list.isEmpty) PsHint(t('storyHint', {'n': PhotoLimits.story}), top: 8),
      ]),
    );
  }

  void _view(BuildContext context, String ref) => showDialog<void>(
        context: context,
        builder: (c) => Dialog(child: InteractiveViewer(child: GsImage(ref, width: 600, height: 600, fit: BoxFit.contain, radius: 0))),
      );

  Future<void> _add(BuildContext context, WidgetRef ref, UserDoc u, List<StoryItem> list) async {
    if (list.length >= PhotoLimits.story) return showToast(context, t('storyFull', {'n': PhotoLimits.story}));
    final bytes = await pickPhoto();
    if (bytes == null || !context.mounted) return;
    showToast(context, t('uploading'));
    final photos = ref.read(photoServiceProvider);
    final repos = ref.read(reposProvider);
    String? saved;
    try {
      final plan = await photos.planAddStory(u.id, list, bytes);
      saved = plan.list.last.img;
      await repos.users.patch(u.id, {'story': [for (final s in plan.list) s.toMap()]});
      if (context.mounted) showToast(context, '${t('save')} ✔');
    } catch (e) {
      if (saved != null) await photos.discard([saved]);
      if (context.mounted) showToast(context, e is PhotoLimitError ? t('storyFull', {'n': PhotoLimits.story}) : e is FormatException ? tx('fl_p6_photoFailed') : errorText(e));
    }
  }

  Future<void> _remove(BuildContext context, WidgetRef ref, UserDoc u, List<StoryItem> list, int i) async {
    if (!await askSheet(context, '${t('delete')}?', danger: true, yes: t('delete'))) return;
    if (!context.mounted) return;
    final plan = planStoryRemove(list, i);
    final repos = ref.read(reposProvider);
    final photos = ref.read(photoServiceProvider);
    await runWrite(context, () async {
      await repos.users.patch(u.id, {'story': [for (final s in plan.list) s.toMap()]});
      await photos.discard(plan.garbage);
    });
  }
}

/// css `.story-add`: a dashed tile
class _TileDash extends CustomPainter {
  _TileDash(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(.5), const Radius.circular(Gs.rInput)));
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 6) {
        canvas.drawPath(m.extractPath(d, d + 3.5), p);
      }
    }
  }

  @override
  bool shouldRepaint(_TileDash o) => o.color != color;
}
