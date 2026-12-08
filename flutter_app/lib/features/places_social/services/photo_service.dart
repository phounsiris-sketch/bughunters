import 'dart:convert';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../../../core/core.dart';
import '../logic/photo_logic.dart';

/// Where compressed photos live. Today: images/ID data URLs in Firestore (FREE plan, no Storage bucket), referenced as
/// "img:ID" exactly like the web. A Cloud Storage backend (branch photos-storage) implements the same interface;
/// switching is [PhotoBackendKind] in config, nothing else changes.
abstract class PhotoStore {
  /// Save compressed bytes (jpeg/png) and return the reference string to keep in a field ("img:ID")
  Future<String> save(Uint8List bytes, {required PhotoKind kind, required String uid});

  /// Remove what a reference points to (never throws when it is already gone)
  Future<void> delete(String ref);

  /// Bytes of a reference (null when missing)
  Future<Uint8List?> load(String ref);
}

enum PhotoBackendKind { firestoreInline, cloudStorage }

/// Config switch (dart-define GS_PHOTO_BACKEND=inline|storage). Only inline exists until the Storage plan is bought.
const String _photoBackend = String.fromEnvironment('GS_PHOTO_BACKEND', defaultValue: 'inline');
PhotoBackendKind get configuredPhotoBackend => _photoBackend == 'storage' ? PhotoBackendKind.cloudStorage : PhotoBackendKind.firestoreInline;

/// images/ID: {data: dataURL, kind, createdBy, createdAt}. Writes go through the guarded repos.
class InlineImageStore implements PhotoStore {
  InlineImageStore(this.repos, {this.nowMs});
  final GsRepos repos;
  final int Function()? nowMs;
  final Map<String, Uint8List> _cache = {};

  static String dataUrl(Uint8List bytes) => 'data:${sniffFormat(bytes) == 'png' ? 'image/png' : 'image/jpeg'};base64,${base64Encode(bytes)}';

  /// The doc written for one image (exactly the web keys)
  static Map<String, dynamic> docData(Uint8List bytes, PhotoKind kind, String uid, int now) =>
      {'data': dataUrl(bytes), 'kind': imageKindOf(kind), 'createdBy': uid, 'createdAt': now};

  @override
  Future<String> save(Uint8List bytes, {required PhotoKind kind, required String uid}) async {
    final data = docData(bytes, kind, uid, nowMs?.call() ?? DateTime.now().millisecondsSinceEpoch);
    if ((data['data'] as String).length >= PhotoLimits.ruleMaxChars) throw PhotoLimitError('image too large for the database');
    final id = await repos.images.create(data);
    _cache[id] = bytes;
    return 'img:$id';
  }

  @override
  Future<void> delete(String ref) async {
    final id = ImageDoc.idOf(ref);
    if (id == null) return;
    _cache.remove(id);
    try {
      await repos.images.remove(id);
    } catch (e) {
      if (e is LiveWriteBlocked) rethrow;
      // already gone or not mine: the list change is what matters
    }
  }

  @override
  Future<Uint8List?> load(String ref) async {
    final id = ImageDoc.idOf(ref);
    if (id == null) return null;
    final c = _cache[id];
    if (c != null) return c;
    final doc = await repos.images.getDoc(id);
    if (doc == null) return null;
    final bytes = decodeDataUrl(doc.data);
    if (bytes != null) _cache[id] = bytes;
    return bytes;
  }
}

/// Bytes of a "data:image/...;base64,..." string, null when it is not one
Uint8List? decodeDataUrl(String s) {
  final i = s.indexOf('base64,');
  if (!s.startsWith('data:') || i < 0) return null;
  try {
    return base64Decode(s.substring(i + 7));
  } catch (_) {
    return null;
  }
}

abstract class PhotoCompressor {
  Future<Uint8List> compress(Uint8List source, PhotoKind kind);
}

/// Pure Dart compressor (package:image): bakes the EXIF rotation in, resizes (max 1080 px, per-kind size),
/// JPEG quality 75 stepping down and then shrinking until <= 150 KB, and writes NO EXIF/GPS. The output is verified
/// with [validateOutput] before it is returned.
class DartPhotoCompressor implements PhotoCompressor {
  const DartPhotoCompressor();

  @override
  Future<Uint8List> compress(Uint8List source, PhotoKind kind) async {
    final decoded = img.decodeImage(source);
    if (decoded == null) throw const FormatException('not an image');
    var image = img.bakeOrientation(decoded);
    image.exif.clear();
    final spec = specOf(kind);
    final side = spec.side < PhotoLimits.maxLongSide ? spec.side : PhotoLimits.maxLongSide;
    if (spec.square) {
      final s = image.width < image.height ? image.width : image.height;
      image = img.copyCrop(image, x: (image.width - s) ~/ 2, y: (image.height - s) ~/ 2, width: s, height: s);
    }
    final fit = fitLongSide(image.width, image.height, side);
    if (fit.w != image.width || fit.h != image.height) {
      image = img.copyResize(image, width: fit.w, height: fit.h, interpolation: img.Interpolation.average);
    }
    var work = image;
    for (var shrink = 0; shrink < 6; shrink++) {
      for (final q in PhotoLimits.qualityLadder) {
        final out = Uint8List.fromList(img.encodeJpg(work, quality: q));
        if (validateOutput(out).isEmpty) return out;
      }
      work = img.copyResize(work, width: (work.width * 0.85).round().clamp(1, 100000), interpolation: img.Interpolation.average);
    }
    throw StateError('could not compress under ${PhotoLimits.targetBytes} bytes without metadata');
  }
}

/// pick -> compress -> store; replace / remove delete the old image doc.
class PhotoService {
  PhotoService({required this.store, this.compressor = const DartPhotoCompressor(), this.nowMs});
  final PhotoStore store;
  final PhotoCompressor compressor;
  final int Function()? nowMs;

  int get _now => nowMs?.call() ?? DateTime.now().millisecondsSinceEpoch;

  /// Compress and save. Returns the "img:ID" reference.
  Future<String> put(String uid, PhotoKind kind, Uint8List picked) async {
    final out = await compressor.compress(picked, kind);
    return store.save(out, kind: kind, uid: uid);
  }

  /// Delete the refs that became garbage (best effort: a failed delete never undoes the saved change)
  Future<void> discard(Iterable<String> refs) async {
    for (final r in refs) {
      await store.delete(r);
    }
  }

  /// Add a story photo: returns the new list to write to users.story. The caller writes it, then calls [discard] on
  /// the plan's garbage (none for an add). Throws [PhotoLimitError] at 5.
  Future<ListPlan<StoryItem>> planAddStory(String uid, List<StoryItem> cur, Uint8List picked) async {
    if (cur.length >= PhotoLimits.story) throw PhotoLimitError('limit of ${PhotoLimits.story} reached');
    final ref = await put(uid, PhotoKind.story, picked);
    return planStoryAdd(cur, ref, _now);
  }
}
