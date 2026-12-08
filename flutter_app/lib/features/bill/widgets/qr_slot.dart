// The payer's QR code (js .qr-slot, .qr-strip). Tap opens it full screen.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:godsmash/core/core.dart';
import 'package:material_ui/material_ui.dart';

import '../state/bill_providers.dart';
import 'common.dart';

/// One QR for paying [type] to [uid]
class QrSlot extends ConsumerWidget {
  const QrSlot({super.key, required this.uid, required this.type, this.size = 150});
  final String uid;
  final String type;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    final qr = ref.watch(qrProvider(uid));
    return qr.when(
      loading: () => SizedBox(width: size, height: size, child: const Center(child: CircularProgressIndicator(strokeWidth: 2))),
      error: (e, _) => OutlinedButton.icon(onPressed: () => ref.invalidate(qrProvider(uid)), icon: const Icon(Icons.qr_code_2, size: 16), label: Text(t('qrRetry'))),
      data: (doc) {
        final url = qrFor(doc, type);
        if (url == null) return Text(t('noQr'), style: TextStyle(color: k.textMuted, fontSize: Gs.tXs));
        return BillImage(url, width: size, height: size, fit: BoxFit.contain, zoom: true);
      },
    );
  }
}

/// All of a receiver's QR codes, labelled by type (payments page)
class QrStrip extends ConsumerWidget {
  const QrStrip({super.key, required this.uid});
  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = AppTokens.of(context);
    return ref.watch(qrProvider(uid)).when(
          loading: () => const SizedBox(height: 60, child: Center(child: CircularProgressIndicator(strokeWidth: 2))),
          error: (e, _) => OutlinedButton.icon(onPressed: () => ref.invalidate(qrProvider(uid)), icon: const Icon(Icons.qr_code_2, size: 16), label: Text(t('qrRetry'))),
          data: (doc) {
            final main = qrFor(doc, null);
            final labels = {'court': t('court'), 'shuttle': t('shuttlecocks'), 'dinner': t('dinnerAndOther')};
            final items = <Widget>[
              if (main != null) _item(k, main, t('qrMainShort')),
              for (final x in qrExtras(doc)) _item(k, x.url, labels[x.type] ?? x.type),
            ];
            if (items.isEmpty) return Text(t('noQr'), style: TextStyle(color: k.textMuted, fontSize: Gs.tXs));
            return SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: items));
          },
        );
  }

  Widget _item(AppTokens k, String url, String label) => Padding(
        padding: const EdgeInsets.only(right: 12),
        child: Column(children: [BillImage(url, width: 110, height: 110, fit: BoxFit.contain, zoom: true), const SizedBox(height: 4), Text(label, style: TextStyle(fontSize: Gs.tXs, color: k.textSecondary))]),
      );
}
