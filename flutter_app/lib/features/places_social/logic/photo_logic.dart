import 'dart:typed_data';

/// Pure photo rules. Limits, size fitting and EXIF checks are taken from the `photos-storage` design
/// (flutter_photos/photo_logic.dart) and kept backend-free so a Cloud Storage backend can replace the
/// Firestore data-URL backend later by config (see photo_service.dart `PhotoStore`).

enum PhotoKind { avatar, story, gear, game, restaurant, qr, receipt }

class PhotoLimits {
  /// Stories kept until removed (web MAX_STORY)
  static const int story = 5;

  /// Gadgets (web: gear list max 10, each item one photo)
  static const int gear = 10;

  /// Hard rules of this app
  static const int maxLongSide = 1080;
  static const int targetBytes = 150 * 1024;

  /// firestore.rules images: data string < 900000 chars
  static const int ruleMaxChars = 900000;
  static const List<int> qualityLadder = [75, 65, 55, 45];

  static int? maxCount(PhotoKind k) => switch (k) {
        PhotoKind.story => story,
        PhotoKind.gear => gear,
        _ => null,
      };
}

/// How a kind is resized. [side] never exceeds [PhotoLimits.maxLongSide]; the web used 256 (avatar crop), 500 (gear),
/// 600 (QR, must stay scannable), 800 (game, restaurant), 1000 (story, receipt).
class PhotoSpec {
  const PhotoSpec(this.side, {this.square = false});
  final int side;
  final bool square;
}

PhotoSpec specOf(PhotoKind k) => switch (k) {
      PhotoKind.avatar => const PhotoSpec(256, square: true),
      PhotoKind.gear => const PhotoSpec(500),
      PhotoKind.qr => const PhotoSpec(600),
      PhotoKind.game || PhotoKind.restaurant => const PhotoSpec(800),
      PhotoKind.story || PhotoKind.receipt => const PhotoSpec(1000),
    };

/// kind string stored in images/ID.kind (web: story, gear, game, restaurant)
String imageKindOf(PhotoKind k) => k.name;

class PhotoLimitError implements Exception {
  PhotoLimitError(this.message);
  final String message;
  @override
  String toString() => 'PhotoLimitError: $message';
}

/// Long side scaled down to [maxLong]; never upscales; at least 1 px.
({int w, int h}) fitLongSide(int w, int h, int maxLong) {
  final long = w > h ? w : h;
  if (long <= maxLong) return (w: w, h: h);
  final s = maxLong / long;
  int r(int x) => (x * s).round() < 1 ? 1 : (x * s).round();
  return (w: r(w), h: r(h));
}

/// 'jpeg' | 'webp' | 'png' | null from the magic bytes (never the file extension)
String? sniffFormat(Uint8List b) {
  if (b.length > 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) return 'jpeg';
  if (b.length > 12 && b[0] == 0x52 && b[1] == 0x49 && b[2] == 0x46 && b[3] == 0x46 && b[8] == 0x57 && b[9] == 0x45 && b[10] == 0x42 && b[11] == 0x50) {
    return 'webp';
  }
  if (b.length > 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return 'png';
  return null;
}

bool _eq(Uint8List b, int o, String s) {
  if (o + s.length > b.length) return false;
  for (var i = 0; i < s.length; i++) {
    if (b[o + i] != s.codeUnitAt(i)) return false;
  }
  return true;
}

/// True when the file still carries EXIF / XMP (GPS lives there).
/// JPEG: an APP1 segment "Exif" or the XMP namespace. WebP: an EXIF or XMP chunk.
bool containsMetadata(Uint8List b) {
  final f = sniffFormat(b);
  if (f == 'jpeg') {
    var i = 2;
    while (i + 4 <= b.length) {
      if (b[i] != 0xFF) return false;
      final m = b[i + 1];
      if (m == 0xDA || m == 0xD9) return false;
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

/// Problems that make an encoded file unfit to store (empty list = ok)
List<String> validateOutput(Uint8List b, {int maxBytes = PhotoLimits.targetBytes}) {
  final p = <String>[];
  if (b.isEmpty) p.add('empty');
  if (sniffFormat(b) == null) p.add('not jpeg/webp/png');
  if (b.length > maxBytes) p.add('too big: ${b.length} > $maxBytes');
  if (containsMetadata(b)) p.add('EXIF/XMP metadata present');
  return p;
}

/// Plan of a list change: the new list and the image refs that become garbage once the list is saved.
class ListPlan<T> {
  ListPlan(this.list, this.garbage);
  final List<T> list;
  final List<String> garbage;
}

/// Story entry as the web stores it: {img: "img:ID", at}
class StoryItem {
  const StoryItem(this.img, this.at);
  final String img;
  final int at;
  Map<String, dynamic> toMap() => {'img': img, 'at': at};
}

List<StoryItem> storyFromRaw(Object? v) => [
      if (v is List)
        for (final e in v)
          if (e is Map && e['img'] is String) StoryItem(e['img'] as String, (e['at'] as num?)?.toInt() ?? 0),
    ];

/// Add a story photo. Throws [PhotoLimitError] when 5 are kept already.
ListPlan<StoryItem> planStoryAdd(List<StoryItem> cur, String ref, int at) {
  if (cur.length >= PhotoLimits.story) throw PhotoLimitError('limit of ${PhotoLimits.story} reached');
  return ListPlan([...cur, StoryItem(ref, at)], const []);
}

/// Remove story photo [index]: the old image doc is garbage (deleted after the list is saved)
ListPlan<StoryItem> planStoryRemove(List<StoryItem> cur, int index) {
  if (index < 0 || index >= cur.length) return ListPlan(cur, const []);
  final next = [...cur]..removeAt(index);
  return ListPlan(next, [cur[index].img]);
}

/// Replace a single photo field (avatar, gear photo, game photo): the old ref is garbage when it differs
List<String> garbageOnReplace(String? oldRef, String? newRef) =>
    oldRef != null && oldRef.startsWith('img:') && oldRef != newRef ? [oldRef] : const [];

/// May another gadget be added? (10 max)
bool canAddGear(int count) => count < PhotoLimits.gear;
