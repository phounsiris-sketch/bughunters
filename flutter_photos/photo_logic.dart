// photo_logic.dart — the pure part of the Godsmash photo layer (no Flutter, no Firebase).
// Runs under plain `dart test`. Everything here is deterministic so it can be unit tested.
//
// Storage layout (must match storage.rules and proposed/firestore.rules.photos.diff):
//   users/{uid}/profile/{main|thumb}_{a|b}
//   users/{uid}/gadgets/{g0..g9}/{main|thumb}_{a|b}
//   users/{uid}/stories/{s0..s4}/{main|thumb}_{a|b}
// A "slot" (g0..g9, s0..s4) is a fixed id. The a/b "version" alternates on every replace,
// so the new file never overwrites the file the index still points to (upload new -> switch
// index -> delete old). Slots + versions also mean Storage rules can cap the file count.

import 'dart:typed_data';

enum PhotoKind { profile, gadget, story }

class PhotoLimits {
  static const int profile = 1;
  static const int gadget = 10;
  static const int story = 5;
  static const int maxLongSide = 1080;
  static const int thumbLongSide = 200;
  static const int maxBytes = 1048576; // 1 MiB hard cap per main file
  static const int thumbMaxBytes = 102400; // 100 KB cap per thumb
  static const List<int> qualityLadder = [75, 65, 55, 45];

  static int maxCount(PhotoKind k) =>
      k == PhotoKind.profile ? profile : (k == PhotoKind.gadget ? gadget : story);
}

/// Fixed slot ids per kind. Profile has one implicit slot ('main').
List<String> slotIds(PhotoKind k) {
  switch (k) {
    case PhotoKind.profile:
      return const ['main'];
    case PhotoKind.gadget:
      return List.generate(PhotoLimits.gadget, (i) => 'g$i');
    case PhotoKind.story:
      return List.generate(PhotoLimits.story, (i) => 's$i');
  }
}

String otherVersion(String v) => v == 'a' ? 'b' : 'a';

/// Storage path of one file. [thumb] false = the 1080 px file.
String storagePath(String uid, PhotoKind k, String slot, String version, {required bool thumb}) {
  final name = '${thumb ? 'thumb' : 'main'}_$version';
  switch (k) {
    case PhotoKind.profile:
      return 'users/$uid/profile/$name';
    case PhotoKind.gadget:
      return 'users/$uid/gadgets/$slot/$name';
    case PhotoKind.story:
      return 'users/$uid/stories/$slot/$name';
  }
}

/// Both files (main + thumb) of one entry version.
List<String> filesOf(String uid, PhotoKind k, String slot, String version) => [
      storagePath(uid, k, slot, version, thumb: false),
      storagePath(uid, k, slot, version, thumb: true),
    ];

class PhotoEntry {
  final String id; // slot id
  final String v; // 'a' | 'b' — the live version
  final int at; // epoch ms
  final int w, h; // main file size in px
  const PhotoEntry({required this.id, required this.v, required this.at, required this.w, required this.h});

  Map<String, dynamic> toMap() => {'id': id, 'v': v, 'at': at, 'w': w, 'h': h};
  factory PhotoEntry.fromMap(Map m) => PhotoEntry(
        id: m['id'] as String,
        v: (m['v'] as String?) ?? 'a',
        at: (m['at'] as num?)?.toInt() ?? 0,
        w: (m['w'] as num?)?.toInt() ?? 0,
        h: (m['h'] as num?)?.toInt() ?? 0,
      );
}

/// Mirror of Firestore doc photoIndex/{uid}.
class PhotoIndex {
  final PhotoEntry? profile;
  final List<PhotoEntry> gadgets; // <= 10
  final List<PhotoEntry> stories; // <= 5
  const PhotoIndex({this.profile, this.gadgets = const [], this.stories = const []});

  List<PhotoEntry> listOf(PhotoKind k) => k == PhotoKind.gadget ? gadgets : (k == PhotoKind.story ? stories : [if (profile != null) profile!]);

  PhotoEntry? find(PhotoKind k, String slot) {
    for (final e in listOf(k)) {
      if (e.id == slot) return e;
    }
    return null;
  }

  PhotoIndex withList(PhotoKind k, List<PhotoEntry> list) {
    switch (k) {
      case PhotoKind.profile:
        return PhotoIndex(profile: list.isEmpty ? null : list.first, gadgets: gadgets, stories: stories);
      case PhotoKind.gadget:
        return PhotoIndex(profile: profile, gadgets: List.unmodifiable(list), stories: stories);
      case PhotoKind.story:
        return PhotoIndex(profile: profile, gadgets: gadgets, stories: List.unmodifiable(list));
    }
  }

  Map<String, dynamic> toMap() => {
        'profile': profile?.toMap(),
        'gadgets': gadgets.map((e) => e.toMap()).toList(),
        'stories': stories.map((e) => e.toMap()).toList(),
      };
  factory PhotoIndex.fromMap(Map? m) {
    if (m == null) return const PhotoIndex();
    List<PhotoEntry> l(dynamic x) => ((x as List?) ?? const []).map((e) => PhotoEntry.fromMap(e as Map)).toList();
    return PhotoIndex(
      profile: m['profile'] == null ? null : PhotoEntry.fromMap(m['profile'] as Map),
      gadgets: l(m['gadgets']),
      stories: l(m['stories']),
    );
  }

  /// Every file path the index points to (used by the orphan sweep).
  Set<String> referencedPaths(String uid) {
    final s = <String>{};
    for (final k in PhotoKind.values) {
      for (final e in listOf(k)) {
        s.addAll(filesOf(uid, k, e.id, e.v));
      }
    }
    return s;
  }
}

/// What a change does: the new index and the files that become garbage once it is saved.
class PhotoPlan {
  final PhotoIndex newIndex;
  final String slot;
  final String newVersion; // version to upload (empty for a removal)
  final List<String> filesToUpload; // new paths (main, thumb)
  final List<String> filesToDelete; // old paths — delete ONLY after newIndex is saved
  const PhotoPlan(this.newIndex, this.slot, this.newVersion, this.filesToUpload, this.filesToDelete);
}

class PhotoLimitError implements Exception {
  final String message;
  PhotoLimitError(this.message);
  @override
  String toString() => 'PhotoLimitError: $message';
}

/// Add a photo (or replace [slot] when given). Pure: no I/O.
PhotoPlan planPut(String uid, PhotoIndex idx, PhotoKind k, {String? slot, required int at, required int w, required int h}) {
  final list = idx.listOf(k).toList();
  String target;
  PhotoEntry? old;
  if (k == PhotoKind.profile) {
    target = 'main'; // one profile photo: "add" and "replace" are the same thing
    old = idx.profile;
  } else if (slot != null) {
    if (!slotIds(k).contains(slot)) throw PhotoLimitError('unknown slot $slot');
    old = idx.find(k, slot);
    if (old == null) throw PhotoLimitError('slot $slot is empty');
    target = slot;
  } else {
    final used = list.map((e) => e.id).toSet();
    final free = slotIds(k).where((s) => !used.contains(s));
    if (free.isEmpty || list.length >= PhotoLimits.maxCount(k)) {
      throw PhotoLimitError('limit of ${PhotoLimits.maxCount(k)} reached');
    }
    target = free.first;
  }
  final ver = old == null ? 'a' : otherVersion(old.v);
  final entry = PhotoEntry(id: target, v: ver, at: at, w: w, h: h);
  final next = old == null ? [...list, entry] : list.map((e) => e.id == target ? entry : e).toList();
  return PhotoPlan(
    idx.withList(k, next),
    target,
    ver,
    filesOf(uid, k, target, ver),
    old == null ? const [] : filesOf(uid, k, target, old.v),
  );
}

/// Remove a photo. Index first, then the files.
PhotoPlan planRemove(String uid, PhotoIndex idx, PhotoKind k, {String slot = 'main'}) {
  final old = idx.find(k, k == PhotoKind.profile ? 'main' : slot);
  if (old == null) {
    return PhotoPlan(idx, slot, '', const [], const []);
  }
  final next = idx.listOf(k).where((e) => e.id != old.id).toList();
  return PhotoPlan(idx.withList(k, next), old.id, '', const [], filesOf(uid, k, old.id, old.v));
}

/// Files in storage that no index entry points to (leftovers of a crash). [protectedPaths] = in-flight uploads.
List<String> findOrphans(String uid, PhotoIndex idx, Iterable<String> storedPaths, {Set<String> protectedPaths = const {}}) {
  final keep = idx.referencedPaths(uid)..addAll(protectedPaths);
  return storedPaths.where((p) => !keep.contains(p)).toList();
}

/// Long side of w x h scaled down to [maxLong]; never upscales; at least 1 px.
({int w, int h}) fitLongSide(int w, int h, int maxLong) {
  final long = w > h ? w : h;
  if (long <= maxLong) return (w: w, h: h);
  final s = maxLong / long;
  int r(int x) => (x * s).round() < 1 ? 1 : (x * s).round();
  return (w: r(w), h: r(h));
}

/// 'jpeg' | 'webp' | null (from the magic bytes — never trust the file extension).
String? sniffFormat(Uint8List b) {
  if (b.length > 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return 'jpeg';
  if (b.length > 12 &&
      b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46 && // RIFF
      b[8] == 0x57 && b[9] == 0x45 && b[10] == 0x42 && b[11] == 0x50) {
    return 'webp'; // WEBP
  }
  return null;
}

String contentTypeOf(String format) => format == 'webp' ? 'image/webp' : 'image/jpeg';

bool _eq(Uint8List b, int o, String s) {
  if (o + s.length > b.length) return false;
  for (var i = 0; i < s.length; i++) {
    if (b[o + i] != s.codeUnitAt(i)) return false;
  }
  return true;
}

/// True when the file still carries EXIF/XMP metadata (GPS lives there).
/// JPEG: an APP1 segment starting "Exif\0\0" or the XMP namespace. WebP: an 'EXIF' or 'XMP ' RIFF chunk.
bool containsMetadata(Uint8List b) {
  final f = sniffFormat(b);
  if (f == 'jpeg') {
    var i = 2;
    while (i + 4 <= b.length) {
      if (b[i] != 0xFF) return false; // lost sync: stop (image data starts)
      final m = b[i + 1];
      if (m == 0xDA || m == 0xD9) return false; // start of scan / end: no more headers
      final len = (b[i + 2] << 8) | b[i + 3];
      if (m == 0xE1 && (_eq(b, i + 4, 'Exif') || _eq(b, i + 4, 'http://ns.adobe.com/xap'))) return true;
      i += 2 + len;
    }
    return false;
  }
  if (f == 'webp') {
    var i = 12;
    while (i + 8 <= b.length) {
      if (_eq(b, i, 'EXIF') || _eq(b, i, 'XMP ')) return true;
      final size = b[i + 4] | (b[i + 5] << 8) | (b[i + 6] << 16) | (b[i + 7] << 24);
      i += 8 + size + (size & 1);
    }
  }
  return false;
}

/// Problems that make an encoded file unfit to upload (empty list = ok).
List<String> validateOutput(Uint8List b, {required bool thumb}) {
  final p = <String>[];
  if (sniffFormat(b) == null) p.add('not jpeg/webp');
  final cap = thumb ? PhotoLimits.thumbMaxBytes : PhotoLimits.maxBytes;
  if (b.length > cap) p.add('too big: ${b.length} > $cap');
  if (b.isEmpty) p.add('empty');
  if (containsMetadata(b)) p.add('EXIF/XMP metadata present');
  return p;
}
