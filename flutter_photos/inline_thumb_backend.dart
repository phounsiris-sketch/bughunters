// inline_thumb_backend.dart — FREE FALLBACK (Option B): thumbnails as base64 inside Firestore, no Cloud Storage.
// Plug into PhotoService instead of FirebasePhotoBackend:
//   PhotoService(backend: InlineThumbBackend(), index: FirestorePhotoIndexStore(),
//                compressor: FlutterPhotoCompressor(thumbLongSide: 400))
// Limits (be honest in the UI): only the thumbnail exists (<= 100 KB, ~400 px) — no 1080 px original;
// one Firestore doc per photo (1 MiB doc limit; base64 adds ~33%); every view costs one doc read (Spark: 50k reads/day).
// Main files are silently skipped; same a/b versioning and index flow as the Storage option.

import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'photo_service.dart';

class InlineThumbBackend implements PhotoBackend {
  final FirebaseFirestore db;
  InlineThumbBackend([FirebaseFirestore? d]) : db = d ?? FirebaseFirestore.instance;

  static bool isThumb(String path) => RegExp(r'/thumb_[ab]$').hasMatch(path);

  /// users/u/gadgets/g1/thumb_a -> u_gadgets_g1_thumb_a ; users/u/profile/thumb_a -> u_profile_thumb_a
  static String docId(String path) => path.split('/').skip(1).join('_');

  @override
  Future<void> put(String path, Uint8List bytes, String contentType) async {
    if (!isThumb(path)) return; // no main file in the free fallback
    final uid = path.split('/')[1];
    await db.collection('photoThumbs').doc(docId(path)).set({
      'data': 'data:$contentType;base64,${base64Encode(bytes)}',
      'createdBy': uid,
      'at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  @override
  Future<void> delete(String path) async {
    if (!isThumb(path)) return;
    await db.collection('photoThumbs').doc(docId(path)).delete(); // deleting a missing doc is not an error
  }

  @override
  Future<List<StoredFile>> listUnder(String prefix) async {
    final uid = prefix.split('/')[1];
    final q = await db
        .collection('photoThumbs')
        .where(FieldPath.documentId, isGreaterThanOrEqualTo: '${uid}_')
        .where(FieldPath.documentId, isLessThan: '${uid}_￿')
        .get();
    return q.docs.map((d) {
      final at = d.data()['at'] as int?;
      // main paths are never stored, so only the thumb path can be reported
      final rest = d.id.substring(uid.length + 1); // e.g. gadgets_g1_thumb_a
      final parts = rest.split('_'); // [gadgets, g1, thumb, a] -> gadgets/g1/thumb_a
      final tail = '${parts[parts.length - 2]}_${parts.last}';
      final head = parts.sublist(0, parts.length - 2).join('/');
      return StoredFile('users/$uid/${head.isEmpty ? '' : '$head/'}$tail', at == null ? null : DateTime.fromMillisecondsSinceEpoch(at));
    }).toList();
  }

  /// Returns the data URL itself (Image.memory(UriData.parse(url).contentAsBytes())).
  @override
  Future<String> urlFor(String path) async => ((await db.collection('photoThumbs').doc(docId(path)).get()).data()?['data'] as String?) ?? '';
}
