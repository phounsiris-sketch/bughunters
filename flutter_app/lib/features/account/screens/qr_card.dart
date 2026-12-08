import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/core.dart';
import '../data/account_service.dart';
import '../data/photo_picker.dart';
import '../logic/image_logic.dart';
import '../state/providers.dart';
import '../../../core/ui/ui.dart';
import '../widgets/account_widgets.dart';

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
    Widget placeholder() => GsIcon('qr', size: 28, color: tk.textMuted);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Container(
          width: big ? 72 : 56,
          height: big ? 72 : 56,
          alignment: Alignment.center,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: tk.chipBg, borderRadius: BorderRadius.circular(Gs.rInput)),
          child: url == null
              ? placeholder()
              : ref.watch(imageBytesProvider(url)).when(
                    data: (b) => b == null ? placeholder() : GsPressable(onTap: () => _zoom(b), child: Image.memory(b, width: big ? 72 : 56, height: big ? 72 : 56, fit: BoxFit.cover)),
                    loading: () => const SizedBox.shrink(),
                    error: (_, _) => placeholder(),
                  ),
        ),
        const SizedBox(width: Gs.s3),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_label(type), style: GsText.bodyMedium.copyWith(fontWeight: FontWeight.w600, color: tk.text)),
            Text(url != null ? t('qrUploaded') : (type == 'main' ? t('noQr') : t('qrUsesMain')), style: GsText.small.copyWith(color: url != null ? tk.accentText(Theme.of(context).brightness) : tk.textMuted)),
          ]),
        ),
        IconBtn('camera', key: ValueKey('qrUpload_$type'), label: t('uploadQR'), onTap: () => _upload(type)),
        if (url != null) ...[
          const SizedBox(width: Gs.s2),
          IconBtn('trash', key: ValueKey('qrDelete_$type'), label: t('delete'), danger: true, onTap: () => _remove(type, url)),
        ],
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
    return TitledCard(
      icon: 'qr',
      title: widget.title,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(widget.hint, style: GsText.sheetBody.copyWith(color: tk.textMuted))),
        ?widget.extra,
        _row('main', qr, big: true),
        GsButton(label: '${open ? '− ' : '+ '}${t('qrExtrasToggle')}', kind: GsButtonKind.secondary, size: GsButtonSize.small, expand: false, onPressed: () => setState(() => _extrasOpen = !open)),
        if (open) ...[
          Padding(padding: const EdgeInsets.only(top: Gs.s2), child: Text(t('qrExtrasHint'), style: GsText.small.copyWith(color: tk.textMuted))),
          for (final ty in qrTypes) _row(ty, qr),
        ],
      ]),
    );
  }
}
