// TEMP until P0 core: small UI helpers and providers that P0b (shared widgets) and the data layer will own.
// Everything here is placed in one file so P0 can lift it out: toast, confirm sheet, avatar/image widget, "now",
// photo service provider. Nothing in lib/core is edited.
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core.dart';
import 'services/photo_service.dart';
import 'strings.dart';

int nowMs() => DateTime.now().millisecondsSinceEpoch;

String todayIso([DateTime? d]) {
  final n = d ?? DateTime.now();
  return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
}

/// js showToast
void showToast(BuildContext context, String message) {
  final m = ScaffoldMessenger.maybeOf(context);
  m?.hideCurrentSnackBar();
  m?.showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
}

/// Message for a failed action: a refused live write says so plainly, rules refusals are shown as the web `_permError`.
String errorText(Object e) {
  if (e is LiveWriteBlocked) return tx('fl_liveReadOnly');
  final s = '$e';
  return s.contains('permission-denied') ? t('noPermission') : s.replaceFirst('Exception: ', '');
}

/// js askYes: confirm sheet
Future<bool> askYes(BuildContext context, String message, {bool danger = false, String? yes}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('cancel'))),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: AppTokens.of(c).red) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(yes ?? t('confirm')),
        ),
      ],
    ),
  );
  return r == true;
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
  const GsImage(this.refOrUrl, {super.key, this.size, this.width, this.height, this.fit = BoxFit.cover, this.radius = 10, this.placeholder});
  final String? refOrUrl;
  final double? size;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double radius;
  final IconData? placeholder;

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
    final ph = box(ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Icon(widget.placeholder ?? Icons.image_outlined, size: (w ?? 40) / 2.2, color: Theme.of(context).colorScheme.onSurfaceVariant),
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

/// Small round person picture + name (P0b PersonChip replaces this)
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
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        GsImage(u?.avatarUrl, size: size, radius: size / 2, placeholder: Icons.person),
        const SizedBox(width: 6),
        Flexible(child: Text(suffix == null ? name : '$name · $suffix', overflow: TextOverflow.ellipsis)),
      ]),
    );
  }
}

/// A rounded section card like the web `.card`
class GsCard extends StatelessWidget {
  const GsCard({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.onTap});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(color: tk.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: tk.border)),
      child: Material(
        color: Colors.transparent,
        child: InkWell(borderRadius: BorderRadius.circular(16), onTap: onTap, child: Padding(padding: padding, child: child)),
      ),
    );
  }
}

class GsChip extends StatelessWidget {
  const GsChip(this.text, {super.key, this.icon, this.color});
  final String text;
  final IconData? icon;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: (color ?? tk.accent).withValues(alpha: .15), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 12, color: color ?? tk.accent), const SizedBox(width: 3)],
        Flexible(child: Text(text, style: TextStyle(fontSize: 12, color: color ?? tk.accent), overflow: TextOverflow.ellipsis)),
      ]),
    );
  }
}

/// Empty state with an icon and a line, optional action
class EmptyBox extends StatelessWidget {
  const EmptyBox(this.text, {super.key, this.icon = Icons.inbox_outlined, this.action});
  final String text;
  final IconData icon;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(28),
        child: Column(children: [
          Icon(icon, size: 44, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ]),
      );
}

/// Bottom sheet helper
Future<T?> showSheet<T>(BuildContext context, Widget Function(BuildContext) builder) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (c) => Padding(padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom), child: builder(c)),
    );
