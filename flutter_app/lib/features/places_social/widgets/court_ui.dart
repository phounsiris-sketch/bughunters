import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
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
    return InkWell(
      onTap: () async {
        final picked = await showCourtPicker(context, directory: directory, allowAdd: allowAdd);
        if (picked != null) onChanged(picked);
      },
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(labelText: '${t('court')} *', suffixIcon: const Icon(Icons.arrow_drop_down)),
        child: Text(c?.name ?? t('selectCourt')),
      ),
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
    return SizedBox(
      height: MediaQuery.of(context).size.height * .7,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t('selectCourt'), style: Theme.of(context).textTheme.titleLarge),
          TextField(onChanged: (v) => setState(() => q = v), decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('cmSearchPh'))),
          Expanded(
            child: list.isEmpty
                ? EmptyBox(t('noCourtsYet'), icon: Icons.sports_tennis)
                : ListView(children: [
                    for (final c in list)
                      ListTile(
                        leading: const Icon(Icons.place_outlined),
                        title: Text(c.name),
                        subtitle: Text(c.location),
                        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                          if (here != null && hasPin(c.lat, c.lng)) Text(fmtKm(distanceKm(here!, LatLngPoint(c.lat!, c.lng!))), style: Theme.of(context).textTheme.bodySmall),
                          if (!widget.directory) Text('${fmtMoney(c.priceFor(groupCourtPrices: g?.courtPrices))}/h', style: Theme.of(context).textTheme.bodySmall),
                        ]),
                        onTap: () => Navigator.pop(context, c),
                      ),
                  ]),
          ),
          if (widget.allowAdd)
            OutlinedButton.icon(
              icon: const Icon(Icons.add),
              label: Text(t('addCourt')),
              onPressed: () async {
                final c = await showCourtForm(context, directoryOnly: widget.directory);
                if (c != null && context.mounted) Navigator.pop(context, c);
              },
            ),
          const SizedBox(height: 12),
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
    return SizedBox(
      height: MediaQuery.of(context).size.height * .92,
      child: ListView(padding: const EdgeInsets.symmetric(horizontal: 16), children: [
        Text(copying ? t('addToGroup') : t(c != null ? 'editCourt' : 'addCourt'), style: Theme.of(context).textTheme.titleLarge),
        if (groupMode) Padding(padding: const EdgeInsets.only(top: 6), child: Text(t('courtGroupOnlyNote', {'group': g?.name ?? ''}), style: Theme.of(context).textTheme.bodySmall)),
        const SizedBox(height: 10),
        TextField(controller: name, decoration: InputDecoration(labelText: '${t('courtName')} *')),
        if (withPrice) TextField(controller: price, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: '${t('pricePerHour')} ($sym) *')),
        Row(children: [
          Expanded(child: TextField(controller: count, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('numCourts')))),
          const SizedBox(width: 12),
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'number', label: Text('1, 2, 3')), ButtonSegment(value: 'letter', label: Text('A, B, C'))],
            selected: {labels},
            onSelectionChanged: (s) => setState(() => labels = s.first),
          ),
        ]),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text('${t('mapAndDetails')} (${t('optional')})'),
          initiallyExpanded: widget.pin != null,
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
            TextField(controller: loc, decoration: InputDecoration(labelText: t('location'), hintText: t('addressHint'))),
            TextField(controller: phone, keyboardType: TextInputType.phone, maxLength: 20, decoration: InputDecoration(labelText: t('phoneToBook'))),
            Row(children: [
              Expanded(child: OutlinedButton(onPressed: () => _time(true), child: Text(open.isEmpty ? t('timeFrom') : open))),
              const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('–')),
              Expanded(child: OutlinedButton(onPressed: () => _time(false), child: Text(close.isEmpty ? t('timeTo') : close))),
            ]),
            CheckboxListTile(contentPadding: EdgeInsets.zero, value: aircon, onChanged: (v) => setState(() => aircon = v ?? false), title: Text(t('aircon'))),
          ],
        ),
        if (withPrice && !copying) ...[
          Text('${t('priceByTime')} (${t('optional')})', style: Theme.of(context).textTheme.labelLarge),
          Text(t('priceByTimeHint'), style: Theme.of(context).textTheme.bodySmall),
          for (var i = 0; i < bands.length; i++) _BandRow(key: ObjectKey(bands[i]), band: bands[i], onRemove: () => setState(() => bands.removeAt(i)), sym: sym),
          TextButton.icon(onPressed: () => setState(() => bands.add(PriceBand())), icon: const Icon(Icons.add), label: Text(t('addPeriod'))),
        ],
        if (groupMode && c == null)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: share,
            onChanged: (v) => setState(() => share = v ?? false),
            title: Text(t('alsoPublicDirectory')),
            subtitle: Text(t('alsoPublicDirectoryHint')),
          ),
        const SizedBox(height: 12),
        FilledButton(onPressed: saving ? null : _save, child: Text(t('save'))),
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
  Widget build(BuildContext context) => Row(children: [
        TextButton(onPressed: () => _pick(true), child: Text(widget.band.from.isEmpty ? t('timeFrom') : widget.band.from)),
        const Text('–'),
        TextButton(onPressed: () => _pick(false), child: Text(widget.band.to.isEmpty ? t('timeTo') : widget.band.to)),
        Expanded(
          child: TextFormField(
            initialValue: widget.band.price > 0 ? '${widget.band.price.round()}' : '',
            keyboardType: TextInputType.number,
            onChanged: (v) => widget.band.price = parseMoney(v),
            decoration: InputDecoration(isDense: true, suffixText: widget.sym),
          ),
        ),
        IconButton(onPressed: widget.onRemove, icon: const Icon(Icons.delete_outline), tooltip: t('removePhoto')),
      ]);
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
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t('courts'), style: Theme.of(context).textTheme.titleMedium),
        if (gid != null) Text(t('courtsGroupOwnHint'), style: Theme.of(context).textTheme.bodySmall),
        if (courts.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(t('noCourtsYet'))),
        for (final c in courts)
          ListTile(
            contentPadding: EdgeInsets.zero,
            onTap: edit ? () => showCourtForm(context, court: c) : null,
            title: Text(c.name),
            subtitle: Text([
              if (c.location.isNotEmpty) c.location else if (!hasPin(c.lat, c.lng)) t('noPinYet'),
              if (courtNumbers(c.raw['courtsCount'] is num ? c.courtsCount : null, courtLabelsMode(c)).isNotEmpty)
                t('courtsN', {'n': courtNumbers(c.courtsCount, courtLabelsMode(c)).length}),
            ].join(' · ')),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('${fmtMoney(c.priceFor(groupCourtPrices: g?.courtPrices), sym)}/h'),
              if (edit) IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => showCourtForm(context, court: c)),
              if (edit) IconButton(icon: const Icon(Icons.delete_outline), tooltip: t(gid != null ? 'removeFromGroup' : 'delete'), onPressed: () => _remove(context, ref, c)),
            ]),
          ),
        if (edit) ...[
          OutlinedButton.icon(onPressed: () => showCourtForm(context), icon: const Icon(Icons.add), label: Text(t('addCourt'))),
          if (gid != null) OutlinedButton.icon(onPressed: () => _fromDirectory(context, ref), icon: const Icon(Icons.public), label: Text(t('addFromDirectory'))),
        ],
      ]),
    );
  }

  Future<void> _remove(BuildContext context, WidgetRef ref, CourtDoc c) async {
    final repos = ref.read(reposProvider);
    final gid = ref.read(currentGroupIdProvider);
    final uid = ref.read(currentUidProvider) ?? '';
    final ok = await askYes(context, gid != null ? t('removeFromGroupConfirm', {'name': c.name}) : '${t('delete')} ${c.name}?', danger: true, yes: t(gid != null ? 'removeFromGroup' : 'delete'));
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
    return SizedBox(
      height: MediaQuery.of(context).size.height * .7,
      child: Column(children: [
        Padding(padding: const EdgeInsets.all(12), child: Text(t('copyFromDirectoryHint'))),
        Expanded(
          child: l.isEmpty
              ? EmptyBox(t('directoryEmpty'))
              : ListView(children: [
                  for (final c in l)
                    ListTile(
                      leading: const Icon(Icons.sports_tennis),
                      title: Text(c.name),
                      subtitle: Text('${c.location}${here != null && hasPin(c.lat, c.lng) ? ' · ${fmtKm(distanceKm(here!, LatLngPoint(c.lat!, c.lng!)))}' : ''}'),
                      trailing: const Icon(Icons.add),
                      onTap: () => Navigator.pop(context, c),
                    ),
                ]),
        ),
      ]),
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
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t('shuttlecockBrands'), style: Theme.of(context).textTheme.titleMedium),
        if (brands.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(t('noData'))),
        for (final b in brands)
          Builder(builder: (_) {
            final s = shuttleOf(b);
            return ListTile(
              contentPadding: EdgeInsets.zero,
              onTap: edit ? () => showShuttleForm(context, brand: b) : null,
              title: Text(s.name),
              subtitle: Text('${s.cocks} ${t('cocks')} / ${t('tube')} • ${fmtMoney(s.tube / s.cocks, sym)} / ${t('cock')}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${fmtMoney(s.tube, sym)}/${t('tube')}'),
                if (edit) IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => showShuttleForm(context, brand: b)),
                if (edit)
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      final repos = ref.read(reposProvider);
                      final uid = ref.read(currentUidProvider) ?? '';
                      if (!await askYes(context, '${t('delete')} ${s.name}?', danger: true, yes: t('delete'))) return;
                      if (!context.mounted) return;
                      await runWrite(context, () => repos.trashDoc(kind: 'shuttle', collection: 'shuttlecocks', docId: b.id, label: s.name, deletedBy: uid, groupId: gid));
                    },
                  ),
              ]),
            );
          }),
        if (edit) OutlinedButton.icon(onPressed: () => showShuttleForm(context), icon: const Icon(Icons.add), label: Text(t('addShuttlecockBrand'))),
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
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t(widget.brand != null ? 'editBrand' : 'addShuttlecockBrand'), style: Theme.of(context).textTheme.titleLarge),
        TextField(controller: name, decoration: InputDecoration(labelText: t('brandName'))),
        Row(children: [
          Expanded(child: TextField(controller: price, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: '${t('pricePerTube')} (${_symbol(ref)})'))),
          const SizedBox(width: 12),
          Expanded(child: TextField(controller: cocks, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('cocksPerTube')))),
        ]),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () async {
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
          },
          child: Text(t('save')),
        ),
      ]),
    );
  }
}
