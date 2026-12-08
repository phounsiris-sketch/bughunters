import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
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
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(t(editable ? 'myGear' : 'gear'), style: Theme.of(context).textTheme.titleMedium)),
          if (editable && selling > 0) GsChip(t('sellingN', {'n': selling, 'max': maxListings})),
        ]),
        if (shown.isEmpty) Text(t(editable ? 'noGearYet' : 'noGear'), style: Theme.of(context).textTheme.bodySmall),
        for (final g in shown)
          ListTile(
            contentPadding: EdgeInsets.zero,
            onTap: editable ? () => showGearForm(context, existing: g, mine: list) : null,
            leading: GsImage(g.photo, size: 48, placeholder: g.kind == 'shoes' ? Icons.directions_run : g.kind == 'other' ? Icons.work_outline : Icons.sports_tennis),
            title: Text('${g.name}${g.main ? '  ·  ${t('mainItem')}' : ''}'),
            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text([
                t('gearKind_${g.kind}'),
                if (g.brand.isNotEmpty) g.brand,
                if (g.weight.isNotEmpty) g.weight,
                if (g.string.isNotEmpty) '${g.string}${g.tension.isNotEmpty ? ' ${g.tension} lbs' : ''}',
                if (g.shoeSize.isNotEmpty) 'EU ${g.shoeSize}',
              ].join(' · ')),
              if (g.forSale)
                Text('${t('forSale')}${g.salePrice != null ? ' ${fmtMoney(g.salePrice!, Currency.parse(g.saleCurrency).symbol)}' : ''} · ${t(g.saleScope == 'public' ? 'saleScope_public' : 'saleScope_groups')}', style: TextStyle(color: AppTokens.of(context).accent)),
            ]),
            trailing: editable && g.forSale
                ? PopupMenuButton<String>(
                    onSelected: (v) => v == 'sold' ? markGearSold(context, ref, g) : removeFromSale(context, ref, g),
                    itemBuilder: (_) => [PopupMenuItem(value: 'sold', child: Text(t('markSold'))), PopupMenuItem(value: 'off', child: Text(t('removeSale')))],
                  )
                : null,
          ),
        if (editable && canAddGear(list.length)) OutlinedButton.icon(onPressed: () => showGearForm(context, mine: list), icon: const Icon(Icons.add), label: Text(t('addGear'))),
      ]),
    );
  }
}

/// Sold: the item leaves the market AND my gear list (deleted), with its photo
Future<void> markGearSold(BuildContext context, WidgetRef ref, GearDoc g) async {
  if (!await askYes(context, t('markSoldQ'), danger: true, yes: t('confirm'))) return;
  if (!context.mounted) return;
  final repos = ref.read(reposProvider);
  final photos = ref.read(photoServiceProvider);
  await runWrite(context, () async {
    await repos.gear.remove(g.id);
    await photos.discard(garbageOnReplace(g.photo, null));
  }, ok: '${t('soldWord')} ✔');
}

Future<void> removeFromSale(BuildContext context, WidgetRef ref, GearDoc g) async {
  if (!await askYes(context, t('confirmRemoveSale'), danger: true, yes: t('confirm'))) return;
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
    return SizedBox(
      height: MediaQuery.of(context).size.height * .9,
      child: ListView(padding: const EdgeInsets.symmetric(horizontal: 16), children: [
        Text(t(g != null ? 'editGear' : 'addGear'), style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: [for (final k in ['racket', 'shoes', 'other']) ButtonSegment(value: k, label: Text(t('gearKind_$k')))],
          selected: {kind},
          onSelectionChanged: (s) => setState(() => kind = s.first),
        ),
        TextField(controller: name, maxLength: 40, decoration: InputDecoration(labelText: '${t('name')} *')),
        Row(children: [
          if (newPhoto != null)
            ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(newPhoto!, width: 72, height: 72, fit: BoxFit.cover))
          else
            GsImage(removed ? null : photoRef, size: 72, placeholder: Icons.photo_camera_outlined),
          const SizedBox(width: 12),
          OutlinedButton.icon(onPressed: _pick, icon: const Icon(Icons.photo_camera_outlined, size: 16), label: Text(t(hasPhoto ? 'changePhoto' : 'addPhoto'))),
          if (hasPhoto) TextButton(onPressed: () => setState(() {
                newPhoto = null;
                removed = true;
              }), child: Text(t('removePhoto'), style: TextStyle(color: AppTokens.of(context).red))),
        ]),
        CheckboxListTile(contentPadding: EdgeInsets.zero, value: main, onChanged: (v) => setState(() => main = v ?? false), title: Text(t('mainItem')), subtitle: Text(t('mainItemHint'))),
        CheckboxListTile(contentPadding: EdgeInsets.zero, value: forSale, onChanged: (v) => setState(() => forSale = v ?? false), title: Text(t('forSale')), subtitle: Text(t('forSaleHint'))),
        if (forSale) ...[
          TextField(controller: price, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: '${t('salePrice')} (${(ref.watch(currentGroupProvider)?.currency ?? Currency.lak).symbol})')),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: [ButtonSegment(value: 'groups', label: Text(t('saleScope_groups'))), ButtonSegment(value: 'public', label: Text(t('saleScope_public')))],
            selected: {scope},
            onSelectionChanged: (s) => setState(() => scope = s.first),
          ),
          Text(t('saleScopeHint'), style: Theme.of(context).textTheme.bodySmall),
          DropdownButtonFormField<String>(
            initialValue: saleCity,
            decoration: InputDecoration(labelText: t('city')),
            items: [for (final c in City.all) DropdownMenuItem(value: c, child: Text(t(City.i18nKey(c))))],
            onChanged: (v) => setState(() => saleCity = v ?? saleCity),
          ),
        ],
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(t('moreDetails')),
          children: [
            TextField(controller: brand, decoration: InputDecoration(labelText: t('brand'), hintText: 'Yonex, Li-Ning, Victor')),
            if (kind == 'racket') ...[
              DropdownButtonFormField<String>(
                initialValue: weight,
                decoration: InputDecoration(labelText: t('racketWeight')),
                items: [const DropdownMenuItem(value: '', child: Text('—')), for (final w in ['2U', '3U', '4U', '5U']) DropdownMenuItem(value: w, child: Text(w))],
                onChanged: (v) => setState(() => weight = v ?? ''),
              ),
              TextField(controller: tension, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: '${t('tension')} (lbs)')),
              TextField(controller: stringName, decoration: InputDecoration(labelText: t('stringName'), hintText: 'BG80')),
            ] else if (kind == 'shoes')
              TextField(controller: shoe, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: '${t('shoeSize')} (EU)')),
            TextField(controller: note, maxLength: 100, decoration: InputDecoration(labelText: t('note'))),
          ],
        ),
        const SizedBox(height: 8),
        FilledButton(onPressed: saving ? null : _save, child: Text(t('save'))),
        if (g != null)
          TextButton(
            onPressed: () async {
              if (!await askYes(context, '${t('delete')}?', danger: true, yes: t('delete'))) return;
              if (!context.mounted) return;
              final repos = ref.read(reposProvider);
              final photos = ref.read(photoServiceProvider);
              final ok = await runWrite(context, () async {
                await repos.gear.remove(g.id);
                await photos.discard(garbageOnReplace(g.photo, null));
              });
              if (ok && context.mounted) Navigator.pop(context);
            },
            child: Text(t('delete'), style: TextStyle(color: AppTokens.of(context).red)),
          ),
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
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${t('storyTitle')}${editable ? '  ${list.length}/${PhotoLimits.story}' : ''}', style: Theme.of(context).textTheme.titleMedium)),
          if (editable)
            DropdownButton<String>(
              value: vis,
              underline: const SizedBox.shrink(),
              items: [for (final x in ['everyone', 'groups', 'me']) DropdownMenuItem(value: x, child: Text(t('vis_$x')))],
              onChanged: (v) {
                if (v == null) return;
                final repos = ref.read(reposProvider);
                runWrite(context, () => repos.users.patch(uid, {'vis': {...visDefault, ...u.vis, 'story': v}}), ok: '${t('save')} ✔');
              },
            ),
        ]),
        const SizedBox(height: 6),
        SizedBox(
          height: 96,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (var i = 0; i < list.length; i++)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Stack(children: [
                  GestureDetector(onTap: () => _view(context, list[i].img), child: GsImage(list[i].img, size: 96)),
                  if (editable)
                    Positioned(
                      right: 2,
                      top: 2,
                      child: InkWell(
                        onTap: () => _remove(context, ref, u, list, i),
                        child: const CircleAvatar(radius: 12, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 14, color: Colors.white)),
                      ),
                    ),
                ]),
              ),
            if (editable && list.length < PhotoLimits.story)
              InkWell(
                onTap: () => _add(context, ref, u, list),
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(border: Border.all(color: AppTokens.of(context).border), borderRadius: BorderRadius.circular(10)),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.add), Text(t('addPhoto'), style: const TextStyle(fontSize: 12))]),
                ),
              ),
          ]),
        ),
        if (editable && list.isEmpty) Text(t('storyHint', {'n': PhotoLimits.story}), style: Theme.of(context).textTheme.bodySmall),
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
    if (!await askYes(context, '${t('delete')}?', danger: true, yes: t('delete'))) return;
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
