import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../_contracts.dart';
import '../logic/geo.dart';
import '../services/location.dart';
import '../strings.dart';
import 'place_map.dart';
import 'ps_ui.dart';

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
    final tk = AppTokens.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      GsInput(controller: _q, group: false, hint: t('cmSearchPh'), onChanged: _onQuery, textInputAction: TextInputAction.search),
      if (_busy) const PsSpinner(),
      if (_msg != null) Padding(padding: const EdgeInsets.all(8), child: Text(_msg!, style: GsText.small.copyWith(color: tk.textMuted))),
      for (var i = 0; i < _res.length; i++)
        PsRow(
          last: i == _res.length - 1,
          onTap: () {
            final r = _res[i];
            _set(LatLngPoint(r.lat, r.lng));
            if (!r.raw) widget.onPlace?.call(r.name, r.addr);
            setState(() => _res = const []);
            FocusScope.of(context).unfocus();
          },
          child: Row(children: [
            GsIcon('pin', size: 18, color: tk.accent),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_res[i].name, maxLines: 1, overflow: TextOverflow.ellipsis, style: GsText.body.copyWith(fontWeight: FontWeight.w600, color: tk.text)),
              Text(_res[i].addr, maxLines: 1, overflow: TextOverflow.ellipsis, style: GsText.small.copyWith(color: tk.textMuted)),
            ])),
            if (_res[i].km != null) ...[const SizedBox(width: 8), GsPill(fmtKm(_res[i].km!), tone: GsPillTone.teal)],
          ]),
        ),
      const SizedBox(height: Gs.s2),
      PlaceMap(draft: p, here: _here, height: widget.height, onTapMap: _set),
      PsHint(p != null ? '${p.lat.toStringAsFixed(5)}, ${p.lng.toStringAsFixed(5)}' : t('tapMapToPin'), top: 6),
      const SizedBox(height: Gs.s2),
      Row(children: [
        Expanded(child: GsButton(size: GsButtonSize.small, label: t('useMyLocation'), icon: 'target', kind: GsButtonKind.secondary, onPressed: _useMe)),
        if (p != null) ...[const SizedBox(width: Gs.s2), Expanded(child: GsButton(size: GsButtonSize.small, label: t('removePin'), kind: GsButtonKind.secondary, onPressed: () => _set(null)))],
      ]),
      const SizedBox(height: Gs.s2),
      GsInput(
        hint: t('pasteMapLink'),
        onChanged: (v) {
          final ll = parseLatLng(v);
          if (ll != null) {
            _set(ll);
          } else if (RegExp(r'goo\.gl|maps\.app').hasMatch(v)) {
            showToast(context, t('shortLinkHint'));
          }
        },
      ),
      Align(alignment: Alignment.centerLeft, child: Text(tx('fl_p6_mapTilesCredit'), style: GsText.small.copyWith(fontSize: 11, color: tk.textMuted))),
    ]);
  }
}
