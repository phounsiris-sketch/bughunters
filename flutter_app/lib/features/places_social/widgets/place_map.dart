import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/core.dart';
import '../logic/geo.dart';

/// One pin on the map
class MapPin {
  const MapPin(this.id, this.lat, this.lng, this.label);
  final String id;
  final double lat;
  final double lng;
  final String label;
}

/// OpenStreetMap tiles (free, no key; the web used Leaflet with the same tile server). Pins, "you are here",
/// a selected pin, and an optional draft pin dropped by tapping the map.
class PlaceMap extends StatefulWidget {
  const PlaceMap({
    super.key,
    this.pins = const [],
    this.selectedId,
    this.onSelect,
    this.here,
    this.draft,
    this.onTapMap,
    this.height = 280,
    this.controller,
    this.initial,
    this.restaurant = false,
  });
  final List<MapPin> pins;
  final String? selectedId;
  final ValueChanged<String?>? onSelect;
  final LatLngPoint? here;
  final LatLngPoint? draft;
  final ValueChanged<LatLngPoint>? onTapMap;
  final double height;
  final MapController? controller;
  final LatLngPoint? initial;
  final bool restaurant;

  @override
  State<PlaceMap> createState() => _PlaceMapState();
}

class _PlaceMapState extends State<PlaceMap> {
  late final MapController _c = widget.controller ?? MapController();

  LatLng _start() {
    if (widget.initial != null) return LatLng(widget.initial!.lat, widget.initial!.lng);
    if (widget.draft != null) return LatLng(widget.draft!.lat, widget.draft!.lng);
    if (widget.here != null) return LatLng(widget.here!.lat, widget.here!.lng);
    if (widget.pins.isNotEmpty) return LatLng(widget.pins.first.lat, widget.pins.first.lng);
    return LatLng(mapDefault.lat, mapDefault.lng);
  }

  @override
  void didUpdateWidget(PlaceMap old) {
    super.didUpdateWidget(old);
    final d = widget.draft;
    if (d != null && (old.draft?.lat != d.lat || old.draft?.lng != d.lng)) {
      _c.move(LatLng(d.lat, d.lng), _c.camera.zoom < 16 ? 16 : _c.camera.zoom);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final markers = <Marker>[
      for (final p in widget.pins)
        Marker(
          point: LatLng(p.lat, p.lng),
          width: p.id == widget.selectedId ? 44 : 34,
          height: p.id == widget.selectedId ? 52 : 40,
          alignment: Alignment.topCenter,
          child: GestureDetector(
            onTap: () => widget.onSelect?.call(p.id == widget.selectedId ? null : p.id),
            child: Icon(widget.restaurant ? Icons.restaurant : Icons.location_on, size: p.id == widget.selectedId ? 44 : 34, color: p.id == widget.selectedId ? tk.accent : tk.primary),
          ),
        ),
      if (widget.draft != null)
        Marker(
          point: LatLng(widget.draft!.lat, widget.draft!.lng),
          width: 44,
          height: 52,
          alignment: Alignment.topCenter,
          child: Icon(Icons.place, size: 44, color: tk.red),
        ),
      if (widget.here != null)
        Marker(
          point: LatLng(widget.here!.lat, widget.here!.lng),
          width: 22,
          height: 22,
          child: Container(
            decoration: BoxDecoration(color: tk.blue, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
          ),
        ),
    ];
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: widget.height,
        child: FlutterMap(
          mapController: _c,
          options: MapOptions(
            initialCenter: _start(),
            initialZoom: widget.draft != null || widget.here != null ? 15 : 12,
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
            onTap: widget.onTapMap == null ? null : (_, p) => widget.onTapMap!(LatLngPoint(p.latitude, p.longitude)),
          ),
          children: [
            TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'app.godsmash', maxZoom: 19),
            MarkerLayer(markers: markers),
            SimpleAttributionLayer.singleLink(text: '© OpenStreetMap contributors', onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright'))),
          ],
        ),
      ),
    );
  }
}

