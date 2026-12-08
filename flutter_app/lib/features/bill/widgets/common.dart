// Bill package widgets, thin layers over core/ui (GsCard, GsAvatar, GsPill, GsSegmented, showGsSheet, GsEmpty ...).
// Only what the web builds from several parts lives here (person chip, calendar page, tracker, breadcrumb, session pill).
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/gs_text_util.dart';
import 'package:godsmash/core/ui/ui.dart';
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
    final photo = user?.avatarUrl;
    final data = photo == null ? null : (ImageDoc.isRef(photo) ? ref.watch(imageSourceProvider(photo)).value : photo);
    return GsAvatar(name: plainUserName(user), uid: uid, size: size, image: imageFromSource(data));
  }
}

/// Photo AND name together (the rule of ui.js personHtml). Plain = css `.person-chip` (avatar, 13/600 name);
/// a pick chip ([selected] not null) = css `.chip` with the avatar inside.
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
    final label = suffix == null ? name : '$name $suffix';
    final text = Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: GsText.seg.copyWith(color: selected == null ? k.text : (on ? Colors.white : k.textSecondary))));
    if (selected == null) {
      final plain = Row(mainAxisSize: MainAxisSize.min, children: [BillAvatar(uid, size: size), const SizedBox(width: 6), text]);
      return onTap == null ? plain : GsPressable(onTap: onTap, child: plain);
    }
    final body = AnimatedContainer(
      duration: Gs.dur,
      padding: EdgeInsets.fromLTRB(3, 3, on ? 10 : 12, 3),
      decoration: BoxDecoration(color: on ? k.primary : k.chipBg, borderRadius: BorderRadius.circular(Gs.rPill), border: Border.all(color: on ? k.primary : k.border, width: Gs.bw)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        BillAvatar(uid, size: size),
        const SizedBox(width: 6),
        if (on) ...[const GsIcon('check', size: 14, color: Colors.white), const SizedBox(width: 4)],
        text,
      ]),
    );
    return onTap == null ? body : GsPressable(onTap: onTap, child: body);
  }
}

/// css `.people-more`: the "+3" chip after the first few people
class MoreChip extends StatelessWidget {
  const MoreChip(this.n, {super.key});
  final int n;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Container(
      constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(color: k.chipBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: k.border, width: Gs.bw)),
      child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [Text('+$n', style: GsText.badge.copyWith(color: k.textSecondary))]),
    );
  }
}

/// css `.breadcrumb`: accent parents (tappable), the current page muted, a chevron between
class BillCrumb extends StatelessWidget {
  const BillCrumb(this.parents, this.current, {super.key});

  /// (label, onTap)
  final List<(String, VoidCallback?)> parents;
  final String current;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final b = Theme.of(context).brightness;
    Widget sep() => Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: GsIcon('chevron', size: 14, color: k.textDim));
    Widget crumb(String t, Color c, FontWeight w, VoidCallback? tap) {
      final txt = Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), child: Text(t, style: TextStyle(fontSize: Gs.tSm, fontWeight: w, color: c)));
      return tap == null ? txt : GsPressable(onTap: tap, child: txt);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: Gs.s3),
      child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
        for (final p in parents) ...[crumb(p.$1, k.accentText(b), FontWeight.w600, p.$2), sep()],
        crumb(current, k.textSecondary, FontWeight.w500, null),
      ]),
    );
  }
}

// ------------------------------------------------------------------ in-app sheets (never a system dialog)

/// The in-app confirmation sheet (js askConfirm): tinted circle icon (red trash / amber warning / teal question),
/// title, muted body, full-width main action and an outlined cancel. Resolves true on the main button, false otherwise.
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
  final r = await showGsSheet<bool>(
    context,
    builder: (ctx) {
      final k = AppTokens.of(ctx);
      final tone = danger ? k.red : k.accent;
      return GsSheet(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 60,
            height: 60,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: tone.withValues(alpha: .16)),
            child: GsIcon(danger ? 'trash' : 'question', size: 28, color: tone),
          ),
          const SizedBox(height: Gs.s3),
          Text(title, key: const ValueKey('confirmTitle'), textAlign: TextAlign.center, style: GsText.sheetTitle.copyWith(color: k.text)),
          if (big != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(big, textAlign: TextAlign.center, style: GsText.sheetBig.copyWith(color: k.accentText(Theme.of(ctx).brightness)))),
          if (detail != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(detail, textAlign: TextAlign.center, style: GsText.sheetBody.copyWith(color: k.textMuted))),
          if (body != null && body.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(body, textAlign: TextAlign.center, style: GsText.sheetBody.copyWith(color: k.textMuted))),
          const SizedBox(height: 18),
          KeyedSubtree(
            key: const ValueKey('confirmYes'),
            child: danger
                // css `.btn-danger` in a confirm sheet: solid red, white text
                ? GsPressable(
                    onTap: () => Navigator.of(ctx).pop(true),
                    semanticLabel: yes ?? t('confirm'),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: Gs.btnH),
                      width: double.infinity,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.all(Gs.s3),
                      decoration: BoxDecoration(color: k.red, borderRadius: BorderRadius.circular(Gs.rMd)),
                      child: Text(yes ?? t('confirm'), style: GsText.btn.copyWith(color: Colors.white)),
                    ),
                  )
                : GsButton(label: yes ?? t('confirm'), onPressed: () => Navigator.of(ctx).pop(true)),
          ),
          const SizedBox(height: Gs.formGap),
          KeyedSubtree(
            key: const ValueKey('confirmNo'),
            child: GsButton(label: no ?? t('cancel'), kind: GsButtonKind.ghost, onPressed: () => Navigator.of(ctx).pop(false)),
          ),
        ]),
      );
    },
  );
  return r ?? false;
}

/// A short message (js showToast)
void billToast(BuildContext context, String msg) => showGsToast(context, msg);

/// A message with an Undo button (js showUndoToast, 8 seconds)
void billUndoToast(BuildContext context, String msg, VoidCallback onUndo) => showGsToast(context, msg, undoLabel: t('undo'), onUndo: onUndo);

/// Turn what a write threw into a readable line (js _permError)
String billErrorText(Object e) {
  if (e is BillError) return t(e.key, e.args);
  if (isWriteRefused(e)) return writeRefusedText();
  final s = e.toString();
  if (s.contains('permission-denied')) return t('noPermission');
  if (s.contains('unavailable') || s.contains('deadline-exceeded')) return t('errOffline');
  if (s.contains('resource-exhausted')) return t('errQuota');
  if (s.contains('not-found')) return t('errGone');
  if (s.contains('unauthenticated')) return t('errSignIn');
  return t('errGeneric');
}

// ------------------------------------------------------------------ layout bits

/// css `.card` with an optional `.card-title` (accent, 12/700 upper) and its icon plate (teal gradient square, white glyph).
/// [icon] is a GsIcon name. [highlight] = the pay banner gradient.
/// A GsIcon name from a GsIcon name or a leftover Material [IconData] (call sites move to names as screens are restyled)
String billIcon(Object? i) {
  if (i is String) return i;
  if (i is IconData) {
    return switch (i) {
      Icons.sports_tennis => 'court',
      Icons.sports => 'shuttle',
      Icons.restaurant_outlined => 'dinner',
      Icons.percent => 'percent',
      Icons.calendar_today_outlined || Icons.event_note_outlined => 'calendar',
      Icons.people_outline || Icons.group_outlined => 'users',
      Icons.how_to_vote_outlined => 'vote',
      Icons.show_chart || Icons.bar_chart => 'chart',
      Icons.credit_card => 'card',
      Icons.person_off_outlined => 'noshow',
      Icons.help_outline => 'question',
      Icons.emoji_events_outlined => 'trophy',
      Icons.error_outline || Icons.block => 'warning',
      Icons.receipt_long_outlined => 'bill',
      Icons.check_circle_outline || Icons.check => 'check',
      Icons.calculate_outlined => 'calc',
      Icons.repeat => 'history',
      Icons.account_balance_wallet_outlined => 'wallet',
      Icons.schedule => 'clock',
      _ => 'other',
    };
  }
  return 'other';
}

class BillCard extends StatelessWidget {
  const BillCard({super.key, this.title, this.icon, required this.child, this.margin = const EdgeInsets.only(bottom: Gs.s3), this.highlight = false, this.trailing});
  final String? title;
  final Object? icon;
  final Widget child;
  final EdgeInsets margin;
  final bool highlight;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (title != null)
        Padding(
          padding: const EdgeInsets.only(bottom: Gs.s3),
          child: Row(children: [
            if (icon != null) ...[IconPlate(billIcon(icon)), const SizedBox(width: 10)],
            Expanded(child: GsSectionTitle(title!, card: false)),
            ?trailing,
          ]),
        ),
      child,
    ]);
    if (highlight) {
      // css `.your-part`: card with a 2 px accent border
      return Container(
        width: double.infinity,
        margin: margin,
        padding: const EdgeInsets.all(Gs.s4),
        decoration: BoxDecoration(color: k.card, borderRadius: BorderRadius.circular(Gs.rLg), border: Border.all(color: k.accent, width: Gs.bwStrong), boxShadow: k.cardShadow),
        child: body,
      );
    }
    return GsCard(margin: margin, child: body);
  }
}

/// css `.section-title` with its icon plate (a heading outside a card)
class BillSection extends StatelessWidget {
  const BillSection(this.text, this.icon, this.color, {super.key});
  final String text;
  final String icon;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 4, 2, Gs.s2),
        child: Row(children: [IconPlate(icon, size: 30, color: color), const SizedBox(width: 10), GsSectionTitle(text)]),
      );
}

/// The small rounded icon plate beside a card title (web `.ico-bx`): brand-tinted square, white glyph
class IconPlate extends StatelessWidget {
  const IconPlate(this.name, {super.key, this.size = 32, this.color});
  final String name;
  final double size;

  /// null = the brand teal; else a gradient of this colour (calendar green, clock red ...)
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: color == null ? [k.primaryLight, k.primary] : [Color.lerp(color, Colors.white, .22)!, color!]), borderRadius: BorderRadius.circular(size * .3)),
      child: GsIcon(name, size: size * .56, color: Colors.white),
    );
  }
}

/// css `.form-label` above a field (13/600 --text-secondary, margin-bottom 6)
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: GsText.formLabel.copyWith(color: AppTokens.of(context).textSecondary)));
}

/// css `.form-input` box (r10, --input-bg, 1px --control-border) with an optional leading icon plate; tap = [onTap]
class FieldBox extends StatelessWidget {
  const FieldBox({super.key, required this.child, this.leading, this.onTap});
  final Widget child;
  final Widget? leading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final box = Container(
      constraints: const BoxConstraints(minHeight: 46),
      padding: EdgeInsets.fromLTRB(leading == null ? Gs.s3 : 10, 6, Gs.s3, 6),
      decoration: BoxDecoration(color: k.inputBg, borderRadius: BorderRadius.circular(Gs.rInput), border: Border.all(color: k.controlBorder, width: Gs.bw)),
      child: Row(children: [if (leading != null) ...[leading!, const SizedBox(width: 10)], Expanded(child: child)]),
    );
    return onTap == null ? box : GsPressable(onTap: onTap, scale: 1, child: box);
  }
}

/// css `.seg` with optional wrapping: a --surface track (r12, 1px border, padding 4) of options that grow to fill a
/// row and wrap to the next; the active one is solid primary. Each option may carry a key (tests, tooltips).
class SegWrap<T> extends StatelessWidget {
  const SegWrap({super.key, required this.options, required this.value, required this.onChanged});

  /// (value, label, key)
  final List<(T, String, Key?)> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: k.border, width: Gs.bw)),
      child: Wrap(alignment: WrapAlignment.spaceEvenly, runSpacing: 4, spacing: 4, children: [
        for (final o in options)
          GsPressable(
            key: o.$3,
            onTap: () => onChanged(o.$1),
            semanticLabel: o.$2,
            child: AnimatedContainer(
              duration: Gs.dur,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(color: o.$1 == value ? k.primary : Colors.transparent, borderRadius: BorderRadius.circular(Gs.rSeg)),
              child: Text(o.$2, style: GsText.seg.copyWith(fontSize: Gs.tMd - 2, color: o.$1 == value ? Colors.white : k.textSecondary)),
            ),
          ),
      ]),
    );
  }
}

/// Session status pill (css `.status-pill` + st-*): solid tone, white 12/700 upper text
class StatusPill extends StatelessWidget {
  const StatusPill(this.text, this.color, {super.key, this.textColor, this.soft = false});
  final String text;
  final Color color;
  final Color? textColor;

  /// true = the tinted `.pill` look (16% of the tone, tone text) instead of the solid status pill
  final bool soft;

  @override
  Widget build(BuildContext context) {
    final lao = hasLao(text);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: soft ? color.withValues(alpha: .16) : color, borderRadius: BorderRadius.circular(Gs.rPill)),
      child: Text(lao ? text : text.toUpperCase(), maxLines: 1, style: (lao ? GsText.lao(GsText.pill) : GsText.pill).copyWith(color: soft ? (textColor ?? color) : (textColor ?? Colors.white))),
    );
  }
}

/// Colours of the session status pill (css st-upcoming ... st-settled): solid fill, white text
({Color bg, Color fg}) statusColors(AppTokens k, String key) => (
      bg: switch (key) {
        'upcoming' => k.stUpcoming,
        'costs' => k.stCosts,
        'unpaid' => k.stUnpaid,
        _ => k.stSettled,
      },
      fg: Colors.white,
    );

/// Segmented choice (css `.seg`), the core [GsSegmented]
class SegRow<T> extends StatelessWidget {
  const SegRow({super.key, required this.options, required this.value, required this.onChanged});
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => GsSegmented<T>(options: {for (final o in options) o.$1: o.$2}, value: value, onChanged: onChanged);
}

/// css `.session-tabs`: two equal 44 px tabs in a r14 surface track, active = solid primary, glyph + 14/700 label
class SessionTabs<T> extends StatelessWidget {
  const SessionTabs({super.key, required this.options, required this.value, required this.onChanged});

  /// (value, label, icon)
  final List<(T, String, String)> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rMenu), border: Border.all(color: k.border, width: Gs.bw)),
      child: Row(children: [
        for (final o in options) ...[
          if (o != options.first) const SizedBox(width: 4),
          Expanded(
            child: GsPressable(
              onTap: () => onChanged(o.$1),
              semanticLabel: o.$2,
              child: AnimatedContainer(
                duration: Gs.dur,
                constraints: const BoxConstraints(minHeight: 44),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: o.$1 == value ? k.primary : Colors.transparent, borderRadius: BorderRadius.circular(Gs.rInput)),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  GsIcon(o.$3, size: 18, color: o.$1 == value ? Colors.white : k.textSecondary),
                  const SizedBox(width: 6),
                  Text(o.$2, style: TextStyle(fontSize: Gs.tMd - 2, fontWeight: FontWeight.w700, color: o.$1 == value ? Colors.white : k.textSecondary)),
                ]),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}

/// css `.filter-bar .form-select`: a pill select, 150 px wide, 14 px text, padding 8 14, chevron on the right
class PillSelect extends StatelessWidget {
  const PillSelect({super.key, required this.value, required this.items, required this.onChanged, this.fieldKey});
  final String value;

  /// value -> label
  final Map<String, String> items;
  final ValueChanged<String> onChanged;

  /// the key of the dropdown itself (tests tap it)
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    OutlineInputBorder b(Color c) => OutlineInputBorder(borderRadius: BorderRadius.circular(Gs.rPill), borderSide: BorderSide(color: c, width: Gs.bw));
    return Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: 150,
        child: DropdownButtonFormField<String>(
          key: fieldKey,
          isExpanded: true,
          initialValue: value,
          icon: dropChevron(k.textSecondary),
          borderRadius: BorderRadius.circular(Gs.rMenu),
          dropdownColor: k.card,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: k.textMuted, fontSize: Gs.tMd - 1),
          decoration: InputDecoration(isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), border: b(k.controlBorder), enabledBorder: b(k.controlBorder), focusedBorder: b(k.primary)),
          items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => onChanged(v ?? ''),
        ),
      ),
    );
  }
}

/// The down chevron of a select or a fold (the web chevron turned 90 degrees); hidden from screen readers
Widget dropChevron(Color color) => ExcludeSemantics(child: Transform.rotate(angle: 1.5708, child: GsIcon('chevron', size: 16, color: color)));

/// A bare 36 px glyph button (minus / plus / close inside a row); [onTap] null = disabled
class MiniIconButton extends StatelessWidget {
  const MiniIconButton({super.key, required this.icon, required this.onTap, this.tooltip});
  final String icon;
  final VoidCallback? onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Tooltip(
      message: tooltip ?? '',
      child: GsPressable(
        onTap: onTap,
        semanticLabel: tooltip ?? icon,
        child: Opacity(opacity: onTap == null ? Gs.opDisabled : 1, child: SizedBox(width: 36, height: 36, child: Center(child: GsIcon(icon, size: 18, color: k.textSecondary)))),
      ),
    );
  }
}

/// A button wrapped in a keyed box so tests and callers can find it
Widget keyedBtn(String key, String label, VoidCallback? onTap, {GsButtonKind kind = GsButtonKind.primary, String? icon, bool expand = true}) =>
    KeyedSubtree(key: ValueKey(key), child: GsButton(label: label, kind: kind, icon: icon, expand: expand, onPressed: onTap));

/// A round 36 px icon button (css `.icon-btn`): edit = border, delete = red border
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({super.key, required this.icon, required this.onTap, this.tooltip, this.danger = false});
  final String icon;
  final VoidCallback onTap;
  final String? tooltip;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Tooltip(
      message: tooltip ?? '',
      child: GsPressable(
        onTap: onTap,
        semanticLabel: tooltip,
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: danger ? k.red.withValues(alpha: .12) : k.chipBg, border: Border.all(color: danger ? k.red : k.border, width: Gs.bw)),
          child: GsIcon(icon, size: 18, color: danger ? k.red : k.text),
        ),
      ),
    );
  }
}

/// css `.stat-bar`: a pill track (--chip-bg) with a fill; the default fill is the brand gradient
class BillBar extends StatelessWidget {
  const BillBar(this.value, {super.key, this.height = 8, this.color});
  final double value;
  final double height;

  /// null = the brand gradient (teal to blue)
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(Gs.rPill),
      child: Container(
        height: height,
        color: k.chipBg,
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(widthFactor: value.clamp(0, 1).toDouble(), child: DecoratedBox(decoration: BoxDecoration(color: color, gradient: color == null ? GsGradients.brand(k) : null), child: const SizedBox.expand())),
      ),
    );
  }
}

/// A colour dot of a chart legend
class LegendDot extends StatelessWidget {
  const LegendDot(this.color, {super.key, this.size = 10});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

/// css `.view-btn` pair (Last 30 days / History): pill-ish buttons with a glyph, active = solid primary
class ViewSwitch<T> extends StatelessWidget {
  const ViewSwitch({super.key, required this.options, required this.value, required this.onChanged});

  /// (value, label, icon)
  final List<(T, String, String)> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Row(children: [
      for (final o in options) ...[
        if (o != options.first) const SizedBox(width: Gs.s2),
        Expanded(
          child: GsPressable(
            onTap: () => onChanged(o.$1),
            child: AnimatedContainer(
              duration: Gs.dur,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
              decoration: BoxDecoration(
                color: o.$1 == value ? k.primary : k.card,
                borderRadius: BorderRadius.circular(Gs.rMd),
                border: Border.all(color: o.$1 == value ? k.primary : k.border, width: Gs.bw),
                boxShadow: k.cardShadow,
              ),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                GsIcon(o.$3, size: 18, color: o.$1 == value ? Colors.white : k.textSecondary),
                const SizedBox(width: 6),
                Flexible(child: Text(o.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: GsText.seg.copyWith(fontSize: Gs.tMd - 1, color: o.$1 == value ? Colors.white : k.textSecondary))),
              ]),
            ),
          ),
        ),
      ],
    ]);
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
        width: 60,
        decoration: BoxDecoration(color: k.surface, borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: k.border, width: Gs.bw)),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: double.infinity,
            color: k.primary,
            padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 6),
            child: Text('${monthShort(d.month - 1)} ${d.year}'.toUpperCase(), maxLines: 1, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: .4)),
          ),
          const SizedBox(height: 4),
          Text('${d.day}', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: k.text, height: 1)),
          Padding(padding: const EdgeInsets.only(top: 2, bottom: 4), child: Text(wd.toUpperCase(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: k.textMuted))),
        ]),
      ),
    );
  }
}

/// Plan, Play, Pay, Done (js trackerHtml, css `.trk`). [step] is 0..3: done = filled primary dot with a check,
/// current = accent ring with the number, later = border ring.
class TrackerBar extends StatelessWidget {
  const TrackerBar(this.step, {super.key});
  final int step;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    final b = Theme.of(context).brightness;
    final labels = [t('trkPlan'), t('trkPlay'), t('trkPay'), t('trkDone')];
    Widget dot(int i) {
      final done = i < step, cur = i == step;
      return Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: done ? k.primary : (cur ? k.card : null), border: Border.all(color: done ? k.primary : (cur ? k.accent : k.border), width: 2)),
        child: done ? const GsIcon('check', size: 14, color: Colors.white) : Text('${i + 1}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cur ? k.accentText(b) : k.textDim)),
      );
    }

    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < labels.length; i++) ...[
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 52),
          child: Column(children: [
            dot(i),
            const SizedBox(height: 4),
            Text(labels[i], style: TextStyle(fontSize: 12, fontWeight: i == step ? FontWeight.w700 : FontWeight.w400, color: i <= step ? k.text : k.textMuted)),
          ]),
        ),
        if (i < labels.length - 1) Expanded(child: Container(height: 2, margin: const EdgeInsets.only(top: 12), color: i < step ? k.primary : k.border)),
      ],
    ]);
  }
}

/// css `.delete-btn` as an icon: 40 px high, red outline, red trash glyph (pressed = red fill)
class DeleteIconButton extends StatelessWidget {
  const DeleteIconButton({super.key, required this.onTap, this.tooltip});
  final VoidCallback onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Tooltip(
      message: tooltip ?? '',
      child: GsPressable(
        onTap: onTap,
        semanticLabel: tooltip,
        child: Container(
          constraints: const BoxConstraints(minHeight: Gs.btnHSm, minWidth: 46),
          alignment: Alignment.center,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(Gs.rMd), border: Border.all(color: k.red, width: Gs.bw)),
          child: GsIcon('trash', size: 18, color: k.red),
        ),
      ),
    );
  }
}

/// icon + value, e.g. people 6/8 (js iconStatHtml). [icon] is a GsIcon name.
class IconStat extends StatelessWidget {
  const IconStat(this.icon, this.text, {super.key});
  final Object icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final k = AppTokens.of(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      GsIcon(billIcon(icon), size: 16, color: k.accent),
      const SizedBox(width: 4),
      Flexible(child: Text(text, style: TextStyle(color: k.accent, fontSize: Gs.tSm, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis)),
    ]);
  }
}

/// The empty, loading and error states every list needs ([icon] is a GsIcon name)
class StateMessage extends StatelessWidget {
  const StateMessage({super.key, required this.icon, required this.text, this.action});
  final Object icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => GsEmpty(icon: billIcon(icon), title: text.split('\n').first, text: text.contains('\n') ? text.substring(text.indexOf('\n') + 1) : null, action: action);
}

/// Async data with the three states (loading, error with retry, data)
Widget asyncBody<T>(AsyncValue<T> v, Widget Function(T) data, {VoidCallback? onRetry}) => v.when(
      data: data,
      loading: () => const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())),
      error: (e, _) => StateMessage(
        icon: 'warning',
        text: billErrorText(e),
        action: onRetry == null ? null : GsButton(label: billText('fl_bill_retry'), kind: GsButtonKind.secondary, expand: false, onPressed: onRetry),
      ),
    );
