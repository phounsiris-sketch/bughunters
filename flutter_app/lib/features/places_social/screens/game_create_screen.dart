import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../../../core/ui/ui.dart';
import '../_contracts.dart';
import '../logic/dates.dart';
import '../logic/photo_logic.dart';
import '../logic/public_rules.dart';
import '../providers.dart';
import '../widgets/court_ui.dart';
import '../widgets/ps_ui.dart';
import 'public_screen.dart' show kPagePad;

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

    final tk = AppTokens.of(context);
    Widget label(String text) => Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(text, style: GsText.formLabel.copyWith(color: tk.textSecondary)));
    Widget seg(String value, List<String> opts, ValueChanged<String> on, String Function(String) text) => Padding(
          padding: const EdgeInsets.only(bottom: Gs.groupGap),
          child: GsChips(margin: EdgeInsets.zero, children: [for (final o in opts) GsChip(text(o), selected: value == o, onTap: () => setState(() => on(o)))]),
        );
    final cur = (ref.watch(currentGroupProvider)?.currency ?? Currency.lak).symbol;
    return ListView(padding: kPagePad, children: [
      PsBanner(t('publicGameBanner')),
      PsTitle(t('newPublicGame'), icon: 'plus'),
      GsCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: GsButton(
                label: fmtDate(date),
                icon: 'calendar',
                kind: GsButtonKind.secondary,
                onPressed: () async {
                  final d = await showDatePicker(context: context, initialDate: DateTime.parse(date), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 365)));
                  if (d != null) setState(() => date = todayIso(d));
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GsButton(
                label: time,
                icon: 'clock',
                kind: GsButtonKind.secondary,
                onPressed: () async {
                  final r = await showTimePicker(context: context, initialTime: TimeOfDay(hour: int.parse(time.substring(0, 2)), minute: int.parse(time.substring(3, 5))));
                  if (r != null) setState(() => time = '${r.hour.toString().padLeft(2, '0')}:${r.minute.toString().padLeft(2, '0')}');
                },
              ),
            ),
          ]),
          const SizedBox(height: Gs.groupGap),
          CourtPicker(value: court?.id, directory: true, onChanged: (c) => setState(() => court = c)),
          label('${t('slots')} *'),
          Align(alignment: Alignment.centerLeft, child: GsStepper(value: slots, min: 2, max: 24, onChanged: (v) => setState(() => slots = v))),
          PsHint(t('slotsHint')),
          const SizedBox(height: Gs.groupGap),
          label('${t('gameType')} *'),
          seg(gameType, const ['md', 'wd', 'xd', 'singles', 'any'], (v) => gameType = v, (x) => t('gameType_$x')),
          label('${t('playMode')} *'),
          seg(mode, const ['fun', 'exercise', 'competition'], (v) => mode = v, (x) => t('mode_$x')),
          PsHint('${t('modeHint_$mode')}${mode == 'competition' ? ' ${t('publicNoRating')}' : ''}', top: 0),
          const SizedBox(height: Gs.groupGap),
          GsInput(controller: price, keyboardType: TextInputType.number, onChanged: (_) => setState(() {}), label: '${t('pricePerPerson')} ($cur) *', hint: est > 0 ? '$est' : null),
          if (est > 0) Padding(padding: const EdgeInsets.only(bottom: Gs.groupGap), child: PsHint(t('priceEstimate', {'amount': fmtMoney(est)}), top: 0)),
          label(t('duration')),
          Align(
            alignment: Alignment.centerLeft,
            child: GsStepper(value: (duration * 2).round(), min: 2, max: 8, format: (v) => fmtHours(v / 2), onChanged: (v) => setState(() => duration = v / 2)),
          ),
          const SizedBox(height: Gs.groupGap),
          PsSwitchRow(title: t('iAmPlaying'), value: hostPlays, onChanged: isEdit ? null : (v) => setState(() => hostPlays = v)),
          const SizedBox(height: Gs.s2),
          label(t('levelRange')),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final isMin in [true, false])
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: isMin ? 8 : 0),
                  child: PsSelect<String>(
                    value: isMin ? levelMin : levelMax,
                    items: {'': t('anyLevel'), for (final l in Level.values) l.wire: '${l.short} · ${t('lvName_${l.wire}')}'},
                    onChanged: (v) => setState(() => isMin ? levelMin = v : levelMax = v),
                  ),
                ),
              ),
          ]),
          PsHint(t('levelSelfHint'), top: 6),
          const SizedBox(height: Gs.groupGap),
          Row(children: [
            if (photo != null) ClipRRect(borderRadius: BorderRadius.circular(Gs.rInput), child: Image.memory(photo!, width: 64, height: 64, fit: BoxFit.cover)) else GsImage(widget.editing?.photo, size: 64, placeholder: 'camera'),
            const SizedBox(width: 12),
            Expanded(
              child: GsButton(
                label: '${t('gamePhoto')} (${t('optional')})',
                icon: 'camera',
                kind: GsButtonKind.secondary,
                onPressed: () async {
                  final b = await pickPhoto();
                  if (b != null) setState(() => photo = b);
                },
              ),
            ),
          ]),
          if (!isEdit) ...[
            const SizedBox(height: Gs.groupGap),
            label(t('repeatLabel')),
            seg(repeat, const ['none', 'weekly'], (v) => repeat = v, (x) => t(x == 'weekly' ? 'repeatWeekly' : 'repeatNone')),
            if (repeat == 'weekly') Align(alignment: Alignment.centerLeft, child: GsStepper(value: repeatN, min: 2, max: 12, format: (v) => t('repeatTimes', {'n': v}), onChanged: (v) => setState(() => repeatN = v))),
          ],
          PsMore(
            title: t('moreDetails'),
            initiallyOpen: isEdit,
            children: [
              GsInput(label: t('gameTitle'), hint: t('gameTitleAuto'), controller: title, inputFormatters: [LengthLimitingTextInputFormatter(60)]),
              PsSwitchRow(title: t('dinnerAfterTag'), value: dinner, onChanged: (v) => setState(() => dinner = v)),
              GsInput(controller: note, label: t('note'), maxLines: 3, inputFormatters: [LengthLimitingTextInputFormatter(200)]),
            ],
          ),
        ]),
      ),
      GsCard(child: Text(t('gameSummary', {'n': slots, 'price': fmtMoney(_price > 0 ? _price : est), 'close': closeText()}), style: GsText.body.copyWith(color: tk.textSecondary))),
      GsButton(label: t(isEdit ? 'save' : 'postPublicly'), icon: isEdit ? 'check' : 'globe', loading: saving, onPressed: saving ? null : _submit),
      if (!isEdit) Padding(padding: const EdgeInsets.only(top: 10), child: Text(t('publicSafety'), textAlign: TextAlign.center, style: GsText.small.copyWith(color: tk.textMuted))),
    ]);
  }
}
