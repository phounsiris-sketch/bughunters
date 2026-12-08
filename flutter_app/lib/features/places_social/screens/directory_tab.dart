import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart' show MapController;
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/core.dart';
import '../_contracts.dart';
import '../logic/geo.dart';
import '../logic/public_rules.dart';
import '../providers.dart';
import '../services/location.dart';
import '../widgets/court_ui.dart';
import '../widgets/place_map.dart';
import '../widgets/restaurant_ui.dart';

enum DirectoryKind { court, restaurant }

/// Public > Courts and Public > Restaurants (js courtsmap.js): a map with a pin for every place, "you are here", nearest
/// first, directions, search a place to add it, pin an unpinned one by tapping the map.
class DirectoryTab extends ConsumerStatefulWidget {
  const DirectoryTab({super.key, required this.kind});
  final DirectoryKind kind;
  @override
  ConsumerState<DirectoryTab> createState() => _DirectoryTabState();
}

class _Item {
  const _Item(this.id, this.name, this.location, this.lat, this.lng);
  final String id;
  final String name;
  final String location;
  final double? lat;
  final double? lng;
  bool get pinned => hasPin(lat, lng);
}

class _DirectoryTabState extends ConsumerState<DirectoryTab> with AutomaticKeepAliveClientMixin {
  final map = MapController();
  String? sel;

  /// null = normal; 'add' = tap the map to drop a new place; otherwise the id of the place being pinned
  String? mode;
  LatLngPoint? draft;
  String draftName = '', draftAddr = '';
  LatLngPoint? here;
  final q = TextEditingController();
  List<GeoHit> res = const [];
  bool busy = false;

  bool get rest => widget.kind == DirectoryKind.restaurant;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    locateMe().then((p) {
      if (mounted) setState(() => here = p);
    });
  }

  List<_Item> _items() {
    if (rest) {
      return [for (final r in ref.watch(restaurantsProvider).value ?? const <RestaurantDoc>[]) _Item(r.id, r.name, r.location, r.lat, r.lng)];
    }
    return [for (final c in ref.watch(courtsProvider).value ?? const <CourtDoc>[]) _Item(c.id, c.name, c.location, c.lat, c.lng)];
  }

  Future<void> _search(String v) async {
    if (v.trim().length < 3) return setState(() => res = const []);
    final ll = parseLatLng(v);
    if (ll != null) {
      return setState(() => res = [GeoHit(name: t('cmCoords'), addr: '${ll.lat.toStringAsFixed(5)}, ${ll.lng.toStringAsFixed(5)}', lat: ll.lat, lng: ll.lng, raw: true)]);
    }
    setState(() => busy = true);
    try {
      final out = await geoSearch(v.trim(), here);
      if (mounted && q.text.trim() == v.trim()) {
        setState(() {
          res = out;
          busy = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _confirm() async {
    final p = draft;
    if (p == null) return;
    final pinId = mode != 'add' ? mode : null;
    final fn = draftName, fa = draftAddr;
    setState(() {
      draft = null;
      mode = null;
      res = const [];
      q.clear();
    });
    if (rest) {
      final existing = pinId == null ? null : (ref.read(restaurantsProvider).value ?? const <RestaurantDoc>[]).where((r) => r.id == pinId).firstOrNull;
      await showRestaurantForm(context, edit: existing, prefillName: fn, pin: p, prefillLoc: fa);
    } else {
      final existing = pinId == null ? null : (ref.read(courtsProvider).value ?? const <CourtDoc>[]).where((c) => c.id == pinId).firstOrNull;
      await showCourtForm(context, court: existing, directoryOnly: true, pin: p, fillName: fn, fillLocation: fa);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final items = _items();
    final pins = [for (final i in items) if (i.pinned) MapPin(i.id, i.lat!, i.lng!, i.name)];
    final sorted = [...items]..sort((a, b) {
        if (here != null) {
          double d(_Item x) => x.pinned ? distanceKm(here!, LatLngPoint(x.lat!, x.lng!)) : 1e9;
          return d(a).compareTo(d(b));
        }
        return a.name.compareTo(b.name);
      });
    _Item? s;
    for (final i in items) {
      if (i.id == sel) s = i;
    }
    final games = ref.watch(openGamesProvider).value ?? const <OpenGameDoc>[];
    return ListView(padding: const EdgeInsets.all(12), children: [
      PlaceMap(
        pins: pins,
        selectedId: sel,
        here: here,
        draft: draft,
        height: 300,
        restaurant: rest,
        controller: map,
        onSelect: (id) => setState(() => sel = id),
        onTapMap: mode == null ? null : (p) => setState(() => draft = p),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: q,
        onChanged: _search,
        decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('cmSearchPh'), isDense: true, suffixIcon: q.text.isEmpty ? null : IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() {
              q.clear();
              res = const [];
            }))),
      ),
      if (busy) const LinearProgressIndicator(),
      for (final r in res)
        ListTile(
          dense: true,
          leading: const Icon(Icons.place_outlined),
          title: Text(r.name),
          subtitle: Text(r.addr),
          trailing: r.km == null ? null : GsChip(fmtKm(r.km!)),
          onTap: () => setState(() {
            mode ??= 'add';
            sel = null;
            draft = LatLngPoint(r.lat, r.lng);
            draftName = r.raw ? '' : r.name;
            draftAddr = r.raw ? '' : r.addr;
            res = const [];
            map.move(LatLng(r.lat, r.lng), 17);
          }),
        ),
      Row(children: [
        OutlinedButton.icon(
          onPressed: () async {
            final p = await locateMe(precise: true);
            if (!context.mounted) return;
            if (p == null) return showToast(context, t('noGps'));
            setState(() => here = p);
            map.move(LatLng(p.lat, p.lng), 15);
          },
          icon: const Icon(Icons.my_location, size: 16),
          label: Text(t('cmFindMe')),
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          onPressed: () => setState(() {
            mode = 'add';
            sel = null;
            draft = null;
          }),
          icon: const Icon(Icons.add, size: 16),
          label: Text(t(rest ? 'restNew' : 'addCourt')),
        ),
      ]),
      if (mode != null)
        GsCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t(draft != null ? 'cmDropped' : 'cmTapToDrop')),
            Row(children: [
              if (draft != null) FilledButton.icon(onPressed: _confirm, icon: const Icon(Icons.check, size: 16), label: Text(t(mode != 'add' ? 'cmPinHere' : 'cmAddHere'))),
              const SizedBox(width: 8),
              OutlinedButton(onPressed: () => setState(() {
                    mode = null;
                    draft = null;
                    res = const [];
                  }), child: Text(t('cancel'))),
            ]),
          ]),
        )
      else if (s != null)
        GsCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700))),
              if (here != null && s.pinned) GsChip(fmtKm(distanceKm(here!, LatLngPoint(s.lat!, s.lng!)))),
              if (!rest && games.where((g) => g.courtId == s!.id && gameStartMs(g.date, g.time) > nowMs()).isNotEmpty)
                Padding(padding: const EdgeInsets.only(left: 6), child: GsChip(t('upcomingGamesN', {'n': games.where((g) => g.courtId == s!.id && gameStartMs(g.date, g.time) > nowMs()).length}))),
            ]),
            if (rest) RatingText(s.id),
            Text(s.location, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 6),
            Wrap(spacing: 8, children: [
              FilledButton.icon(onPressed: () => launchUrl(Uri.parse(mapsDirUrl(s!.lat!, s.lng!)), mode: LaunchMode.externalApplication), icon: const Icon(Icons.directions, size: 16), label: Text(t('directions'))),
              OutlinedButton(
                onPressed: () async {
                  if (rest) {
                    final r = (ref.read(restaurantsProvider).value ?? const <RestaurantDoc>[]).where((x) => x.id == s!.id).firstOrNull;
                    if (r != null) await showRestaurantForm(context, edit: r);
                  } else {
                    final c = (ref.read(courtsProvider).value ?? const <CourtDoc>[]).where((x) => x.id == s!.id).firstOrNull;
                    if (c != null) await showCourtForm(context, court: c, directoryOnly: true);
                  }
                },
                child: Text(t(rest ? 'restEdit' : 'cmDetails')),
              ),
            ]),
          ]),
        ),
      if (rest && items.isEmpty) EmptyBox(t('restEmpty'), icon: Icons.restaurant),
      for (final i in sorted)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.place, color: i.pinned ? AppTokens.of(context).primary : Theme.of(context).disabledColor),
          title: Text(i.name),
          subtitle: Text(i.location),
          trailing: i.pinned
              ? Row(mainAxisSize: MainAxisSize.min, children: [
                  if (here != null) Text(fmtKm(distanceKm(here!, LatLngPoint(i.lat!, i.lng!)))),
                  IconButton(icon: const Icon(Icons.directions), tooltip: t('directions'), onPressed: () => launchUrl(Uri.parse(mapsDirUrl(i.lat!, i.lng!)), mode: LaunchMode.externalApplication)),
                ])
              : TextButton(onPressed: () => setState(() {
                    mode = i.id;
                    sel = null;
                    draft = null;
                  }), child: Text(t('cmPinOnMap'))),
          onTap: i.pinned
              ? () {
                  setState(() => sel = i.id);
                  map.move(LatLng(i.lat!, i.lng!), 15);
                }
              : null,
        ),
      const SizedBox(height: 80),
    ]);
  }
}
