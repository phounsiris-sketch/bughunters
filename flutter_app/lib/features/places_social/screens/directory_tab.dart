import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart' show MapController;
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../_contracts.dart';
import '../logic/geo.dart';
import '../logic/public_rules.dart';
import '../providers.dart';
import '../services/location.dart';
import '../widgets/court_ui.dart';
import '../widgets/place_map.dart';
import '../widgets/ps_ui.dart';
import '../widgets/restaurant_ui.dart';
import 'public_screen.dart' show kPagePad;

enum DirectoryKind { court, restaurant }

/// Public > Courts and Public > Restaurants (js courtsmap.js): a map with a pin for every place, "you are here", nearest
/// first, directions, search a place to add it, pin an unpinned one by tapping the map.
class DirectoryTab extends ConsumerStatefulWidget {
  const DirectoryTab({super.key, required this.kind, this.header});
  final DirectoryKind kind;
  final Widget? header;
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
    final tk = AppTokens.of(context);
    final b = Theme.of(context).brightness;
    final accent = tk.accentText(b);
    final small = GsText.small.copyWith(color: tk.textMuted);

    Widget fab(String icon, VoidCallback onTap, {bool add = false}) => GsPressable(
          onTap: onTap,
          child: Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: add ? tk.primary : tk.card, shape: BoxShape.circle, boxShadow: const [BoxShadow(color: Color(0x4D000000), offset: Offset(0, 3), blurRadius: 10)]),
            child: GsIcon(icon, size: 20, color: add ? Colors.white : tk.accent),
          ),
        );
    final overlay = <Widget>[
      Positioned(
        top: 10,
        left: 10,
        right: 62,
        child: Container(
          height: 42,
          decoration: BoxDecoration(color: tk.card, borderRadius: BorderRadius.circular(21), boxShadow: const [BoxShadow(color: Color(0x4D000000), offset: Offset(0, 3), blurRadius: 10)]),
          child: Row(children: [
            Padding(padding: const EdgeInsets.fromLTRB(13, 0, 4, 0), child: GsIcon('search', size: 18, color: tk.accent)),
            Expanded(
              child: TextField(
                controller: q,
                onChanged: _search,
                style: const TextStyle(fontSize: Gs.tMd).copyWith(color: tk.text),
                cursorColor: tk.accent,
                decoration: InputDecoration(hintText: t('cmSearchPh'), border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false, contentPadding: const EdgeInsets.symmetric(horizontal: 8)),
              ),
            ),
            if (q.text.isNotEmpty)
              GsPressable(
                onTap: () => setState(() {
                  q.clear();
                  res = const [];
                }),
                child: Container(width: 26, height: 26, margin: const EdgeInsets.only(right: 8), alignment: Alignment.center, decoration: BoxDecoration(color: tk.chipBg, shape: BoxShape.circle), child: GsIcon('close', size: 14, color: tk.textMuted)),
              ),
          ]),
        ),
      ),
      Positioned(
        top: 10,
        right: 10,
        child: Column(children: [
          fab('target', () async {
            final p = await locateMe(precise: true);
            if (!context.mounted) return;
            if (p == null) return showToast(context, t('noGps'));
            setState(() => here = p);
            map.move(LatLng(p.lat, p.lng), 15);
          }),
          const SizedBox(height: 8),
          fab('plus', () => setState(() {
                mode = 'add';
                sel = null;
                draft = null;
              }), add: true),
        ]),
      ),
      if (busy || res.isNotEmpty)
        Positioned(
          top: 58,
          left: 10,
          right: 10,
          child: Container(
            constraints: const BoxConstraints(maxHeight: 240),
            decoration: BoxDecoration(color: tk.card, borderRadius: BorderRadius.circular(Gs.rLg), boxShadow: const [BoxShadow(color: Color(0x4D000000), offset: Offset(0, 8), blurRadius: 24)]),
            child: busy && res.isEmpty
                ? const PsSpinner()
                : ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
                    for (var i = 0; i < res.length; i++)
                      GsPressable(
                        onTap: () => setState(() {
                          final r = res[i];
                          mode ??= 'add';
                          sel = null;
                          draft = LatLngPoint(r.lat, r.lng);
                          draftName = r.raw ? '' : r.name;
                          draftAddr = r.raw ? '' : r.addr;
                          res = const [];
                          map.move(LatLng(r.lat, r.lng), 17);
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(border: i == res.length - 1 ? null : Border(bottom: BorderSide(color: tk.border))),
                          child: Row(children: [
                            GsIcon('pin', size: 18, color: tk.accent),
                            const SizedBox(width: 10),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(res[i].name, maxLines: 1, overflow: TextOverflow.ellipsis, style: GsText.body.copyWith(fontWeight: FontWeight.w600, color: tk.text)),
                              Text(res[i].addr, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
                            ])),
                            if (res[i].km != null) ...[const SizedBox(width: 8), Text(fmtKm(res[i].km!), style: small)],
                          ]),
                        ),
                      ),
                  ]),
          ),
        ),
    ];

    Widget card(Widget child, {bool modeCard = false}) => Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: tk.card, borderRadius: BorderRadius.circular(Gs.rLg), border: Border.all(color: modeCard ? tk.accent : tk.border)),
          child: child,
        );

    return ListView(padding: kPagePad, children: [
      ?widget.header,
      PlaceMap(
        pins: pins,
        selectedId: sel,
        here: here,
        draft: draft,
        height: 330,
        restaurant: rest,
        controller: map,
        overlay: overlay,
        onSelect: (id) => setState(() => sel = id),
        onTapMap: mode == null ? null : (p) => setState(() => draft = p),
      ),
      const SizedBox(height: 10),
      if (mode != null)
        card(
          modeCard: true,
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t(draft != null ? 'cmDropped' : 'cmTapToDrop'), style: GsText.body.copyWith(fontSize: 15, color: tk.text)),
            const SizedBox(height: 10),
            Row(children: [
              if (draft != null) ...[
                Expanded(child: GsButton(label: t(mode != 'add' ? 'cmPinHere' : 'cmAddHere'), icon: 'check', onPressed: _confirm)),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: GsButton(
                  label: t('cancel'),
                  kind: GsButtonKind.secondary,
                  onPressed: () => setState(() {
                    mode = null;
                    draft = null;
                    res = const [];
                  }),
                ),
              ),
            ]),
          ]),
        )
      else if (s != null)
        card(
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(s.name, style: GsText.body.copyWith(fontSize: 15, fontWeight: FontWeight.w700, color: tk.text)),
              if (here != null && s.pinned) GsPill(fmtKm(distanceKm(here!, LatLngPoint(s.lat!, s.lng!))), tone: GsPillTone.teal),
              if (!rest && games.where((g) => g.courtId == s!.id && gameStartMs(g.date, g.time) > nowMs()).isNotEmpty)
                GsPill(t('upcomingGamesN', {'n': games.where((g) => g.courtId == s!.id && gameStartMs(g.date, g.time) > nowMs()).length}), tone: GsPillTone.blue),
            ]),
            if (rest) RatingText(s.id),
            Padding(padding: const EdgeInsets.only(top: 2), child: Text(s.location, style: small)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: GsButton(label: t('directions'), icon: 'pin', onPressed: () => launchUrl(Uri.parse(mapsDirUrl(s!.lat!, s.lng!)), mode: LaunchMode.externalApplication))),
              const SizedBox(width: 8),
              Expanded(
                child: GsButton(
                  kind: GsButtonKind.secondary,
                  label: t(rest ? 'restEdit' : 'cmDetails'),
                  onPressed: () async {
                    if (rest) {
                      final r = (ref.read(restaurantsProvider).value ?? const <RestaurantDoc>[]).where((x) => x.id == s!.id).firstOrNull;
                      if (r != null) await showRestaurantForm(context, edit: r);
                    } else {
                      final c = (ref.read(courtsProvider).value ?? const <CourtDoc>[]).where((x) => x.id == s!.id).firstOrNull;
                      if (c != null) await showCourtForm(context, court: c, directoryOnly: true);
                    }
                  },
                ),
              ),
            ]),
          ]),
        ),
      if (rest && items.isEmpty) EmptyBox(t('restEmpty'), icon: 'dinner'),
      if (sorted.isNotEmpty)
        GsCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          margin: const EdgeInsets.only(bottom: 10),
          child: Column(children: [
            for (var n = 0; n < sorted.length; n++)
              Builder(builder: (_) {
                final i = sorted[n];
                return GsPressable(
                  onTap: i.pinned
                      ? () {
                          setState(() => sel = i.id);
                          map.move(LatLng(i.lat!, i.lng!), 15);
                        }
                      : null,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(border: n == sorted.length - 1 ? null : Border(bottom: BorderSide(color: tk.border))),
                    child: Row(children: [
                      PsRoundIcon('pin', off: !i.pinned, size: 34),
                      const SizedBox(width: 10),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(i.name, style: GsText.body.copyWith(fontSize: 15, fontWeight: FontWeight.w700, color: tk.text)),
                        if (i.location.isNotEmpty) Text(i.location, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
                      ])),
                      if (i.pinned) ...[
                        if (here != null) Padding(padding: const EdgeInsets.only(right: 6), child: Text(fmtKm(distanceKm(here!, LatLngPoint(i.lat!, i.lng!))), style: small)),
                        PsIconBtn('pin', tooltip: t('directions'), onTap: () => launchUrl(Uri.parse(mapsDirUrl(i.lat!, i.lng!)), mode: LaunchMode.externalApplication)),
                      ] else
                        GsPressable(
                          onTap: () => setState(() {
                            mode = i.id;
                            sel = null;
                            draft = null;
                          }),
                          child: CustomPaint(
                            painter: _PinDash(accent),
                            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6), child: Text(t('cmPinOnMap'), style: GsText.small.copyWith(fontWeight: FontWeight.w700, color: accent))),
                          ),
                        ),
                    ]),
                  ),
                );
              }),
          ]),
        ),
    ]);
  }
}

/// css `.cm-pinbtn`: a dashed accent pill
class _PinDash extends CustomPainter {
  _PinDash(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(.5), const Radius.circular(14)));
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 6) {
        canvas.drawPath(m.extractPath(d, d + 3.5), p);
      }
    }
  }

  @override
  bool shouldRepaint(_PinDash o) => o.color != color;
}
