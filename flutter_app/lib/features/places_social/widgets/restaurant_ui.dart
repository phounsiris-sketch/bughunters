import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import 'ps_ui.dart';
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
    final style = GsText.small.copyWith(color: AppTokens.of(context).textMuted);
    if (st.n == 0) return Text(t('restNoReviews'), style: style);
    return Text('${st.avg.toStringAsFixed(1)} ${starsText(st.avg)} (${st.n})', style: style);
  }
}

class RestThumb extends StatelessWidget {
  const RestThumb(this.r, {super.key, this.size = 44});
  final RestaurantDoc? r;
  final double size;
  @override
  Widget build(BuildContext context) => GsImage(r?.photo, size: size, radius: size / 2, placeholder: 'dinner');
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
      return GsButton(label: t('chooseRestaurant'), icon: 'plus', kind: GsButtonKind.secondary, onPressed: () => _choose(context));
    }
    final tk = AppTokens.of(context);
    return GsCard(
      padding: const EdgeInsets.all(10),
      margin: const EdgeInsets.only(bottom: Gs.s2),
      child: Row(children: [
        RestThumb(r, size: 40),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(r?.name ?? '', style: GsText.body.copyWith(fontWeight: FontWeight.w700, color: tk.text)),
          if (r != null && r.location.isNotEmpty) Text(r.location, style: GsText.small.copyWith(color: tk.textMuted)),
        ])),
        GsPressable(
          onTap: () => _choose(context),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6), child: Text(t('change'), style: GsText.btnSm.copyWith(color: tk.accentText(Theme.of(context).brightness)))),
        ),
        PsIconBtn('close', onTap: () => onChanged('', ''), tooltip: t('removePin')),
      ]),
    );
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
    final tk = AppTokens.of(context);
    return SizedBox(
      height: MediaQuery.of(context).size.height * .75,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.only(top: 4, bottom: 12), child: Text(t('chooseRestaurant'), textAlign: TextAlign.center, style: GsText.sheetTitle.copyWith(color: tk.text))),
          PsSearchField(icon: 'search', hint: t('restSearch'), onChanged: (v) => setState(() => q = v)),
          Expanded(
            child: list.isEmpty
                ? EmptyBox(t(all.isNotEmpty ? 'restNoMatch' : 'restEmpty'), icon: 'dinner')
                : ListView(children: [
                    for (var i = 0; i < list.length; i++)
                      PsRow(
                        last: i == list.length - 1,
                        onTap: () => Navigator.pop(context, list[i]),
                        child: Row(children: [
                          RestThumb(list[i]),
                          const SizedBox(width: 10),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(list[i].name, style: GsText.body.copyWith(fontSize: 15, fontWeight: FontWeight.w700, color: tk.text)),
                            if (list[i].location.isNotEmpty) Text(list[i].location, style: GsText.small.copyWith(color: tk.textMuted)),
                          ])),
                          Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                            RatingText(list[i].id),
                            if (hasPin(list[i].lat, list[i].lng)) GsIcon('pin', size: 12, color: tk.textMuted),
                          ]),
                        ]),
                      ),
                  ]),
          ),
          const SizedBox(height: Gs.s2),
          GsButton(
            label: t('restNew'),
            icon: 'plus',
            kind: GsButtonKind.secondary,
            onPressed: () async {
              final saved = await showRestaurantForm(context, prefillName: q);
              if (saved != null && context.mounted) {
                // the new item reaches the live list a moment later: hand back a doc built from what was saved
                Navigator.pop(context, saved);
              }
            },
          ),
          const SizedBox(height: 18),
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
    final tk = AppTokens.of(context);
    return SizedBox(
      height: MediaQuery.of(context).size.height * .9,
      child: ListView(padding: const EdgeInsets.symmetric(horizontal: 18), children: [
        PsFormTitle(t(widget.edit != null ? 'restEdit' : 'restNew')),
        GsInput(label: '${t('restName')} *', controller: name, inputFormatters: [LengthLimitingTextInputFormatter(restNameMax)]),
        GsInput(label: t('location'), hint: t('addressHint'), controller: loc, inputFormatters: [LengthLimitingTextInputFormatter(restLocMax)]),
        Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(t('mapPin'), style: GsText.formLabel.copyWith(color: tk.textSecondary))),
        MapPickerField(
          lat: pin?.lat,
          lng: pin?.lng,
          onPin: (p) => pin = p,
          onPlace: (n, a) {
            if (name.text.trim().isEmpty) name.text = n;
            if (loc.text.trim().isEmpty) loc.text = a;
          },
        ),
        PsHint(t('restNeedPlaceHint')),
        const SizedBox(height: Gs.s3),
        Row(children: [
          if (photo != null)
            ClipRRect(borderRadius: BorderRadius.circular(Gs.rInput), child: Image.memory(photo!, width: 64, height: 64, fit: BoxFit.cover))
          else
            GsImage(widget.edit?.photo, size: 64, placeholder: 'dinner'),
          const SizedBox(width: 12),
          Expanded(child: GsButton(label: t('restPhoto'), icon: 'camera', kind: GsButtonKind.secondary, onPressed: _pickPhoto)),
        ]),
        if (dup != null)
          GsCard(
            margin: const EdgeInsets.only(top: Gs.s3),
            borderColor: tk.orange,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('restDuplicate'), style: GsText.body.copyWith(fontWeight: FontWeight.w700, color: tk.text)),
              Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text('${dup!.name}${dup!.location.isEmpty ? '' : ' · ${dup!.location}'}', style: GsText.small.copyWith(color: tk.textMuted))),
              GsButton(label: t('restUseExisting'), kind: GsButtonKind.secondary, onPressed: () => Navigator.pop(context, dup)),
            ]),
          ),
        const SizedBox(height: Gs.s4),
        GsButton(label: t('save'), loading: saving, onPressed: saving ? null : _save),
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
    final tk = AppTokens.of(context);
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t(mine != null ? 'revYours' : 'revRate'), style: GsText.formLabel.copyWith(color: tk.textSecondary)),
        const SizedBox(height: Gs.s2),
        Row(children: [
          for (var n = 1; n <= 5; n++)
            GsPressable(
              onTap: () => setState(() => stars = n),
              semanticLabel: '$n',
              child: Padding(padding: const EdgeInsets.only(right: 6), child: Icon(n <= stars ? Icons.star_rounded : Icons.star_outline_rounded, size: 32, color: tk.orange)),
            ),
        ]),
        const SizedBox(height: Gs.s3),
        GsInput(hint: t('revComment'), controller: comment, inputFormatters: [LengthLimitingTextInputFormatter(restCommentMax)]),
        Row(children: [
          GsButton(
            label: t('revSave'),
            expand: false,
            size: GsButtonSize.small,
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
          ),
          const SizedBox(width: 8),
          if (mine != null)
            GsButton(
              label: t('delete'),
              expand: false,
              size: GsButtonSize.small,
              kind: GsButtonKind.secondary,
              onPressed: () async {
                if (!await askSheet(context, '${t('delete')}?', danger: true, yes: t('delete'))) return;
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
    final tk = AppTokens.of(context);
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PsCardTitle('${t('tabRestaurants')} (${all.length})', icon: 'dinner'),
        Padding(padding: const EdgeInsets.only(bottom: Gs.s3), child: Text(t('restMasterHint'), style: GsText.body.copyWith(color: tk.textMuted))),
        GsInput(hint: t('restSearch'), onChanged: (v) => setState(() => q = v), group: false),
        if (list.isEmpty) EmptyBox(t(all.isNotEmpty ? 'restNoMatch' : 'restEmpty'), icon: 'dinner'),
        const SizedBox(height: Gs.s2),
        for (var i = 0; i < list.length; i++)
          Builder(builder: (_) {
            final r = list[i];
            return PsRow(
              last: i == list.length - 1,
              child: Row(children: [
                RestThumb(r, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.name, style: GsText.body.copyWith(fontSize: Gs.tMd, color: tk.text)),
                    Text(r.location.isEmpty ? (hasPin(r.lat, r.lng) ? '' : t('noPinYet')) : r.location, style: GsText.small.copyWith(fontSize: 13, color: tk.textMuted)),
                    Row(children: [
                      RatingText(r.id),
                      if (used(r.id) > 0) Text(' · ${t('restUsedN', {'n': used(r.id)})}', style: GsText.small.copyWith(color: tk.textMuted)),
                    ]),
                  ]),
                ),
                if (restCanManage(r, uid: uid, editConfig: edit, superAdmin: sup)) ...[const SizedBox(width: Gs.s2), PsIconBtn('edit', onTap: () => showRestaurantForm(context, edit: r), tooltip: t('restEdit'))],
                if (restCanDelete(r, uid: uid, superAdmin: sup)) ...[
                  const SizedBox(width: Gs.s2),
                  PsIconBtn('trash', tooltip: t('delete'), danger: true, onTap: () async {
                    final n = used(r.id);
                    final okAsk = await askSheet(context, '${t('restDeleteTitle')}: ${r.name}', body: n > 0 ? t('restDeleteUsed', {'n': n}) : t('restDeleteHint'), danger: true, yes: t('delete'));
                    if (!okAsk || !context.mounted) return;
                    final repos = ref.read(reposProvider);
                    await runWrite(context, () async {
                      await repos.restaurants.remove(r.id);
                      await ref.read(photoServiceProvider).discard(garbageOnReplace(r.photo, null));
                    }, ok: '${t('delete')} ✔');
                  }),
                ],
              ]),
            );
          }),
        const SizedBox(height: Gs.s2),
        PsDashedAdd('+ ${t('restNew')}', muted: true, onTap: () => showRestaurantForm(context)),
      ]),
    );
  }
}
