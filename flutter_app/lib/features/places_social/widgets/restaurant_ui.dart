import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../_contracts.dart';
import '../logic/geo.dart';
import '../logic/photo_logic.dart';
import '../logic/restaurant_logic.dart';
import '../providers.dart';
import 'map_picker.dart';

/// "★ 4.5 (3)" or "no reviews yet" (js ratingHtml)
class RatingText extends ConsumerWidget {
  const RatingText(this.restaurantId, {super.key});
  final String restaurantId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = restaurantStats(ref.watch(reviewsProvider).value ?? const [], restaurantId);
    final style = Theme.of(context).textTheme.bodySmall;
    if (st.n == 0) return Text(t('restNoReviews'), style: style);
    return Text('${st.avg.toStringAsFixed(1)} ${starsText(st.avg)} (${st.n})', style: style);
  }
}

class RestThumb extends StatelessWidget {
  const RestThumb(this.r, {super.key, this.size = 44});
  final RestaurantDoc? r;
  final double size;
  @override
  Widget build(BuildContext context) => GsImage(r?.photo, size: size, radius: size / 2, placeholder: Icons.restaurant);
}

/// Exposed to P2 (session dinner field): a field that shows the chosen restaurant and opens the picker.
/// `RestaurantPicker(value: dinner.restaurantId, onChanged: (id, name) {...})`
class RestaurantPicker extends ConsumerWidget {
  const RestaurantPicker({super.key, this.value, required this.onChanged});

  /// restaurant id, null / empty = none
  final String? value;

  /// id and name; ('', '') when cleared
  final void Function(String id, String name) onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(restaurantsProvider).value ?? const <RestaurantDoc>[];
    RestaurantDoc? r;
    for (final x in list) {
      if (x.id == value) r = x;
    }
    if (value == null || value!.isEmpty) {
      return OutlinedButton.icon(
        onPressed: () => _choose(context),
        icon: const Icon(Icons.add),
        label: Text(t('chooseRestaurant')),
      );
    }
    return Row(children: [
      RestThumb(r, size: 40),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(r?.name ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
        if (r != null && r.location.isNotEmpty) Text(r.location, style: Theme.of(context).textTheme.bodySmall),
      ])),
      TextButton(onPressed: () => _choose(context), child: Text(t('change'))),
      IconButton(onPressed: () => onChanged('', ''), icon: const Icon(Icons.close), tooltip: t('removePin')),
    ]);
  }

  Future<void> _choose(BuildContext context) async {
    final picked = await showRestaurantPicker(context);
    if (picked != null) onChanged(picked.id, picked.name);
  }
}

/// js showRestaurantPicker: search the shared list, or add a new one. Returns the chosen restaurant.
Future<RestaurantDoc?> showRestaurantPicker(BuildContext context) =>
    showSheet<RestaurantDoc>(context, (c) => const _RestPickerSheet());

class _RestPickerSheet extends ConsumerStatefulWidget {
  const _RestPickerSheet();
  @override
  ConsumerState<_RestPickerSheet> createState() => _RestPickerSheetState();
}

class _RestPickerSheetState extends ConsumerState<_RestPickerSheet> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(restaurantsProvider).value ?? const <RestaurantDoc>[];
    final list = filterRestaurants(all, q);
    return SizedBox(
      height: MediaQuery.of(context).size.height * .75,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t('chooseRestaurant'), style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          TextField(onChanged: (v) => setState(() => q = v), decoration: InputDecoration(hintText: t('restSearch'), prefixIcon: const Icon(Icons.search))),
          Expanded(
            child: list.isEmpty
                ? EmptyBox(t(all.isNotEmpty ? 'restNoMatch' : 'restEmpty'), icon: Icons.restaurant)
                : ListView(children: [
                    for (final r in list)
                      ListTile(
                        leading: RestThumb(r),
                        title: Text(r.name),
                        subtitle: r.location.isEmpty ? null : Text(r.location),
                        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                          RatingText(r.id),
                          if (hasPin(r.lat, r.lng)) const Icon(Icons.place, size: 12),
                        ]),
                        onTap: () => Navigator.pop(context, r),
                      ),
                  ]),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.add),
            label: Text(t('restNew')),
            onPressed: () async {
              final saved = await showRestaurantForm(context, prefillName: q);
              if (saved != null && context.mounted) {
                // the new item reaches the live list a moment later: hand back a doc built from what was saved
                Navigator.pop(context, saved);
              }
            },
          ),
          const SizedBox(height: 12),
        ]),
      ),
    );
  }
}

/// js showRestaurantForm: new or edit, map pin, optional photo, duplicate check. Returns the saved restaurant.
Future<RestaurantDoc?> showRestaurantForm(BuildContext context, {RestaurantDoc? edit, String prefillName = '', LatLngPoint? pin, String prefillLoc = ''}) =>
    showSheet<RestaurantDoc>(context, (c) => _RestForm(edit: edit, prefillName: prefillName, pin: pin, prefillLoc: prefillLoc));

class _RestForm extends ConsumerStatefulWidget {
  const _RestForm({this.edit, this.prefillName = '', this.pin, this.prefillLoc = ''});
  final RestaurantDoc? edit;
  final String prefillName;
  final LatLngPoint? pin;
  final String prefillLoc;
  @override
  ConsumerState<_RestForm> createState() => _RestFormState();
}

class _RestFormState extends ConsumerState<_RestForm> {
  late final name = TextEditingController(text: widget.edit?.name ?? widget.prefillName);
  late final loc = TextEditingController(text: widget.edit?.location ?? widget.prefillLoc);
  LatLngPoint? pin;
  Uint8List? photo;
  RestaurantDoc? dup;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    pin = widget.pin ?? (e != null && hasPin(e.lat, e.lng) ? LatLngPoint(e.lat!, e.lng!) : null);
  }

  Future<void> _save() async {
    final repos = ref.read(reposProvider), uid = ref.read(currentUidProvider) ?? '';
    final existing = ref.read(restaurantsProvider).value ?? const <RestaurantDoc>[];
    final v = validateRestaurant(name: name.text, location: loc.text, lat: pin?.lat, lng: pin?.lng, existing: existing, excludeId: widget.edit?.id);
    setState(() => dup = v.dup);
    if (v.dup != null) return;
    if (v.error != null) {
      showToast(context, t(v.error!));
      return;
    }
    setState(() => saving = true);
    RestaurantDoc? saved;
    final ok = await runWrite(context, () async {
      String? ref0;
      if (photo != null) ref0 = await ref.read(photoServiceProvider).put(uid, PhotoKind.restaurant, photo!);
      final now = nowMs();
      if (widget.edit != null) {
        final old = widget.edit!;
        final data = editRestaurantData(old: old, name: name.text, location: loc.text, lat: pin?.lat, lng: pin?.lng, uid: uid, nowMs: now, photo: ref0);
        await repos.restaurants.putMap(old.id, data);
        if (ref0 != null) await ref.read(photoServiceProvider).discard(garbageOnReplace(old.photo, ref0));
        saved = RestaurantDoc(old.id, data);
      } else {
        final data = newRestaurantData(name: name.text, location: loc.text, lat: pin?.lat, lng: pin?.lng, uid: uid, nowMs: now, photo: ref0);
        final id = await repos.restaurants.create(data);
        saved = RestaurantDoc(id, data);
      }
    }, ok: '${t('save')} ✔');
    if (!mounted) return;
    setState(() => saving = false);
    if (ok) Navigator.pop(context, saved);
  }

  Future<void> _pickPhoto() async {
    final b = await pickPhoto();
    if (b != null) setState(() => photo = b);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * .9,
      child: ListView(padding: const EdgeInsets.symmetric(horizontal: 16), children: [
        Text(t(widget.edit != null ? 'restEdit' : 'restNew'), style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        TextField(controller: name, maxLength: restNameMax, decoration: InputDecoration(labelText: '${t('restName')} *')),
        TextField(controller: loc, maxLength: restLocMax, decoration: InputDecoration(labelText: t('location'), hintText: t('addressHint'))),
        const SizedBox(height: 8),
        Text(t('mapPin'), style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        MapPickerField(
          lat: pin?.lat,
          lng: pin?.lng,
          onPin: (p) => pin = p,
          onPlace: (n, a) {
            if (name.text.trim().isEmpty) name.text = n;
            if (loc.text.trim().isEmpty) loc.text = a;
          },
        ),
        Text(t('restNeedPlaceHint'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        Row(children: [
          if (photo != null)
            ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(photo!, width: 64, height: 64, fit: BoxFit.cover))
          else
            GsImage(widget.edit?.photo, size: 64, placeholder: Icons.restaurant),
          const SizedBox(width: 12),
          OutlinedButton.icon(onPressed: _pickPhoto, icon: const Icon(Icons.photo_camera_outlined, size: 16), label: Text(t('restPhoto'))),
        ]),
        if (dup != null)
          GsCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('restDuplicate'), style: const TextStyle(fontWeight: FontWeight.w700)),
              Text('${dup!.name}${dup!.location.isEmpty ? '' : ' · ${dup!.location}'}'),
              TextButton(onPressed: () => Navigator.pop(context, dup), child: Text(t('restUseExisting'))),
            ]),
          ),
        const SizedBox(height: 16),
        FilledButton(onPressed: saving ? null : _save, child: Text(t('save'))),
        const SizedBox(height: 24),
      ]),
    );
  }
}

/// Review box for a person in the dinner (js dinnerRestaurantViewHtml review part). Exposed for P2's bill view.
class RestaurantReviewBox extends ConsumerStatefulWidget {
  const RestaurantReviewBox({super.key, required this.restaurantId, required this.sessionId});
  final String restaurantId;
  final String sessionId;
  @override
  ConsumerState<RestaurantReviewBox> createState() => _ReviewBoxState();
}

class _ReviewBoxState extends ConsumerState<RestaurantReviewBox> {
  int stars = 0;
  final comment = TextEditingController();
  bool init = false;

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUidProvider) ?? '';
    final mine = (ref.watch(reviewsProvider).value ?? const <RestaurantReviewDoc>[]).where((r) => r.restaurantId == widget.restaurantId && r.uid == uid).firstOrNull;
    if (!init && mine != null) {
      init = true;
      stars = mine.stars;
      comment.text = mine.comment;
    }
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t(mine != null ? 'revYours' : 'revRate'), style: Theme.of(context).textTheme.bodySmall),
        Row(children: [
          for (var n = 1; n <= 5; n++)
            IconButton(
              onPressed: () => setState(() => stars = n),
              icon: Icon(n <= stars ? Icons.star : Icons.star_border, color: AppTokens.of(context).orange),
              tooltip: '$n',
            ),
        ]),
        TextField(controller: comment, maxLength: restCommentMax, decoration: InputDecoration(hintText: t('revComment'))),
        Row(children: [
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: () async {
              if (stars < 1) {
                showToast(context, t('revPickStars'));
                return;
              }
              final repos = ref.read(reposProvider);
              await runWrite(
                context,
                () => repos.restaurantReviews.putMap(
                  RestaurantReviewDoc.idFor(widget.restaurantId, uid),
                  reviewData(restId: widget.restaurantId, uid: uid, stars: stars, comment: comment.text, sessionId: widget.sessionId, gid: ref.read(currentGroupIdProvider) ?? '', nowMs: nowMs()),
                ),
                ok: t('revThanks'),
              );
            },
            child: Text(t('revSave')),
          ),
          const SizedBox(width: 8),
          if (mine != null)
            OutlinedButton(
              onPressed: () async {
                if (!await askYes(context, '${t('delete')}?', danger: true, yes: t('delete'))) return;
                if (!context.mounted) return;
                final repos = ref.read(reposProvider);
                await runWrite(context, () => repos.restaurantReviews.remove(RestaurantReviewDoc.idFor(widget.restaurantId, uid)));
                if (mounted) {
                  setState(() {
                    stars = 0;
                    comment.clear();
                    init = false;
                  });
                }
              },
              child: Text(t('delete')),
            ),
        ]),
      ]),
    );
  }
}

/// js _renderRestaurantsTab (Settings > Config > Restaurants). Embedded by P1.
class RestaurantsTab extends ConsumerStatefulWidget {
  const RestaurantsTab({super.key});
  @override
  ConsumerState<RestaurantsTab> createState() => _RestaurantsTabState();
}

class _RestaurantsTabState extends ConsumerState<RestaurantsTab> {
  String q = '';

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(restaurantsProvider).value ?? const <RestaurantDoc>[];
    final list = filterRestaurants(all, q);
    final uid = ref.watch(currentUidProvider) ?? '';
    final sup = ref.watch(isSuperAdminProvider);
    final edit = ref.watch(canProvider('editConfig'));
    final gid = ref.watch(currentGroupIdProvider);
    final sessions = gid == null ? const <SessionDoc>[] : (ref.watch(groupSessionsProvider(gid)).value ?? const <SessionDoc>[]);
    int used(String id) => sessions.where((s) => s.raw['dinner'] is Map && (s.raw['dinner'] as Map)['restaurantId'] == id).length;
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${t('tabRestaurants')} (${all.length})', style: Theme.of(context).textTheme.titleMedium),
        Text(t('restMasterHint'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        TextField(onChanged: (v) => setState(() => q = v), decoration: InputDecoration(hintText: t('restSearch'), prefixIcon: const Icon(Icons.search), isDense: true)),
        if (list.isEmpty) EmptyBox(t(all.isNotEmpty ? 'restNoMatch' : 'restEmpty'), icon: Icons.restaurant),
        for (final r in list)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: RestThumb(r, size: 40),
            title: Text(r.name),
            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.location.isEmpty ? (hasPin(r.lat, r.lng) ? '' : t('noPinYet')) : r.location),
              Row(children: [RatingText(r.id), if (used(r.id) > 0) Text(' · ${t('restUsedN', {'n': used(r.id)})}', style: Theme.of(context).textTheme.bodySmall)]),
            ]),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (restCanManage(r, uid: uid, editConfig: edit, superAdmin: sup))
                IconButton(icon: const Icon(Icons.edit_outlined), tooltip: t('restEdit'), onPressed: () => showRestaurantForm(context, edit: r)),
              if (restCanDelete(r, uid: uid, superAdmin: sup))
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: t('delete'),
                  onPressed: () async {
                    final n = used(r.id);
                    final okAsk = await askYes(context, '${t('restDeleteTitle')}: ${r.name}\n${n > 0 ? t('restDeleteUsed', {'n': n}) : t('restDeleteHint')}', danger: true, yes: t('delete'));
                    if (!okAsk || !context.mounted) return;
                    final repos = ref.read(reposProvider);
                    await runWrite(context, () async {
                      await repos.restaurants.remove(r.id);
                      await ref.read(photoServiceProvider).discard(garbageOnReplace(r.photo, null));
                    }, ok: '${t('delete')} ✔');
                  },
                ),
            ]),
          ),
        OutlinedButton.icon(onPressed: () => showRestaurantForm(context), icon: const Icon(Icons.add), label: Text(t('restNew'))),
      ]),
    );
  }
}
