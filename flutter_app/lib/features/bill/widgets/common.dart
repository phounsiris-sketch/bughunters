// TEMP until P0 core (P0b shared widgets): small widgets the bill screens need (avatar, person chip, confirm sheet,
// toast, card, pill, segmented row, money field, date tile, tracker). Integration may swap them for the P0b ones.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import '../_contracts.dart';
import '../bill_service.dart';
import '../logic/format.dart';
import '../state/bill_providers.dart';

/// Image of a data URL or an http address (an "img:" reference is resolved first, see [BillImage])
ImageProvider? imageFromSource(String? src) {
  if (src == null || src.isEmpty) return null;
  if (src.startsWith('data:')) {
    final i = src.indexOf(',');
    if (i < 0) return null;
    try {
      return MemoryImage(Uint8List.fromList(base64Decode(src.substring(i + 1))));
    } catch (_) {
      return null;
    }
  }
  if (src.startsWith('http://') || src.startsWith('https://')) return NetworkImage(src);
  return null;
}

/// A stored picture: "img:{id}", a data URL or an address. Tap opens it full screen when [zoom] is on.
class BillImage extends ConsumerWidget {
  const BillImage(this.src, {super.key, this.width, this.height, this.fit = BoxFit.cover, this.zoom = false, this.radius = 8});
  final String src;
  final double? width;
  final double? height;
  final BoxFit fit;
  final bool zoom;
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resolved = ref.watch(imageSourceProvider(src));
    final data = resolved.value;
    final provider = imageFromSource(data);
    final child = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: provider == null
          ? SizedBox(width: width, height: height, child: resolved.isLoading ? const Center(child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.image_not_supported_outlined))
          : Image(image: provider, width: width, height: height, fit: fit),
    );
    if (!zoom || provider == null) return child;
    return GestureDetector(onTap: () => showImageViewer(context, provider), child: child);
  }
}

/// Full-screen image (receipt, QR). Pinch to zoom, tap to close (js openImage).
void showImageViewer(BuildContext context, ImageProvider image) {
  showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (ctx) => GestureDetector(
      onTap: () => Navigator.of(ctx).pop(),
      child: Stack(children: [
        Positioned.fill(child: InteractiveViewer(child: Center(child: Image(image: image)))),
        Positioned(top: 32, right: 16, child: IconButton(icon: const Icon(Icons.close, color: Colors.white), tooltip: billText('fl_bill_close'), onPressed: () => Navigator.of(ctx).pop())),
      ]),
    ),
  );
}

/// Photo of a person, else a coloured initial (js avatarHtml)
class BillAvatar extends ConsumerWidget {
  const BillAvatar(this.uid, {super.key, this.size = 28});
  final String? uid;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(usersByIdProvider)[uid];
    final name = plainUserName(user);
    final photo = user?.avatarUrl;
    final initial = name.isEmpty ? '?' : String.fromCharCode(name.runes.first).toUpperCase();
    final fallback = CircleAvatar(
      radius: size / 2,
      backgroundColor: Color(colorFor(uid)),
      child: Text(initial, style: TextStyle(color: Colors.white, fontSize: size * .45, fontWeight: FontWeight.w700)),
    );
    if (photo == null) return fallback;
    final data = ImageDoc.isRef(photo) ? ref.watch(imageSourceProvider(photo)).value : photo;
    final provider = imageFromSource(data);
    if (provider == null) return fallback;
    return CircleAvatar(radius: size / 2, backgroundImage: provider, backgroundColor: Color(colorFor(uid)));
  }
}

/// Photo AND name together (the rule of ui.js personHtml)
class PersonChip extends ConsumerWidget {
  const PersonChip(this.uid, {super.key, this.size = 24, this.selected, this.onTap, this.suffix});
  final String? uid;
  final double size;

  /// null = a plain label; true / false = a pick chip
  final bool? selected;
  final VoidCallback? onTap;
  final String? suffix;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final name = plainUserName(ref.watch(usersByIdProvider)[uid]);
    final on = selected == true;
    final body = Container(
      padding: EdgeInsets.only(left: 4, right: 10, top: 4, bottom: 4),
      decoration: BoxDecoration(
        color: on ? k.primary.withValues(alpha: .18) : k.chipBg,
        borderRadius: BorderRadius.circular(Gs.rPill),
        border: Border.all(color: on ? k.primary : Colors.transparent),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        BillAvatar(uid, size: size),
        const SizedBox(width: 6),
        if (on) ...[Icon(Icons.check, size: 14, color: k.primary), const SizedBox(width: 2)],
        Flexible(child: Text(suffix == null ? name : '$name $suffix', overflow: TextOverflow.ellipsis, style: TextStyle(color: k.text, fontSize: Gs.tSm))),
      ]),
    );
    return onTap == null ? body : InkWell(borderRadius: BorderRadius.circular(Gs.rPill), onTap: onTap, child: body);
  }
}

// ------------------------------------------------------------------ in-app sheets (never a system dialog)

/// The in-app confirmation sheet (js askConfirm). Resolves true on the main button, false otherwise.
Future<bool> showConfirmSheet(
  BuildContext context, {
  required String title,
  String? detail,
  String? body,
  String? big,
  String? yes,
  String? no,
  bool danger = false,
}) async {
  final r = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      final k = AppTokens.of(ctx);
      return SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, key: const ValueKey('confirmTitle'), style: TextStyle(fontSize: Gs.tMd + 2, fontWeight: FontWeight.w700, color: k.text)),
            if (big != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(big, textAlign: TextAlign.center, style: TextStyle(fontSize: Gs.tXl, fontWeight: FontWeight.w800, color: k.accent))),
            if (detail != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(detail, style: TextStyle(color: k.textSecondary))),
            if (body != null && body.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(body, style: TextStyle(color: k.textSecondary))),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: OutlinedButton(key: const ValueKey('confirmNo'), onPressed: () => Navigator.of(ctx).pop(false), child: Text(no ?? t('cancel')))),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  key: const ValueKey('confirmYes'),
                  style: danger ? FilledButton.styleFrom(backgroundColor: k.red) : null,
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child: Text(yes ?? t('confirm')),
                ),
              ),
            ]),
          ]),
        ),
      );
    },
  );
  return r ?? false;
}

/// A short message (js showToast)
void billToast(BuildContext context, String msg) {
  final m = ScaffoldMessenger.maybeOf(context);
  m?.hideCurrentSnackBar();
  m?.showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 3)));
}

/// A message with an Undo button (js showUndoToast, 8 seconds)
void billUndoToast(BuildContext context, String msg, VoidCallback onUndo) {
  final m = ScaffoldMessenger.maybeOf(context);
  m?.hideCurrentSnackBar();
  m?.showSnackBar(SnackBar(
    content: Text(msg),
    behavior: SnackBarBehavior.floating,
    duration: const Duration(seconds: 8),
    action: SnackBarAction(label: t('undo'), onPressed: onUndo),
  ));
}

/// Turn what a write threw into a readable line (js _permError)
String billErrorText(Object e) {
  if (e is BillError) return t(e.key, e.args);
  final s = e.toString();
  if (s.contains('permission-denied')) return t('noPermission');
  if (s.contains('unavailable') || s.contains('deadline-exceeded')) return t('errOffline');
  if (s.contains('resource-exhausted')) return t('errQuota');
  if (s.contains('not-found')) return t('errGone');
  if (s.contains('unauthenticated')) return t('errSignIn');
  if (s.startsWith('BillWriteRefused') || s.startsWith('LiveWriteBlocked')) return billText('fl_bill_writesOff');
  return t('errGeneric');
}

// ------------------------------------------------------------------ layout bits

class BillCard extends StatelessWidget {
  const BillCard({super.key, this.title, this.icon, required this.child, this.margin = const EdgeInsets.only(bottom: 12), this.highlight = false});
  final String? title;
  final IconData? icon;
  final Widget child;
  final EdgeInsets margin;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Container(
      margin: margin,
      padding: const EdgeInsets.all(Gs.s4),
      decoration: BoxDecoration(
        color: highlight ? null : k.card,
        gradient: highlight ? k.payBannerBg : null,
        borderRadius: BorderRadius.circular(Gs.rLg),
        border: Border.all(color: k.border),
        boxShadow: k.cardShadow,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              if (icon != null) ...[Icon(icon, size: 16, color: k.textSecondary), const SizedBox(width: 6)],
              Expanded(child: Text(title!, style: TextStyle(fontWeight: FontWeight.w700, color: k.textSecondary, fontSize: Gs.tSm))),
            ]),
          ),
        child,
      ]),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.text, this.color, {super.key, this.textColor});
  final String text;
  final Color color;
  final Color? textColor;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: .18), borderRadius: BorderRadius.circular(Gs.rPill)),
        child: Text(text, style: TextStyle(color: textColor ?? color, fontSize: Gs.tXs, fontWeight: FontWeight.w700)),
      );
}

/// Colours of the session status pill (css st-upcoming ... st-settled)
({Color bg, Color fg}) statusColors(AppTokens k, String key) => switch (key) {
      'upcoming' => (bg: k.stUpcoming, fg: k.stUpcomingText),
      'costs' => (bg: k.stCosts, fg: k.stCostsText),
      'unpaid' => (bg: k.stUnpaid, fg: k.stUnpaidText),
      _ => (bg: k.stSettled, fg: k.stSettledText),
    };

/// Segmented choice (css .seg)
class SegRow<T> extends StatelessWidget {
  const SegRow({super.key, required this.options, required this.value, required this.onChanged});
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Container(
      decoration: BoxDecoration(color: k.inputBg, borderRadius: BorderRadius.circular(Gs.rMd)),
      padding: const EdgeInsets.all(3),
      child: Row(children: [
        for (final o in options)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(o.$1),
              child: AnimatedContainer(
                duration: Gs.durFast,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(color: o.$1 == value ? k.primary : Colors.transparent, borderRadius: BorderRadius.circular(Gs.rMd - 2)),
                child: Center(child: Text(o.$2, style: TextStyle(color: o.$1 == value ? Colors.white : k.textSecondary, fontWeight: FontWeight.w600, fontSize: Gs.tSm))),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Text field that shows thousands separators while typing (js moneyInput). [onChanged] gets the number.
class MoneyField extends StatefulWidget {
  const MoneyField({super.key, required this.value, required this.onChanged, this.label, this.fieldKey});
  final double value;
  final ValueChanged<double> onChanged;
  final String? label;
  final Key? fieldKey;

  @override
  State<MoneyField> createState() => _MoneyFieldState();
}

class _MoneyFieldState extends State<MoneyField> {
  late final TextEditingController _c = TextEditingController(text: widget.value > 0 ? groupThousands(widget.value) : '');

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        key: widget.fieldKey,
        controller: _c,
        keyboardType: TextInputType.number,
        inputFormatters: [_ThousandsFormatter()],
        decoration: InputDecoration(labelText: widget.label, hintText: '0'),
        onChanged: (v) => widget.onChanged(parseMoney(v.replaceAll(',', ''))),
      );
}

class _ThousandsFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue neu) {
    final digitsBefore = neu.text.substring(0, neu.selection.end.clamp(0, neu.text.length)).replaceAll(RegExp(r'[^0-9]'), '').length;
    final digits = neu.text.replaceAll(RegExp(r'[^0-9]'), '').replaceFirst(RegExp(r'^0+(?=\d)'), '');
    final formatted = digits.isEmpty ? '' : groupThousands(int.parse(digits));
    var pos = 0, seen = 0;
    while (pos < formatted.length && seen < digitsBefore) {
      if (RegExp(r'[0-9]').hasMatch(formatted[pos])) seen++;
      pos++;
    }
    return TextEditingValue(text: formatted, selection: TextSelection.collapsed(offset: pos));
  }
}

/// v288 calendar-page tile: month and year strip, big day, small weekday (js calPageHtml)
class DateTile extends StatelessWidget {
  const DateTile(this.iso, {super.key});
  final String iso;

  @override
  Widget build(BuildContext context) {
    final d = DateTime.tryParse('${iso}T00:00:00');
    if (d == null) return const SizedBox(width: 52);
    final k = AppTokens.of(context);
    final wd = weekdayShort(d.weekday % 7);
    return Semantics(
      label: '$wd ${fmtDate(iso)}',
      child: Container(
        width: 56,
        decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: k.border)),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: double.infinity, color: k.primary, padding: const EdgeInsets.symmetric(vertical: 2), child: Text('${monthShort(d.month - 1)} ${d.year}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700))),
          Text('${d.day}', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: k.text, height: 1.1)),
          Padding(padding: const EdgeInsets.only(bottom: 3), child: Text(wd, style: TextStyle(fontSize: 11, color: k.textMuted))),
        ]),
      ),
    );
  }
}

/// Plan, Play, Pay, Done (js trackerHtml). [step] is 0..3.
class TrackerBar extends StatelessWidget {
  const TrackerBar(this.step, {super.key});
  final int step;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final labels = [t('trkPlan'), t('trkPlay'), t('trkPay'), t('trkDone')];
    return Row(children: [
      for (var i = 0; i < labels.length; i++) ...[
        Column(children: [
          CircleAvatar(
            radius: 11,
            backgroundColor: i <= step ? k.primary : k.chipBg,
            child: i < step ? const Icon(Icons.check, size: 13, color: Colors.white) : Text('${i + 1}', style: TextStyle(fontSize: 11, color: i == step ? Colors.white : k.textMuted)),
          ),
          const SizedBox(height: 2),
          Text(labels[i], style: TextStyle(fontSize: 11, color: i == step ? k.text : k.textMuted)),
        ]),
        if (i < labels.length - 1) Expanded(child: Container(height: 2, margin: const EdgeInsets.only(bottom: 14, left: 4, right: 4), color: i < step ? k.primary : k.border)),
      ],
    ]);
  }
}

/// icon + value, e.g. people 6/8 (js iconStatHtml)
class IconStat extends StatelessWidget {
  const IconStat(this.icon, this.text, {super.key});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 15, color: k.textSecondary), const SizedBox(width: 4), Flexible(child: Text(text, style: TextStyle(color: k.textSecondary, fontSize: Gs.tSm), overflow: TextOverflow.ellipsis))]);
  }
}

/// The empty, loading and error states every list needs
class StateMessage extends StatelessWidget {
  const StateMessage({super.key, required this.icon, required this.text, this.action});
  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 44, color: k.textMuted),
        const SizedBox(height: 8),
        Text(text, textAlign: TextAlign.center, style: TextStyle(color: k.textSecondary)),
        if (action != null) Padding(padding: const EdgeInsets.only(top: 12), child: action),
      ]),
    );
  }
}

/// Async data with the three states (loading, error with retry, data)
Widget asyncBody<T>(AsyncValue<T> v, Widget Function(T) data, {VoidCallback? onRetry}) => v.when(
      data: data,
      loading: () => const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())),
      error: (e, _) => StateMessage(icon: Icons.error_outline, text: billErrorText(e), action: onRetry == null ? null : OutlinedButton(onPressed: onRetry, child: Text(billText('fl_bill_retry')))),
    );
