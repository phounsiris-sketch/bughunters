import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../_contracts.dart';
import '../logic/dates.dart';
import '../logic/photo_logic.dart';
import '../logic/public_rules.dart';
import '../providers.dart';
import '../widgets/court_ui.dart';

/// New public game, or edit when [editing] is given (js loadGameCreate / renderGameForm / submitGame). Route /game-create.
class GameCreateScreen extends ConsumerStatefulWidget {
  const GameCreateScreen({super.key, this.editing});
  final OpenGameDoc? editing;
  @override
  ConsumerState<GameCreateScreen> createState() => _GameCreateScreenState();
}

class _GameCreateScreenState extends ConsumerState<GameCreateScreen> {
  late String date = widget.editing?.date ?? todayIso(DateTime.now().add(const Duration(days: 1)));
  late String time = widget.editing?.time ?? (ref.read(currentGroupProvider)?.usualTime.isNotEmpty == true ? ref.read(currentGroupProvider)!.usualTime : '18:00');
  late double duration = widget.editing?.duration ?? 2;
  late int slots = widget.editing?.slots ?? 4;
  late bool hostPlays = widget.editing == null ? true : widget.editing!.players.contains(widget.editing!.hostId);
  late String gameType = widget.editing?.gameType.wire ?? 'md';
  late String mode = widget.editing?.mode.wire ?? 'fun';
  late String levelMin = widget.editing?.levelMin?.wire ?? '';
  late String levelMax = widget.editing?.levelMax?.wire ?? '';
  late final price = TextEditingController(text: widget.editing == null || widget.editing!.price == 0 ? '' : '${widget.editing!.price.round()}');
  late bool dinner = widget.editing?.dinner ?? false;
  late final note = TextEditingController(text: widget.editing?.note ?? '');
  late final title = TextEditingController(text: widget.editing?.title ?? '');
  String repeat = 'none';
  int repeatN = 4;
  CourtDoc? court;
  Uint8List? photo;
  bool saving = false;

  bool get isEdit => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    if (e != null) {
      // the court doc arrives from the directory provider; set it once it is there
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final c in ref.read(courtsProvider).value ?? const <CourtDoc>[]) {
          if (c.id == e.courtId) setState(() => court = c);
        }
      });
    }
  }

  double get _price => double.tryParse(price.text.replaceAll(RegExp(r'\D'), '')) ?? 0;

  int _est() {
    final c = court;
    if (c == null) return 0;
    final p = c.priceFor(groupCourtPrices: ref.read(currentGroupProvider)?.courtPrices);
    return p > 0 ? ((p * duration / slots) / 1000).ceil() * 1000 : 0;
  }

  Future<void> _submit() async {
    final c = court;
    final start = gameStartMs(date, time);
    if (c == null) return showToast(context, t('selectCourt'));
    if (start == 0 || start < nowMs() + 2 * 3600000) return showToast(context, t('gameTooSoon'));
    final p = _price == 0 && price.text.isEmpty ? _est().toDouble() : _price;
    if (p < 0) return showToast(context, t('pricePerPerson'));
    final repos = ref.read(reposProvider), uid = ref.read(currentUidProvider) ?? '';
    final photos = ref.read(photoServiceProvider);
    final grp = ref.read(currentGroupProvider);
    final ttl = title.text.trim().isEmpty ? '${t('gameType_$gameType')} · ${c.name}' : title.text.trim();
    setState(() => saving = true);
    final ok = await runWrite(context, () async {
      String? photoRef;
      if (photo != null) photoRef = await photos.put(uid, PhotoKind.game, photo!);
      final now = nowMs();
      final e = widget.editing;
      if (e != null) {
        await repos.openGames.patch(e.id, {
          'title': ttl, 'date': date, 'time': time, 'duration': duration, 'courtId': c.id, 'courtName': c.name, 'slots': slots,
          'gameType': gameType, 'mode': mode, 'levelMin': levelMin.isEmpty ? null : levelMin, 'levelMax': levelMax.isEmpty ? null : levelMax,
          'price': p, 'dinner': dinner, 'note': note.text.trim(), 'closesAt': defaultCloseAt(date, time, now),
          'photo': ?photoRef,
        });
        if (photoRef != null) await photos.discard(garbageOnReplace(e.photo, photoRef));
        return;
      }
      final weeks = repeat == 'weekly' ? repeatN.clamp(2, 12) : 1;
      final series = weeks > 1 ? 's${now.toRadixString(36)}' : null;
      final city = ref.read(publicCityProvider) != 'all' ? ref.read(publicCityProvider) : (grp?.city.isNotEmpty == true ? grp!.city : 'Vientiane');
      final dates = seriesDates(date, weeks);
      for (var k = 0; k < dates.length; k++) {
        final data = newGameData(
          hostId: uid, title: ttl, date: dates[k], time: time, duration: duration, courtId: c.id, courtName: c.name, city: city, slots: slots,
          hostPlays: hostPlays, gameType: gameType, mode: mode, levelMin: levelMin, levelMax: levelMax, price: p,
          currency: (grp?.currency ?? Currency.lak).wire, dinner: dinner, note: note.text, nowMs: now, photoRef: photoRef, seriesId: series,
        );
        // the first one closes one day from now, later ones from their own start (js defaultCloseAt(.., k ? 0 : now))
        data['closesAt'] = defaultCloseAt(dates[k], time, k == 0 ? now : 0);
        await repos.openGames.create(data);
      }
    }, ok: '${isEdit ? t('save') : t('gamePosted')} ✔');
    if (!mounted) return;
    setState(() => saving = false);
    if (ok) context.go(Routes.publicPath(tab: 'games'));
  }

  @override
  Widget build(BuildContext context) {
    final est = _est();
    final close = defaultCloseAt(date, time, nowMs());
    String closeText() {
      if (close == 0) return '';
      final d = DateTime.fromMillisecondsSinceEpoch(close + bkkMs, isUtc: true);
      return '${fmtDate(d.toIso8601String().substring(0, 10))} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    }

    Widget seg(String value, List<String> opts, ValueChanged<String> on, String Function(String) label) => Wrap(spacing: 6, runSpacing: 4, children: [
          for (final o in opts) ChoiceChip(label: Text(label(o)), selected: value == o, onSelected: (_) => setState(() => on(o))),
        ]);
    Widget stepper(String text, VoidCallback minus, VoidCallback plus) => Row(children: [
          IconButton.outlined(onPressed: () => setState(minus), icon: const Icon(Icons.remove)),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Text(text, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18))),
          IconButton.outlined(onPressed: () => setState(plus), icon: const Icon(Icons.add)),
        ]);
    return Scaffold(
      appBar: AppBar(title: Text(t('newPublicGame')), leading: BackButton(onPressed: () => context.canPop() ? context.pop() : context.go(Routes.publicPath()))),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.calendar_today, size: 16),
              label: Text(fmtDate(date)),
              onPressed: () async {
                final d = await showDatePicker(context: context, initialDate: DateTime.parse(date), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
                if (d != null) setState(() => date = todayIso(d));
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              icon: const Icon(Icons.schedule, size: 16),
              label: Text(time),
              onPressed: () async {
                final r = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(time.substring(0, 2)), minute: int.parse(time.substring(3, 5))));
                if (r != null) setState(() => time = '${r.hour.toString().padLeft(2, '0')}:${r.minute.toString().padLeft(2, '0')}');
              },
            ),
          ),
        ]),
        const SizedBox(height: 12),
        CourtPicker(value: court?.id, directory: true, onChanged: (c) => setState(() => court = c)),
        const SizedBox(height: 12),
        Text('${t('slots')} *', style: Theme.of(context).textTheme.labelLarge),
        stepper('$slots', () => slots = slots > 2 ? slots - 1 : 2, () => slots = slots < 24 ? slots + 1 : 24),
        Text(t('slotsHint'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        Text('${t('gameType')} *', style: Theme.of(context).textTheme.labelLarge),
        seg(gameType, const ['md', 'wd', 'xd', 'singles', 'any'], (v) => gameType = v, (x) => t('gameType_$x')),
        const SizedBox(height: 12),
        Text('${t('playMode')} *', style: Theme.of(context).textTheme.labelLarge),
        seg(mode, const ['fun', 'exercise', 'competition'], (v) => mode = v, (x) => t('mode_$x')),
        Text('${t('modeHint_$mode')}${mode == 'competition' ? ' ${t('publicNoRating')}' : ''}', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        TextField(
          controller: price,
          keyboardType: TextInputType.number,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: '${t('pricePerPerson')} (${(ref.watch(currentGroupProvider)?.currency ?? Currency.lak).symbol}) *', hintText: est > 0 ? '$est' : null, helperText: est > 0 ? t('priceEstimate', {'amount': fmtMoney(est)}) : null),
        ),
        const SizedBox(height: 12),
        Text(t('duration'), style: Theme.of(context).textTheme.labelLarge),
        stepper(fmtHours(duration), () => duration = duration > 1 ? duration - 0.5 : 1, () => duration = duration < 4 ? duration + 0.5 : 4),
        CheckboxListTile(contentPadding: EdgeInsets.zero, value: hostPlays, onChanged: isEdit ? null : (v) => setState(() => hostPlays = v ?? true), title: Text(t('iAmPlaying'))),
        Text(t('levelRange'), style: Theme.of(context).textTheme.labelLarge),
        Row(children: [
          for (final isMin in [true, false])
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: isMin ? 8 : 0),
                child: DropdownButtonFormField<String>(
                  initialValue: isMin ? levelMin : levelMax,
                  isExpanded: true,
                  items: [DropdownMenuItem(value: '', child: Text(t('anyLevel'))), for (final l in Level.values) DropdownMenuItem(value: l.wire, child: Text('${l.short} · ${t('lvName_${l.wire}')}', overflow: TextOverflow.ellipsis))],
                  onChanged: (v) => setState(() => isMin ? levelMin = v ?? '' : levelMax = v ?? ''),
                ),
              ),
            ),
        ]),
        Text(t('levelSelfHint'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        Row(children: [
          if (photo != null) ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(photo!, width: 64, height: 64, fit: BoxFit.cover)) else GsImage(widget.editing?.photo, size: 64, placeholder: Icons.photo_camera_outlined),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.photo_camera_outlined, size: 16),
            label: Text('${t('gamePhoto')} (${t('optional')})'),
            onPressed: () async {
              final b = await pickPhoto();
              if (b != null) setState(() => photo = b);
            },
          ),
        ]),
        if (!isEdit) ...[
          const SizedBox(height: 12),
          Text(t('repeatLabel'), style: Theme.of(context).textTheme.labelLarge),
          seg(repeat, const ['none', 'weekly'], (v) => repeat = v, (x) => t(x == 'weekly' ? 'repeatWeekly' : 'repeatNone')),
          if (repeat == 'weekly') stepper(t('repeatTimes', {'n': repeatN}), () => repeatN = repeatN > 2 ? repeatN - 1 : 2, () => repeatN = repeatN < 12 ? repeatN + 1 : 12),
        ],
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          initiallyExpanded: isEdit,
          title: Text(t('moreDetails')),
          children: [
            TextField(controller: title, maxLength: 60, decoration: InputDecoration(labelText: t('gameTitle'), hintText: t('gameTitleAuto'))),
            CheckboxListTile(contentPadding: EdgeInsets.zero, value: dinner, onChanged: (v) => setState(() => dinner = v ?? false), title: Text(t('dinnerAfterTag'))),
            TextField(controller: note, maxLength: 200, minLines: 2, maxLines: 3, decoration: InputDecoration(labelText: t('note'))),
          ],
        ),
        GsCard(child: Text(t('gameSummary', {'n': slots, 'price': fmtMoney(_price > 0 ? _price : est), 'close': closeText()}))),
        const SizedBox(height: 8),
        FilledButton.icon(onPressed: saving ? null : _submit, icon: Icon(isEdit ? Icons.check : Icons.public), label: Text(t(isEdit ? 'save' : 'postPublicly'))),
        if (!isEdit) Padding(padding: const EdgeInsets.only(top: 8), child: Text(t('publicSafety'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall)),
        const SizedBox(height: 40),
      ]),
    );
  }
}
