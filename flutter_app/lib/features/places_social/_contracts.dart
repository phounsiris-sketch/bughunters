// TEMP until P0 core: small UI helpers and providers that P0b (shared widgets) and the data layer will own.
// Everything here is placed in one file so P0 can lift it out: toast, confirm sheet, avatar/image widget, "now",
// photo service provider. Nothing in lib/core is edited.
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import '../../core/ui/ui.dart';
import 'services/photo_service.dart';

int nowMs() => DateTime.now().millisecondsSinceEpoch;

String todayIso([DateTime? d]) {
  final n = d ?? DateTime.now();
  return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
}

/// js showToast (shared copy in core)
void showToast(BuildContext context, String message) => gsToast(context, message);

/// Message for a failed action: a refused live write says so plainly, rules refusals are shown as the web `_permError`.
String errorText(Object e) {
  if (isWriteRefused(e)) return writeRefusedText();
  final s = '$e';
  return s.contains('permission-denied') ? t('noPermission') : s.replaceFirst('Exception: ', '');
}

/// Run a write; show the toast on success or the error text on failure. Returns true on success.
Future<bool> runWrite(BuildContext context, Future<void> Function() job, {String? ok}) async {
  try {
    await job();
    if (context.mounted && ok != null) showToast(context, ok);
    return true;
  } catch (e) {
    if (context.mounted) showToast(context, errorText(e));
    return false;
  }
}

final photoServiceProvider = Provider<PhotoService>((ref) => PhotoService(store: InlineImageStore(ref.watch(reposProvider))));

/// Pick from camera or gallery; raw bytes (compression happens in PhotoService). requestFullMetadata false keeps the
/// picker from asking for the location permission.
Future<Uint8List?> pickPhoto({bool camera = false}) async {
  final x = await ImagePicker().pickImage(source: camera ? ImageSource.camera : ImageSource.gallery, requestFullMetadata: false);
  return x?.readAsBytes();
}

/// Shows an "img:ID" reference, a data URL, or an https address. Missing = a placeholder icon.
class GsImage extends ConsumerStatefulWidget {
  const GsImage(this.refOrUrl, {super.key, this.size, this.width, this.height, this.fit = BoxFit.cover, this.radius = Gs.rInput, this.placeholder});
  final String? refOrUrl;
  final double? size;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double radius;
  /// GsIcon name
  final String? placeholder;

  @override
  ConsumerState<GsImage> createState() => _GsImageState();
}

class _GsImageState extends ConsumerState<GsImage> {
  Future<Uint8List?>? _bytes;
  String? _for;

  Future<Uint8List?> _load(String v) async {
    if (v.startsWith('img:')) return ref.read(photoServiceProvider).store.load(v);
    return decodeDataUrl(v);
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.refOrUrl;
    final w = widget.width ?? widget.size, h = widget.height ?? widget.size;
    Widget box(Widget child) => ClipRRect(borderRadius: BorderRadius.circular(widget.radius), child: SizedBox(width: w, height: h, child: child));
    final tk = AppTokens.of(context);
    final ph = box(ColoredBox(
      color: tk.surface,
      child: Center(child: GsIcon(widget.placeholder ?? 'camera', size: (w ?? 40) / 2.2, color: tk.textMuted)),
    ));
    if (v == null || v.isEmpty) return ph;
    if (v.startsWith('https://')) return box(Image.network(v, fit: widget.fit, errorBuilder: (_, _, _) => ph));
    if (_for != v) {
      _for = v;
      _bytes = _load(v);
    }
    return FutureBuilder<Uint8List?>(
      future: _bytes,
      builder: (c, s) => s.data == null ? ph : box(Image.memory(s.data!, fit: widget.fit, gaplessPlayback: true)),
    );
  }
}

/// Small round person picture + name (web personHtml)
class PersonLine extends ConsumerWidget {
  const PersonLine(this.uid, {super.key, this.size = 28, this.suffix, this.onTap});
  final String uid;
  final double size;
  final String? suffix;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = ref.watch(usersByIdProvider)[uid];
    final name = u == null ? '?' : (u.name.isEmpty ? '?' : u.name);
    final tk = AppTokens.of(context);
    final hasPhoto = u != null && (u.avatarUrl ?? '').isNotEmpty;
    final face = hasPhoto ? GsImage(u.avatarUrl, size: size, radius: size / 2, placeholder: 'user') : GsAvatar(name: name, uid: uid, size: size);
    return GsPressable(
      onTap: onTap,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        face,
        const SizedBox(width: 6),
        Flexible(child: Text(suffix == null ? name : '$name · $suffix', overflow: TextOverflow.ellipsis, style: GsText.body.copyWith(color: tk.text))),
      ]),
    );
  }
}

/// Empty state: a Solar glyph (GsIcon name), a line and an optional action (core GsEmpty)
class EmptyBox extends StatelessWidget {
  const EmptyBox(this.text, {super.key, this.icon = 'other', this.action});
  final String text;
  final String icon;
  final Widget? action;
  @override
  Widget build(BuildContext context) => GsEmpty(title: text, icon: icon, action: action);
}

/// Bottom sheet in the web `.sheet` look (card fill, radius 22, grab handle). The child scrolls itself when it needs to.
Future<T?> showSheet<T>(BuildContext context, Widget Function(BuildContext) builder) => showGsSheet<T>(
      context,
      builder: (c) {
        final tk = AppTokens.of(c);
        final mq = MediaQuery.of(c);
        return Container(
          constraints: BoxConstraints(maxHeight: mq.size.height * 0.9),
          padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
          decoration: BoxDecoration(color: tk.card, borderRadius: const BorderRadius.vertical(top: Radius.circular(Gs.rSheet))),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 40, height: 4, margin: const EdgeInsets.only(top: 10, bottom: Gs.s2), decoration: BoxDecoration(color: tk.border, borderRadius: BorderRadius.circular(2))),
            Flexible(child: builder(c)),
          ]),
        );
      },
    );

/// js askConfirm as a sheet (web `.ask-ico` + title + actions): a tinted round glyph, the question, a full-width action and
/// an outlined Cancel. [danger] = red trash + red action. true = confirmed. Replaces core askYes in this package.
Future<bool> askSheet(BuildContext context, String message, {bool danger = false, String? yes, String? body}) async {
  final r = await showGsSheet<bool>(
    context,
    builder: (c) {
      final tk = AppTokens.of(c);
      final b = Theme.of(c).brightness;
      final tint = danger ? tk.red : tk.accent;
      return GsSheet(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 60,
            height: 60,
            margin: const EdgeInsets.only(top: 6, bottom: 12),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: tint.withValues(alpha: .16), shape: BoxShape.circle),
            child: GsIcon(danger ? 'trash' : 'question', size: 28, color: danger ? tk.dangerText(b) : tk.accentText(b)),
          ),
          Text(message, textAlign: TextAlign.center, style: GsText.sheetTitle.copyWith(color: tk.text)),
          if (body != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(body, textAlign: TextAlign.center, style: GsText.sheetBody.copyWith(color: tk.textMuted))),
          const SizedBox(height: 20),
          GsButton(label: yes ?? t('confirm'), kind: danger ? GsButtonKind.danger : GsButtonKind.primary, onPressed: () => Navigator.pop(c, true)),
          const SizedBox(height: Gs.s2),
          GsButton(label: t('cancel'), kind: GsButtonKind.secondary, onPressed: () => Navigator.pop(c, false)),
        ]),
      );
    },
  );
  return r == true;
}
