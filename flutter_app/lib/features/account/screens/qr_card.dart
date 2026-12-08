import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../data/account_service.dart';
import '../data/photo_picker.dart';
import '../logic/image_logic.dart';
import '../state/providers.dart';
import '../widgets/gs_widgets.dart';

const List<String> qrTypes = ['court', 'shuttle', 'dinner'];

/// js qrFor: the QR to show for paying [type] (null = the main one)
String? qrFor(QrDoc? qr, String? type) {
  if (qr == null) return null;
  return (type != null ? qr.image(type) : null) ?? qr.image('main') ?? qr.image('court') ?? qr.image('shuttle') ?? qr.image('dinner');
}

/// js qrExtras: type QRs that differ from the main one
List<({String type, String url})> qrExtras(QrDoc? qr) {
  if (qr == null) return const [];
  final main = qrFor(qr, null);
  return [for (final k in qrTypes) if (qr.image(k) != null && qr.image(k) != main) (type: k, url: qr.image(k)!)];
}

/// One payment QR (main) plus optional extras per type; editable by the owner or by an editConfig holder for a manual player
class QrCard extends ConsumerStatefulWidget {
  const QrCard({super.key, required this.ownerUid, required this.title, required this.hint, this.extra});
  final String ownerUid;
  final String title;
  final String hint;
  final Widget? extra;
  @override
  ConsumerState<QrCard> createState() => _QrCardState();
}

class _QrCardState extends ConsumerState<QrCard> {
  bool _extrasOpen = false;

  String _label(String type) => switch (type) { 'main' => t('qrMain'), 'court' => t('court'), 'shuttle' => t('shuttlecocks'), _ => t('dinnerAndOther') };

  Future<void> _upload(String type) async {
    final bytes = await ref.read(photoPickerProvider).pick();
    if (bytes == null) return;
    if (mounted) gsToast(context, t('loading'));
    try {
      await ref.read(accountServiceProvider).setQr(widget.ownerUid, type, qrToDataUrl(bytes));
      if (mounted) gsToast(context, '${t('uploadQR')} ✔');
    } catch (e) {
      if (mounted) gsToast(context, e is FormatException ? e.message : (e.toString().contains('permission-denied') ? t('qrPermissionError') : permError(e)));
    }
  }

  Future<void> _remove(String type, String value) async {
    if (!await askYes(context, '${t('delete')}?', danger: true, yes: t('delete'))) return;
    final me = ref.read(currentUidProvider) ?? '';
    final owner = ref.read(usersByIdProvider)[widget.ownerUid];
    try {
      await ref.read(accountServiceProvider).trashQrField(
          ownerUid: widget.ownerUid,
          field: type,
          value: value,
          label: 'QR ${_label(type == 'main' ? 'main' : type)} — ${owner?.name ?? widget.ownerUid}',
          deletedBy: me,
          gid: ref.read(currentGroupIdProvider));
    } catch (e) {
      if (mounted) gsToast(context, permError(e));
    }
  }

  Widget _row(String type, QrDoc? qr, {bool big = false}) {
    final tk = AppTokens.of(context);
    final url = qr?.image(type);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Container(
          width: big ? 72 : 56,
          height: big ? 72 : 56,
          decoration: BoxDecoration(color: tk.chipBg, borderRadius: BorderRadius.circular(10)),
          child: url == null
              ? Icon(Icons.qr_code_2, color: tk.textMuted)
              : ref.watch(imageBytesProvider(url)).when(
                    data: (b) => b == null ? Icon(Icons.qr_code_2, color: tk.textMuted) : GestureDetector(onTap: () => _zoom(b), child: Image.memory(b, fit: BoxFit.cover)),
                    loading: () => const SizedBox.shrink(),
                    error: (_, _) => Icon(Icons.qr_code_2, color: tk.textMuted),
                  ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_label(type), style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(url != null ? t('qrUploaded') : (type == 'main' ? t('noQr') : t('qrUsesMain')), style: TextStyle(fontSize: 12, color: url != null ? tk.accent : tk.textMuted)),
          ]),
        ),
        IconButton(key: ValueKey('qrUpload_$type'), tooltip: t('uploadQR'), icon: const Icon(Icons.photo_camera_outlined), onPressed: () => _upload(type)),
        if (url != null) IconButton(key: ValueKey('qrDelete_$type'), tooltip: t('delete'), icon: Icon(Icons.delete_outline, color: tk.red), onPressed: () => _remove(type, url)),
      ]),
    );
  }

  void _zoom(Uint8List b) => showDialog<void>(context: context, builder: (c) => GestureDetector(onTap: () => Navigator.pop(c), child: Dialog(child: Image.memory(b))));

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final qr = ref.watch(qrProvider(widget.ownerUid)).value;
    final hasExtras = qrExtras(qr).isNotEmpty;
    final open = _extrasOpen || hasExtras;
    return GsCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(widget.hint, style: TextStyle(fontSize: 12, color: tk.textMuted)),
        const SizedBox(height: 10),
        ?widget.extra,
        _row('main', qr, big: true),
        TextButton(onPressed: () => setState(() => _extrasOpen = !open), child: Text('${open ? '− ' : '+ '}${t('qrExtrasToggle')}')),
        if (open) ...[Text(t('qrExtrasHint'), style: TextStyle(fontSize: 12, color: tk.textMuted)), for (final ty in qrTypes) _row(ty, qr)],
      ]),
    );
  }
}
