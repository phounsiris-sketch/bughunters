import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import 'ps_ui.dart';
import '../_contracts.dart';
import '../logic/court_logic.dart';
import '../logic/geo.dart';
import '../logic/market_logic.dart' show parseMoney;
import '../services/location.dart';
import 'map_picker.dart';

/// The courts the current group uses: its own groupCourts once it has them, else the directory courts it priced (js
/// rebuildGroupCache). Directory courts get `price` from group.courtPrices.
final groupCourtListProvider = Provider<List<CourtDoc>>((ref) {
  final gid = ref.watch(currentGroupIdProvider);
  final g = ref.watch(currentGroupProvider);
  final directory = ref.watch(courtsProvider).value ?? const <CourtDoc>[];
  if (gid == null) return directory;
  final own = ref.watch(groupCourtsProvider(gid)).value ?? const <CourtDoc>[];
  if (own.isNotEmpty) return own;
  final prices = g?.courtPrices ?? const <String, dynamic>{};
  return directory.where((c) => prices[c.id] != null).toList();
});

String _symbol(WidgetRef ref) => (ref.watch(currentGroupProvider)?.currency ?? Currency.lak).symbol;

String fmtMoney(num n, [String sym = '₭']) => '${n.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',')} $sym';

/// Exposed to P2 (session create / edit) and game-create: pick a court from the group's courts or the directory.
/// `CourtPicker(value: courtId, onChanged: (court) {...}, directory: false)`
class CourtPicker extends ConsumerWidget {
  const CourtPicker({super.key, this.value, required this.onChanged, this.directory = false, this.allowAdd = true});
  final String? value;
  final ValueChanged<CourtDoc> onChanged;

  /// true = the public directory (public games, invites), false = this group's courts
  final bool directory;
  final bool allowAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = directory ? (ref.watch(courtsProvider).value ?? const <CourtDoc>[]) : ref.watch(groupCourtListProvider);
    CourtDoc? c;
    for (final x in list) {
      if (x.id == value) c = x;
    }
    return _FieldBox(
      label: '${t('court')} *',
      text: c?.name ?? t('selectCourt'),
      muted: c == null,
      onTap: () async {
        final picked = await showCourtPicker(context, directory: directory, allowAdd: allowAdd);
        if (picked != null) onChanged(picked);
      },
    );
  }
}

/// A tappable field that looks like a `.form-select` (label above, value, chevron) and opens a picker sheet.
class _FieldBox extends StatelessWidget {
  const _FieldBox({required this.label, required this.text, required this.onTap, this.muted = false});
  final String label;
  final String text;
  final bool muted;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gs.groupGap),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(label, style: GsText.formLabel.copyWith(color: tk.textSecondary))),
        GsPressable(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            decoration: BoxDecoration(color: tk.inputBg, borderRadius: BorderRadius.circular(Gs.rInput), border: Border.all(color: tk.fieldBorder)),
            child: Row(children: [
              Expanded(child: Text(text, overflow: TextOverflow.ellipsis, style: GsText.input.copyWith(color: muted ? tk.textMuted : tk.text))),
              Transform.rotate(angle: 1.5708, child: GsIcon('chevron', size: 14, color: tk.textMuted)),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Nearest first when location is known, else A-Z (js _gameCourts)
List<CourtDoc> sortCourts(List<CourtDoc> list, LatLngPoint? here) {
  final l = [...list];
  if (here != null) {
    double d(CourtDoc c) => hasPin(c.lat, c.lng) ? distanceKm(here, LatLngPoint(c.lat!, c.lng!)) : 1e9;
    l.sort((a, b) => d(a).compareTo(d(b)));
  } else {
    l.sort((a, b) => a.name.compareTo(b.name));
  }
  return l;
}

Future<CourtDoc?> showCourtPicker(BuildContext context, {bool directory = false, bool allowAdd = true}) =>
    showSheet<CourtDoc>(context, (c) => _CourtPickerSheet(directory: directory, allowAdd: allowAdd));

class _CourtPickerSheet extends ConsumerStatefulWidget {
  const _CourtPickerSheet({required this.directory, required this.allowAdd});
  final bool directory;
  final bool allowAdd;
  @override
  ConsumerState<_CourtPickerSheet> createState() => _CourtPickerSheetState();
}

class _CourtPickerSheetState extends ConsumerState<_CourtPickerSheet> {
  LatLngPoint? here;
  String q = '';

  @override
  void initState() {
    super.initState();
    locateMe().then((p) {
      if (mounted) setState(() => here = p);
    });
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.directory ? (ref.watch(courtsProvider).value ?? const <CourtDoc>[]) : ref.watch(groupCourtListProvider);
    final key = q.trim().toLowerCase();
    final list = sortCourts(all, here).where((c) => key.isEmpty || '${c.name} ${c.location}'.toLowerCase().contains(key)).toList();
    final g = ref.watch(currentGroupProvider);
    final tk = AppTokens.of(context);
    final small = GsText.small.copyWith(color: tk.textMuted);
    return SizedBox(
      height: MediaQuery.of(context).size.height * .7,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.only(top: 4, bottom: 12), child: Text(t('selectCourt'), textAlign: TextAlign.center, style: GsText.sheetTitle.copyWith(color: tk.text))),
          PsSearchField(icon: 'search', hint: t('cmSearchPh'), onChanged: (v) => setState(() => q = v)),
          Expanded(
            child: list.isEmpty
                ? EmptyBox(t('noCourtsYet'), icon: 'shuttle')
                : ListView(children: [
                    for (var i = 0; i < list.length; i++)
                      PsRow(
                        last: i == list.length - 1,
                        onTap: () => Navigator.pop(context, list[i]),
                        child: Row(children: [
                          PsRoundIcon('pin', off: !hasPin(list[i].lat, list[i].lng)),
                          const SizedBox(width: 10),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(list[i].name, style: GsText.body.copyWith(fontSize: 15, fontWeight: FontWeight.w700, color: tk.text)),
                            if (list[i].location.isNotEmpty) Text(list[i].location, style: small),
                          ])),
                          Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                            if (here != null && hasPin(list[i].lat, list[i].lng)) Text(fmtKm(distanceKm(here!, LatLngPoint(list[i].lat!, list[i].lng!))), style: small),
                            if (!widget.directory) Text('${fmtMoney(list[i].priceFor(groupCourtPrices: g?.courtPrices))}/h', style: GsText.small.copyWith(fontWeight: FontWeight.w700, color: tk.accentText(Theme.of(context).brightness))),
                          ]),
                        ]),
                      ),
                  ]),
          ),
          if (widget.allowAdd)
            Padding(
              padding: const EdgeInsets.only(top: Gs.s2),
              child: GsButton(
                label: t('addCourt'),
                icon: 'plus',
                kind: GsButtonKind.secondary,
                onPressed: () async {
                  final c = await showCourtForm(context, directoryOnly: widget.directory);
                  if (c != null && context.mounted) Navigator.pop(context, c);
                },
              ),
            ),
          const SizedBox(height: 18),
        ]),
      ),
    );
  }
}

/// js showCourtModal. In a group: the group's own record in groupCourts (a directory court is copied in first).
/// [directoryOnly] (Public tab) or no group: the public directory court. Returns the saved court.
Future<CourtDoc?> showCourtForm(BuildContext context, {CourtDoc? court, bool directoryOnly = false, LatLngPoint? pin, String fillName = '', String fillLocation = ''}) =>
    showSheet<CourtDoc>(context, (c) => _CourtForm(court: court, directoryOnly: directoryOnly, pin: pin, fillName: fillName, fillLocation: fillLocation));

class _CourtForm extends ConsumerStatefulWidget {
  const _CourtForm({this.court, required this.directoryOnly, this.pin, this.fillName = '', this.fillLocation = ''});
  final CourtDoc? court;
  final bool directoryOnly;
  final LatLngPoint? pin;
  final String fillName;
  final String fillLocation;
  @override
  ConsumerState<_CourtForm> createState() => _CourtFormState();
}

class _CourtFormState extends ConsumerState<_CourtForm> {
  late final CourtDoc? c = widget.court;
  late final name = TextEditingController(text: c?.name ?? widget.fillName);
  late final price = TextEditingController(text: c == null ? '' : '${c!.priceFor(groupCourtPrices: ref.read(currentGroupProvider)?.courtPrices).round()}');
  late final count = TextEditingController(text: c != null && c!.raw['courtsCount'] != null ? '${c!.courtsCount}' : '');
  late final loc = TextEditingController(text: c?.location ?? widget.fillLocation);
  late final phone = TextEditingController(text: c?.phone ?? '');
  String labels = 'number';
  String open = '', close = '';
  bool aircon = false;
  bool share = false;
  LatLngPoint? pin;
  final List<PriceBand> bands = [];
  bool saving = false;

  bool get groupMode => ref.read(currentGroupIdProvider) != null && !widget.directoryOnly;
  bool get copying => groupMode && c != null && !c!.isGroupCourt;

  @override
  void initState() {
    super.initState();
    final x = c;
    if (x != null) {
      labels = courtLabelsMode(x);
      final h = parseHours(x);
      open = h.open;
      close = h.close;
      aircon = x.aircon;
      for (final b in x.priceBands) {
        bands.add(PriceBand(from: '${b['from']}', to: '${b['to']}', price: (b['price'] as num?)?.toDouble() ?? 0));
      }
      if (hasPin(x.lat, x.lng)) pin = LatLngPoint(x.lat!, x.lng!);
    }
    pin = widget.pin ?? pin;
  }

  Future<void> _time(bool isOpen) async {
    final cur = isOpen ? open : close;
    final p = cur.isEmpty ? const TimeOfDay(hour: 18, minute: 0) : TimeOfDay(hour: hm(cur) ~/ 60, minute: hm(cur) % 60);
    final r = await showTimePicker(context: context, initialTime: p);
    if (r != null) {
      final s = '${r.hour.toString().padLeft(2, '0')}:${r.minute.toString().padLeft(2, '0')}';
      setState(() => isOpen ? open = s : close = s);
    }
  }

  Future<void> _save() async {
    final repos = ref.read(reposProvider);
    final uid = ref.read(currentUidProvider) ?? '';
    final gid = ref.read(currentGroupIdProvider);
    final withPrice = groupMode || gid == null;
    final nm = name.text.trim();
    if (nm.isEmpty) return showToast(context, t('courtName'));
    final pr = parseMoney(price.text);
    if (withPrice && pr <= 0) return showToast(context, t('pricePerHour'));
    final n = int.tryParse(count.text.trim());
    if (n != null && (n < 1 || n > 30)) return showToast(context, '${t('numCourts')} 1–30');
    if (!timeRangeOk(open, close)) return showToast(context, t('timeRangeInvalid'));
    List<Map<String, dynamic>>? bandMaps;
    if (withPrice && !copying) {
      bandMaps = readBands(bands);
      if (bandMaps == null) return showToast(context, t('periodInvalid'));
    }
    final fields = courtFields(
      name: nm,
      location: loc.text,
      lat: pin?.lat,
      lng: pin?.lng,
      phone: phone.text.trim(),
      courtsCount: n,
      labels: labels,
      hours: fmtTimeRange(open, close),
      aircon: aircon,
      bands: bandMaps,
    );
    setState(() => saving = true);
    CourtDoc? saved;
    final ok = await runWrite(context, () async {
      if (groupMode) {
        final data = {...fields, 'price': pr};
        if (c != null && c!.isGroupCourt) {
          await repos.groupCourts.patch(c!.id, data);
          saved = CourtDoc(c!.id, {...c!.raw, ...data});
        } else if (c != null) {
          final cid = groupCourtId(gid!, c!.id);
          final full = {...data, 'groupId': gid, 'sourceId': c!.id, 'createdBy': uid, 'createdAt': nowMs()};
          await repos.groupCourts.putMap(cid, full);
          saved = CourtDoc(cid, full);
        } else {
          String? pub;
          if (share) {
            pub = await repos.courts.create({
              'name': nm, 'location': loc.text.trim(), 'lat': pin?.lat, 'lng': pin?.lng, 'phone': phone.text.trim().isEmpty ? null : phone.text.trim(),
              'courtsCount': n, 'courtLabels': labels, 'hours': fmtTimeRange(open, close), 'aircon': aircon, 'createdBy': uid, 'createdAt': FieldOp.serverTimestamp,
            });
          }
          final id = repos.groupCourts.newId();
          final full = {...data, 'groupId': gid, 'sourceId': pub, 'createdBy': uid, 'createdAt': nowMs()};
          await repos.groupCourts.putMap(id, full);
          saved = CourtDoc(id, full);
        }
      } else {
        final data = {...fields, if (gid == null) 'pricePerHour': pr};
        if (c != null) {
          await repos.courts.patch(c!.id, data);
          saved = CourtDoc(c!.id, {...c!.raw, ...data});
        } else {
          final full = {...data, 'createdBy': uid, 'createdAt': FieldOp.serverTimestamp};
          final id = await repos.courts.create(full);
          saved = CourtDoc(id, {...data, 'createdBy': uid});
        }
      }
    }, ok: '${t('save')} ✔');
    if (!mounted) return;
    setState(() => saving = false);
    if (ok) Navigator.pop(context, saved);
  }

  @override
  Widget build(BuildContext context) {
    final g = ref.watch(currentGroupProvider);
    final withPrice = groupMode || ref.read(currentGroupIdProvider) == null;
    final sym = _symbol(ref);
    final tk = AppTokens.of(context);
    return SizedBox(
      height: MediaQuery.of(context).size.height * .92,
      child: ListView(padding: const EdgeInsets.symmetric(horizontal: 18), children: [
        PsFormTitle(copying ? t('addToGroup') : t(c != null ? 'editCourt' : 'addCourt'), hint: groupMode ? t('courtGroupOnlyNote', {'group': g?.name ?? ''}) : null),
        GsInput(label: '${t('courtName')} *', controller: name),
        if (withPrice) GsInput(label: '${t('pricePerHour')} ($sym) *', controller: price, keyboardType: TextInputType.number),
        // css `.form-row`: how many courts, and are they numbered 1, 2, 3 or A, B, C
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: GsInput(label: t('numCourts'), controller: count, keyboardType: TextInputType.number)),
          const SizedBox(width: Gs.s3),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: Gs.groupGap),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(t('courtLabelsLabel'), style: GsText.formLabel.copyWith(color: tk.textSecondary))),
                GsSegmented<String>(options: const {'number': '1, 2, 3', 'letter': 'A, B, C'}, value: labels, onChanged: (v) => setState(() => labels = v)),
              ]),
            ),
          ),
        ]),
        const SizedBox(height: Gs.groupGap),
        PsMore(
          title: '${t('mapAndDetails')} (${t('optional')})',
          initiallyOpen: widget.pin != null,
          children: [
            MapPickerField(
              lat: pin?.lat,
              lng: pin?.lng,
              onPin: (p) => pin = p,
              onPlace: (n, a) {
                if (name.text.trim().isEmpty) name.text = n;
                if (loc.text.trim().isEmpty) loc.text = a;
              },
            ),
            GsInput(label: t('location'), hint: t('addressHint'), controller: loc),
            GsInput(label: t('phoneToBook'), controller: phone, keyboardType: TextInputType.phone, inputFormatters: [LengthLimitingTextInputFormatter(20)]),
            Row(children: [
              Expanded(child: GsButton(label: open.isEmpty ? t('timeFrom') : open, kind: GsButtonKind.secondary, icon: 'clock', onPressed: () => _time(true))),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('–', style: GsText.body.copyWith(color: tk.text))),
              Expanded(child: GsButton(label: close.isEmpty ? t('timeTo') : close, kind: GsButtonKind.secondary, icon: 'clock', onPressed: () => _time(false))),
            ]),
            PsSwitchRow(title: t('aircon'), value: aircon, onChanged: (v) => setState(() => aircon = v)),
          ],
        ),
        if (withPrice && !copying) ...[
          Text('${t('priceByTime')} (${t('optional')})', style: GsText.formLabel.copyWith(color: tk.textSecondary)),
          PsHint(t('priceByTimeHint')),
          const SizedBox(height: Gs.s2),
          for (var i = 0; i < bands.length; i++) _BandRow(key: ObjectKey(bands[i]), band: bands[i], onRemove: () => setState(() => bands.removeAt(i)), sym: sym),
          PsDashedAdd('+ ${t('addPeriod')}', muted: true, onTap: () => setState(() => bands.add(PriceBand()))),
          const SizedBox(height: Gs.groupGap),
        ],
        if (groupMode && c == null)
          PsSwitchRow(title: t('alsoPublicDirectory'), subtitle: t('alsoPublicDirectoryHint'), value: share, onChanged: (v) => setState(() => share = v)),
        const SizedBox(height: Gs.s3),
        GsButton(label: t('save'), loading: saving, onPressed: saving ? null : _save),
        const SizedBox(height: 24),
      ]),
    );
  }
}

class _BandRow extends StatefulWidget {
  const _BandRow({super.key, required this.band, required this.onRemove, required this.sym});
  final PriceBand band;
  final VoidCallback onRemove;
  final String sym;
  @override
  State<_BandRow> createState() => _BandRowState();
}

class _BandRowState extends State<_BandRow> {
  Future<void> _pick(bool from) async {
    final cur = from ? widget.band.from : widget.band.to;
    final r = await showTimePicker(
      context: context,
      initialTime: cur.isEmpty ? const TimeOfDay(hour: 13, minute: 0) : TimeOfDay(hour: hm(cur) ~/ 60, minute: hm(cur) % 60),
    );
    if (r == null) return;
    final s = '${r.hour.toString().padLeft(2, '0')}:${r.minute.toString().padLeft(2, '0')}';
    setState(() => from ? widget.band.from = s : widget.band.to = s);
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Gs.s2),
      child: Row(children: [
        Expanded(flex: 3, child: GsButton(size: GsButtonSize.small, label: widget.band.from.isEmpty ? t('timeFrom') : widget.band.from, kind: GsButtonKind.secondary, onPressed: () => _pick(true))),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Text('–', style: GsText.body.copyWith(color: tk.text))),
        Expanded(flex: 3, child: GsButton(size: GsButtonSize.small, label: widget.band.to.isEmpty ? t('timeTo') : widget.band.to, kind: GsButtonKind.secondary, onPressed: () => _pick(false))),
        const SizedBox(width: Gs.s2),
        Expanded(flex: 4, child: GsInput(group: false, initialValue: widget.band.price > 0 ? '${widget.band.price.round()}' : '', keyboardType: TextInputType.number, onChanged: (v) => widget.band.price = parseMoney(v), prefixText: widget.sym)),
        const SizedBox(width: Gs.s2),
        PsIconBtn('trash', danger: true, tooltip: t('removePhoto'), onTap: widget.onRemove),
      ]),
    );
  }
}

/// js _renderCourtsTab: the group's courts with price, edit and remove; add and "from directory". Embedded by P1 (Config > Courts).
class CourtsTab extends ConsumerWidget {
  const CourtsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final courts = ref.watch(groupCourtListProvider);
    final g = ref.watch(currentGroupProvider);
    final gid = ref.watch(currentGroupIdProvider);
    final edit = ref.watch(canProvider('editConfig'));
    final sym = _symbol(ref);
    final tk = AppTokens.of(context);
    final b = Theme.of(context).brightness;
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PsCardTitle(t('courts'), icon: 'shuttle'),
        if (gid != null) Padding(padding: const EdgeInsets.only(bottom: Gs.s3), child: Text(t('courtsGroupOwnHint'), style: GsText.body.copyWith(color: tk.textMuted))),
        if (courts.isEmpty) Padding(padding: const EdgeInsets.only(bottom: Gs.s3), child: Text(t('noCourtsYet'), style: GsText.body.copyWith(color: tk.textMuted))),
        for (var i = 0; i < courts.length; i++)
          Builder(builder: (_) {
            final c = courts[i];
            final sub = [
              if (c.location.isNotEmpty) c.location else if (!hasPin(c.lat, c.lng)) t('noPinYet'),
              if (courtNumbers(c.raw['courtsCount'] is num ? c.courtsCount : null, courtLabelsMode(c)).isNotEmpty) t('courtsN', {'n': courtNumbers(c.courtsCount, courtLabelsMode(c)).length}),
            ].join(' · ');
            return PsRow(
              onTap: edit ? () => showCourtForm(context, court: c) : null,
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.name, style: GsText.body.copyWith(fontSize: Gs.tMd, color: tk.text)),
                    if (sub.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Row(children: [
                          GsIcon('pin', size: 12, color: tk.textMuted),
                          const SizedBox(width: 4),
                          Expanded(child: Text(sub, style: GsText.small.copyWith(fontSize: 13, color: tk.textMuted))),
                        ]),
                      ),
                  ]),
                ),
                const SizedBox(width: Gs.s3),
                Text('${fmtMoney(c.priceFor(groupCourtPrices: g?.courtPrices), sym)}/h', style: GsText.body.copyWith(fontSize: Gs.tMd, fontWeight: FontWeight.w700, color: tk.okText(b))),
                if (edit) ...[
                  const SizedBox(width: Gs.s3),
                  PsIconBtn('edit', tooltip: t('edit'), onTap: () => showCourtForm(context, court: c)),
                  const SizedBox(width: Gs.s3),
                  PsIconBtn('trash', onTap: () => _remove(context, ref, c), tooltip: t(gid != null ? 'removeFromGroup' : 'delete'), danger: true),
                ],
              ]),
            );
          }),
        if (edit) ...[
          const SizedBox(height: Gs.s2),
          PsDashedAdd('+ ${t('addCourt')}', muted: true, onTap: () => showCourtForm(context)),
          if (gid != null) ...[
            const SizedBox(height: Gs.s3),
            PsDashedAdd(t('addFromDirectory'), icon: 'globe', muted: true, onTap: () => _fromDirectory(context, ref)),
          ],
        ],
      ]),
    );
  }

  Future<void> _remove(BuildContext context, WidgetRef ref, CourtDoc c) async {
    final repos = ref.read(reposProvider);
    final gid = ref.read(currentGroupIdProvider);
    final uid = ref.read(currentUidProvider) ?? '';
    final ok = await askSheet(context, gid != null ? t('removeFromGroupConfirm', {'name': c.name}) : '${t('delete')} ${c.name}?', danger: true, yes: t(gid != null ? 'removeFromGroup' : 'delete'));
    if (!ok || !context.mounted) return;
    await runWrite(context, () async {
      if (gid != null) {
        if (c.isGroupCourt) {
          await repos.groupCourts.remove(c.id);
        } else {
          await repos.groups.patch(gid, {'courtPrices.${c.id}': FieldOp.delete});
        }
      } else {
        await repos.trashDoc(kind: 'court', collection: 'courts', docId: c.id, label: c.name, deletedBy: uid);
      }
    }, ok: '${t(gid != null ? 'removeFromGroup' : 'delete')} ✔');
  }

  Future<void> _fromDirectory(BuildContext context, WidgetRef ref) async {
    final dir = ref.read(courtsProvider).value ?? const <CourtDoc>[];
    final gid = ref.read(currentGroupIdProvider);
    final mine = gid == null ? const <CourtDoc>[] : (ref.read(groupCourtsProvider(gid)).value ?? const <CourtDoc>[]);
    final list = notCopiedCourts(dir, mine);
    final picked = await showSheet<CourtDoc>(context, (c) => _DirectoryList(list));
    if (picked != null && context.mounted) await showCourtForm(context, court: picked);
  }
}

class _DirectoryList extends StatefulWidget {
  const _DirectoryList(this.list);
  final List<CourtDoc> list;
  @override
  State<_DirectoryList> createState() => _DirectoryListState();
}

class _DirectoryListState extends State<_DirectoryList> {
  LatLngPoint? here;
  @override
  void initState() {
    super.initState();
    locateMe().then((p) {
      if (mounted) setState(() => here = p);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = sortCourts(widget.list, here);
    final tk = AppTokens.of(context);
    return SizedBox(
      height: MediaQuery.of(context).size.height * .7,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(0, 4, 0, 12), child: Text(t('copyFromDirectoryHint'), textAlign: TextAlign.center, style: GsText.sheetBody.copyWith(color: tk.textMuted))),
          Expanded(
            child: l.isEmpty
                ? EmptyBox(t('directoryEmpty'))
                : ListView(children: [
                    for (var i = 0; i < l.length; i++)
                      PsRow(
                        last: i == l.length - 1,
                        onTap: () => Navigator.pop(context, l[i]),
                        child: Row(children: [
                          const PsRoundIcon('pin'),
                          const SizedBox(width: 10),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(l[i].name, style: GsText.body.copyWith(fontSize: 15, fontWeight: FontWeight.w700, color: tk.text)),
                            Text('${l[i].location}${here != null && hasPin(l[i].lat, l[i].lng) ? ' · ${fmtKm(distanceKm(here!, LatLngPoint(l[i].lat!, l[i].lng!)))}' : ''}', style: GsText.small.copyWith(color: tk.textMuted)),
                          ])),
                          GsIcon('plus', size: 18, color: tk.accent),
                        ]),
                      ),
                  ]),
          ),
        ]),
      ),
    );
  }
}

/// js _renderShuttleTab (Config > Cocks). Embedded by P1.
class ShuttleTab extends ConsumerWidget {
  const ShuttleTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gid = ref.watch(currentGroupIdProvider);
    final brands = gid == null ? const <ShuttlecockDoc>[] : (ref.watch(groupShuttlecocksProvider(gid)).value ?? const <ShuttlecockDoc>[]);
    final edit = ref.watch(canProvider('editConfig'));
    final sym = _symbol(ref);
    final tk = AppTokens.of(context);
    final b = Theme.of(context).brightness;
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PsCardTitle(t('shuttlecockBrands'), icon: 'shuttle'),
        if (brands.isEmpty) Padding(padding: const EdgeInsets.only(bottom: Gs.s3), child: Text(t('noData'), style: GsText.body.copyWith(color: tk.textMuted))),
        for (var i = 0; i < brands.length; i++)
          Builder(builder: (_) {
            final bd = brands[i];
            final s = shuttleOf(bd);
            return PsRow(
              last: i == brands.length - 1 && !edit,
              onTap: edit ? () => showShuttleForm(context, brand: bd) : null,
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.name, style: GsText.body.copyWith(fontSize: Gs.tMd, color: tk.text)),
                    Padding(padding: const EdgeInsets.only(top: 2), child: Text('${s.cocks} ${t('cocks')} / ${t('tube')} • ${fmtMoney(s.tube / s.cocks, sym)} / ${t('cock')}', style: GsText.small.copyWith(fontSize: 13, color: tk.textMuted))),
                  ]),
                ),
                const SizedBox(width: Gs.s3),
                Text('${fmtMoney(s.tube, sym)}/${t('tube')}', style: GsText.body.copyWith(fontWeight: FontWeight.w700, color: tk.okText(b))),
                if (edit) ...[
                  const SizedBox(width: Gs.s3),
                  PsIconBtn('edit', tooltip: t('edit'), onTap: () => showShuttleForm(context, brand: bd)),
                  const SizedBox(width: Gs.s3),
                  PsIconBtn('trash', tooltip: t('delete'), danger: true, onTap: () async {
                    final repos = ref.read(reposProvider);
                    final uid = ref.read(currentUidProvider) ?? '';
                    if (!await askSheet(context, '${t('delete')} ${s.name}?', danger: true, yes: t('delete'))) return;
                    if (!context.mounted) return;
                    await runWrite(context, () => repos.trashDoc(kind: 'shuttle', collection: 'shuttlecocks', docId: bd.id, label: s.name, deletedBy: uid, groupId: gid));
                  }),
                ],
              ]),
            );
          }),
        if (edit) ...[const SizedBox(height: Gs.s2), PsDashedAdd('+ ${t('addShuttlecockBrand')}', muted: true, onTap: () => showShuttleForm(context))],
      ]),
    );
  }
}

/// js showShuttleModal. Writes {name, pricePerTube, cocksPerTube, groupId, createdAt?} like the web.
Future<void> showShuttleForm(BuildContext context, {ShuttlecockDoc? brand}) => showSheet<void>(context, (c) => _ShuttleForm(brand: brand));

class _ShuttleForm extends ConsumerStatefulWidget {
  const _ShuttleForm({this.brand});
  final ShuttlecockDoc? brand;
  @override
  ConsumerState<_ShuttleForm> createState() => _ShuttleFormState();
}

class _ShuttleFormState extends ConsumerState<_ShuttleForm> {
  late final s = widget.brand == null ? null : shuttleOf(widget.brand!);
  late final name = TextEditingController(text: s?.name ?? '');
  late final price = TextEditingController(text: s == null ? '' : '${s!.tube.round()}');
  late final cocks = TextEditingController(text: '${s?.cocks ?? 12}');

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PsFormTitle(t(widget.brand != null ? 'editBrand' : 'addShuttlecockBrand')),
        GsInput(label: t('brandName'), controller: name),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: GsInput(label: '${t('pricePerTube')} (${_symbol(ref)})', controller: price, keyboardType: TextInputType.number)),
          const SizedBox(width: 12),
          Expanded(child: GsInput(label: t('cocksPerTube'), controller: cocks, keyboardType: TextInputType.number)),
        ]),
        const SizedBox(height: 16),
        GsButton(label: t('save'), onPressed: () async {
            final tube = parseMoney(price.text), n = int.tryParse(cocks.text.trim()) ?? 0;
            if (name.text.trim().isEmpty || tube <= 0 || n <= 0) return showToast(context, '${t('brandName')} & ${t('pricePerTube')}');
            final repos = ref.read(reposProvider);
            final gid = ref.read(currentGroupIdProvider);
            final data = {'name': name.text.trim(), 'pricePerTube': tube, 'cocksPerTube': n};
            final ok = await runWrite(
              context,
              () => widget.brand != null
                  ? repos.shuttlecocks.patch(widget.brand!.id, data)
                  : repos.shuttlecocks.create({...data, 'groupId': gid, 'createdAt': FieldOp.serverTimestamp}),
              ok: '${t('save')} ✔',
            );
            if (ok && context.mounted) Navigator.pop(context);
          }),
      ]),
    );
  }
}
