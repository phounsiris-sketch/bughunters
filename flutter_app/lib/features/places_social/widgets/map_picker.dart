import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../_contracts.dart';
import '../logic/geo.dart';
import '../services/location.dart';
import '../strings.dart';
import 'place_map.dart';

/// js mapPickerHtml: search a place (Photon / Nominatim), tap the map to pin, use my location, paste a Google Maps link,
/// remove the pin. The pin goes up through [onPin]; a picked search result also reports its name and address in [onPlace]
/// so the form can fill empty fields (js pickSearchPick).
class MapPickerField extends StatefulWidget {
  const MapPickerField({super.key, this.lat, this.lng, required this.onPin, this.onPlace, this.height = 240});
  final double? lat;
  final double? lng;
  final ValueChanged<LatLngPoint?> onPin;
  final void Function(String name, String addr)? onPlace;
  final double height;

  @override
  State<MapPickerField> createState() => _MapPickerFieldState();
}

class _MapPickerFieldState extends State<MapPickerField> {
  LatLngPoint? _pin;
  LatLngPoint? _here;
  List<GeoHit> _res = const [];
  bool _busy = false;
  String? _msg;
  Timer? _timer;
  final _q = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (hasPin(widget.lat, widget.lng)) _pin = LatLngPoint(widget.lat!, widget.lng!);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _set(LatLngPoint? p) {
    setState(() => _pin = p == null ? null : LatLngPoint((p.lat * 1e6).round() / 1e6, (p.lng * 1e6).round() / 1e6));
    widget.onPin(_pin);
  }

  void _onQuery(String v) {
    _timer?.cancel();
    final q = v.trim();
    if (q.length < 3) {
      setState(() {
        _res = const [];
        _msg = null;
      });
      return;
    }
    _timer = Timer(const Duration(milliseconds: 450), () async {
      final ll = parseLatLng(q);
      if (ll != null) {
        setState(() => _res = [GeoHit(name: t('cmCoords'), addr: '${ll.lat.toStringAsFixed(5)}, ${ll.lng.toStringAsFixed(5)}', lat: ll.lat, lng: ll.lng, raw: true)]);
        return;
      }
      setState(() => _busy = true);
      try {
        final out = await geoSearch(q, _here ?? _pin);
        if (!mounted) return;
        setState(() {
          _res = out;
          _busy = false;
          _msg = out.isEmpty ? t('cmNoResult') : null;
        });
      } catch (_) {
        if (mounted) {
          setState(() {
            _busy = false;
            _msg = t('cmSearchErr');
          });
        }
      }
    });
  }

  Future<void> _useMe() async {
    showToast(context, t('findingYou'));
    final p = await locateMe(precise: true);
    if (!mounted) return;
    if (p == null) {
      showToast(context, t('noGps'));
      return;
    }
    setState(() => _here = p);
    _set(p);
  }

  @override
  Widget build(BuildContext context) {
    final p = _pin;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: _q,
        onChanged: _onQuery,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('cmSearchPh'), isDense: true),
      ),
      if (_busy) const Padding(padding: EdgeInsets.all(8), child: LinearProgressIndicator()),
      if (_msg != null) Padding(padding: const EdgeInsets.all(8), child: Text(_msg!)),
      for (final r in _res)
        ListTile(
          dense: true,
          leading: const Icon(Icons.place_outlined),
          title: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(r.addr, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: r.km == null ? null : GsChip(fmtKm(r.km!)),
          onTap: () {
            _set(LatLngPoint(r.lat, r.lng));
            if (!r.raw) widget.onPlace?.call(r.name, r.addr);
            setState(() => _res = const []);
            FocusScope.of(context).unfocus();
          },
        ),
      const SizedBox(height: 8),
      PlaceMap(draft: p, here: _here, height: widget.height, onTapMap: _set),
      const SizedBox(height: 6),
      Text(
        p != null ? '${p.lat.toStringAsFixed(5)}, ${p.lng.toStringAsFixed(5)}' : t('tapMapToPin'),
        style: Theme.of(context).textTheme.bodySmall,
      ),
      Wrap(spacing: 8, children: [
        OutlinedButton.icon(onPressed: _useMe, icon: const Icon(Icons.my_location, size: 16), label: Text(t('useMyLocation'))),
        if (p != null) OutlinedButton(onPressed: () => _set(null), child: Text(t('removePin'))),
      ]),
      const SizedBox(height: 8),
      TextField(
        decoration: InputDecoration(hintText: t('pasteMapLink'), isDense: true),
        onChanged: (v) {
          final ll = parseLatLng(v);
          if (ll != null) {
            _set(ll);
          } else if (RegExp(r'goo\.gl|maps\.app').hasMatch(v)) {
            showToast(context, t('shortLinkHint'));
          }
        },
      ),
      Align(alignment: Alignment.centerLeft, child: Text(tx('fl_p6_mapTilesCredit'), style: Theme.of(context).textTheme.labelSmall)),
    ]);
  }
}
