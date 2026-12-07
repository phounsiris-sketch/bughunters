// photo_service.dart — Godsmash photo layer for the Flutter app (drop into flutter_app/lib/photos/).
//
// pubspec.yaml needs:  image_picker, flutter_image_compress, firebase_storage, cloud_firestore
//
// SPEC
//   pick  ->  compress (<=1080 px long side, WebP q75, JPEG fallback)  ->  EXIF/GPS stripped (and verified)
//         ->  thumbnail (200 px)  ->  upload main + thumb to the NEW version path
//         ->  index doc photoIndex/{uid} switched in ONE transaction (limits re-checked there)
//         ->  OLD files deleted (best effort; a sweep removes leftovers later)
//   Failure at any step before the index switch leaves the old photo untouched and deletes the half-uploaded new files.
//   Failure after the switch only leaves old files behind; sweep() deletes them. No history is ever kept.
//   Limits: profile 1, gadgets 10, stories 5 (PhotoLimits); also enforced by firestore + storage rules.
//
// The Firebase parts are behind two small interfaces (PhotoBackend, PhotoIndexStore) so PhotoService is
// testable with fakes; photo_logic.dart holds the pure parts. NOTE: written without a Dart toolchain on
// the authoring machine — run `flutter analyze` + `dart test` first.

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';

import 'photo_logic.dart';

export 'photo_logic.dart';

// ───────────────────────────── interfaces ─────────────────────────────

class StoredFile {
  final String path;
  final DateTime? updated;
  const StoredFile(this.path, this.updated);
}

abstract class PhotoBackend {
  Future<void> put(String path, Uint8List bytes, String contentType);
  Future<void> delete(String path); // must not throw when the file is already gone
  Future<List<StoredFile>> listUnder(String prefix); // recursive
  Future<String> urlFor(String path);
}

abstract class PhotoIndexStore {
  Future<PhotoIndex> read(String uid);

  /// Atomic read-modify-write. [change] gets the CURRENT index and returns the new one
  /// (it throws PhotoLimitError when a limit would be broken).
  Future<PhotoIndex> update(String uid, PhotoIndex Function(PhotoIndex current) change);
}

class CompressedPhoto {
  final Uint8List main, thumb;
  final int w, h;
  final String format; // 'webp' | 'jpeg'
  const CompressedPhoto(this.main, this.thumb, this.w, this.h, this.format);
}

abstract class PhotoCompressor {
  Future<CompressedPhoto> compress(Uint8List source);
}

// ───────────────────────────── service ─────────────────────────────

class PhotoService {
  final PhotoBackend backend;
  final PhotoIndexStore index;
  final PhotoCompressor compressor;
  final int Function() now;
  final Set<String> _inFlight = {}; // paths being uploaded right now (protected from sweep)

  PhotoService({required this.backend, required this.index, required this.compressor, int Function()? now})
      : now = now ?? (() => DateTime.now().millisecondsSinceEpoch);

  /// Add (slot == null) or replace (slot given) a photo from raw picked bytes. Profile: always replaces.
  /// Returns the new index. Throws PhotoLimitError (full) or the upload error (old photo stays).
  Future<PhotoIndex> putPhoto(String uid, PhotoKind kind, Uint8List picked, {String? slot}) async {
    // 1. compress first: nothing in the cloud is touched if the file is bad
    final c = await compressor.compress(picked);
    final problems = [...validateOutput(c.main, thumb: false), ...validateOutput(c.thumb, thumb: true)];
    if (problems.isNotEmpty) throw StateError('photo rejected: ${problems.join(', ')}');

    // 2. decide slot + version from the current index (re-checked inside the transaction in step 4)
    final plan = planPut(uid, await index.read(uid), kind, slot: slot, at: now(), w: c.w, h: c.h);
    final ct = contentTypeOf(c.format);
    final mainPath = plan.filesToUpload[0], thumbPath = plan.filesToUpload[1];

    // 3. upload the NEW files (never the ones the index points to)
    _inFlight.addAll(plan.filesToUpload);
    try {
      await backend.put(mainPath, c.main, ct);
      await backend.put(thumbPath, c.thumb, ct);
    } catch (e) {
      await _deleteQuiet(plan.filesToUpload);
      _inFlight.removeAll(plan.filesToUpload);
      rethrow;
    }

    // 4. switch the index atomically; limits and the old version are recomputed from the live doc
    late PhotoPlan applied;
    try {
      final next = await index.update(uid, (cur) {
        applied = planPut(uid, cur, kind, slot: slot, at: now(), w: c.w, h: c.h);
        if (applied.newVersion != plan.newVersion || applied.slot != plan.slot) {
          // someone else changed this slot meanwhile: retry from scratch instead of overwriting their files
          throw StateError('photo slot changed concurrently');
        }
        return applied.newIndex;
      });
      _inFlight.removeAll(plan.filesToUpload);

      // 5. the old files are garbage now
      await _deleteQuiet(applied.filesToDelete);
      return next;
    } catch (e) {
      await _deleteQuiet(plan.filesToUpload); // the index never switched: drop the new files
      _inFlight.removeAll(plan.filesToUpload);
      rethrow;
    }
  }

  /// Remove one photo: index first, then its files.
  Future<PhotoIndex> removePhoto(String uid, PhotoKind kind, {String slot = 'main'}) async {
    late PhotoPlan applied;
    final next = await index.update(uid, (cur) {
      applied = planRemove(uid, cur, kind, slot: slot);
      return applied.newIndex;
    });
    await _deleteQuiet(applied.filesToDelete);
    return next;
  }

  /// Delete files nobody points to (crash leftovers). Skips files younger than [minAge] and in-flight uploads.
  /// Call on app start and after any failed delete.
  Future<int> sweep(String uid, {Duration minAge = const Duration(minutes: 10)}) async {
    final idx = await index.read(uid);
    final stored = await backend.listUnder('users/$uid/');
    final cutoff = DateTime.now().subtract(minAge);
    final old = stored.where((f) => f.updated == null || f.updated!.isBefore(cutoff)).map((f) => f.path);
    final orphans = findOrphans(uid, idx, old, protectedPaths: _inFlight);
    await _deleteQuiet(orphans);
    return orphans.length;
  }

  Future<String> thumbUrl(String uid, PhotoKind k, PhotoEntry e) => backend.urlFor(storagePath(uid, k, e.id, e.v, thumb: true));
  Future<String> mainUrl(String uid, PhotoKind k, PhotoEntry e) => backend.urlFor(storagePath(uid, k, e.id, e.v, thumb: false));

  Future<void> _deleteQuiet(Iterable<String> paths) async {
    for (final p in paths) {
      try {
        await backend.delete(p);
      } catch (_) {/* sweep() will catch it later */}
    }
  }
}

/// Pick from camera or gallery. Returns the raw bytes (compression happens in PhotoService).
Future<Uint8List?> pickPhoto({bool camera = false}) async {
  final x = await ImagePicker().pickImage(source: camera ? ImageSource.camera : ImageSource.gallery, requestFullMetadata: false);
  return x == null ? null : x.readAsBytes();
}

// ───────────────────────────── compressor ─────────────────────────────

class FlutterPhotoCompressor implements PhotoCompressor {
  final int thumbLongSide;
  const FlutterPhotoCompressor({this.thumbLongSide = PhotoLimits.thumbLongSide});

  Future<({int w, int h})> _dims(Uint8List b) async {
    final buf = await ui.ImmutableBuffer.fromUint8List(b);
    final d = await ui.ImageDescriptor.encoded(buf);
    final r = (w: d.width, h: d.height);
    d.dispose();
    buf.dispose();
    return r;
  }

  /// One encode. minWidth/minHeight are the exact aspect-fit size, so the plugin's "min" semantics cannot oversize it.
  /// keepExif:false drops EXIF/GPS; autoCorrectionAngle:true bakes the rotation in first.
  Future<Uint8List> _encode(Uint8List src, int w, int h, int q, CompressFormat f) =>
      FlutterImageCompress.compressWithList(src, minWidth: w, minHeight: h, quality: q, format: f, keepExif: false, autoCorrectionAngle: true);

  /// Shrink [src] to [longSide], try WebP then JPEG, step quality down until under [cap] bytes.
  Future<(Uint8List, String, int, int)> _shrink(Uint8List src, int longSide, int cap) async {
    final sd = await _dims(src);
    var fit = fitLongSide(sd.w, sd.h, longSide);
    for (final fmt in [CompressFormat.webp, CompressFormat.jpeg]) {
      for (final q in PhotoLimits.qualityLadder) {
        Uint8List out;
        try {
          out = await _encode(src, fit.w, fit.h, q, fmt);
        } catch (_) {
          break; // this format is not supported on the device: try the next
        }
        var od = await _dims(out);
        // EXIF rotation can swap w/h, or the plugin can overshoot: fix from the OUTPUT (already upright, no EXIF)
        if ((od.w > od.h ? od.w : od.h) > longSide) {
          final f2 = fitLongSide(od.w, od.h, longSide);
          out = await _encode(out, f2.w, f2.h, q, fmt);
          od = await _dims(out);
        }
        if (out.length <= cap && !containsMetadata(out)) {
          return (out, fmt == CompressFormat.webp ? 'webp' : 'jpeg', od.w, od.h);
        }
      }
    }
    throw StateError('could not compress under $cap bytes without metadata');
  }

  @override
  Future<CompressedPhoto> compress(Uint8List source) async {
    final main = await _shrink(source, PhotoLimits.maxLongSide, PhotoLimits.maxBytes);
    // thumb is made from the already-clean main file: cheaper and cannot reintroduce metadata
    final thumb = await _shrink(main.$1, thumbLongSide, PhotoLimits.thumbMaxBytes);
    return CompressedPhoto(main.$1, thumb.$1, main.$3, main.$4, main.$2);
  }
}

// ───────────────────────────── Firebase implementations ─────────────────────────────

class FirebasePhotoBackend implements PhotoBackend {
  final FirebaseStorage storage;
  FirebasePhotoBackend([FirebaseStorage? s]) : storage = s ?? FirebaseStorage.instance;

  @override
  Future<void> put(String path, Uint8List bytes, String contentType) async {
    // cacheControl: paths change on every replace, so the file itself is immutable
    await storage.ref(path).putData(bytes, SettableMetadata(contentType: contentType, cacheControl: 'public,max-age=31536000,immutable'));
  }

  @override
  Future<void> delete(String path) async {
    try {
      await storage.ref(path).delete();
    } on FirebaseException catch (e) {
      if (e.code != 'object-not-found') rethrow;
    }
  }

  @override
  Future<List<StoredFile>> listUnder(String prefix) async {
    final out = <StoredFile>[];
    Future<void> walk(Reference r) async {
      final res = await r.listAll();
      for (final i in res.items) {
        DateTime? t;
        try {
          t = (await i.getMetadata()).updated;
        } catch (_) {}
        out.add(StoredFile(i.fullPath, t));
      }
      for (final p in res.prefixes) {
        await walk(p);
      }
    }

    await walk(storage.ref(prefix));
    return out;
  }

  @override
  Future<String> urlFor(String path) => storage.ref(path).getDownloadURL();
}

class FirestorePhotoIndexStore implements PhotoIndexStore {
  final FirebaseFirestore db;
  FirestorePhotoIndexStore([FirebaseFirestore? d]) : db = d ?? FirebaseFirestore.instance;
  DocumentReference<Map<String, dynamic>> _doc(String uid) => db.collection('photoIndex').doc(uid);

  @override
  Future<PhotoIndex> read(String uid) async => PhotoIndex.fromMap((await _doc(uid).get()).data());

  @override
  Future<PhotoIndex> update(String uid, PhotoIndex Function(PhotoIndex current) change) {
    return db.runTransaction<PhotoIndex>((tx) async {
      final snap = await tx.get(_doc(uid));
      final next = change(PhotoIndex.fromMap(snap.data()));
      tx.set(_doc(uid), {...next.toMap(), 'updatedAt': FieldValue.serverTimestamp()});
      return next;
    });
  }
}
