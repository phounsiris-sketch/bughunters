// Run: dart test flutter_photos/photo_logic_test.dart   (needs `test` in dev_dependencies)
import 'dart:typed_data';
import 'package:test/test.dart';
import 'photo_logic.dart';

Uint8List jpeg({bool exif = false}) => Uint8List.fromList([
      0xFF, 0xD8,
      if (exif) ...[0xFF, 0xE1, 0x00, 0x08, 0x45, 0x78, 0x69, 0x66, 0x00, 0x00],
      0xFF, 0xDB, 0x00, 0x04, 0x00, 0x00,
      0xFF, 0xDA, 0x00, 0x02, 0x01, 0x02,
    ]);

Uint8List webp({bool exif = false}) {
  final b = <int>[0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50, 0x56, 0x50, 0x38, 0x20, 2, 0, 0, 0, 1, 2];
  if (exif) b.addAll([0x45, 0x58, 0x49, 0x46, 2, 0, 0, 0, 9, 9]);
  return Uint8List.fromList(b);
}

void main() {
  test('fitLongSide scales down, keeps ratio, never upscales', () {
    expect(fitLongSide(4000, 3000, 1080), (w: 1080, h: 810));
    expect(fitLongSide(3000, 4000, 1080), (w: 810, h: 1080));
    expect(fitLongSide(800, 600, 1080), (w: 800, h: 600));
    expect(fitLongSide(10000, 1, 1080).h, 1);
  });

  test('paths follow the storage.rules layout', () {
    expect(storagePath('u1', PhotoKind.profile, 'main', 'a', thumb: false), 'users/u1/profile/main_a');
    expect(storagePath('u1', PhotoKind.gadget, 'g3', 'b', thumb: true), 'users/u1/gadgets/g3/thumb_b');
    expect(storagePath('u1', PhotoKind.story, 's4', 'a', thumb: false), 'users/u1/stories/s4/main_a');
  });

  test('add fills the first free slot, 11th gadget and 6th story are refused', () {
    var idx = const PhotoIndex();
    for (var i = 0; i < 10; i++) {
      final p = planPut('u', idx, PhotoKind.gadget, at: i, w: 1, h: 1);
      expect(p.slot, 'g$i');
      expect(p.filesToDelete, isEmpty);
      idx = p.newIndex;
    }
    expect(() => planPut('u', idx, PhotoKind.gadget, at: 1, w: 1, h: 1), throwsA(isA<PhotoLimitError>()));
    var s = const PhotoIndex();
    for (var i = 0; i < 5; i++) {
      s = planPut('u', s, PhotoKind.story, at: i, w: 1, h: 1).newIndex;
    }
    expect(() => planPut('u', s, PhotoKind.story, at: 1, w: 1, h: 1), throwsA(isA<PhotoLimitError>()));
  });

  test('replace uploads the other version and queues the old files for delete', () {
    var idx = planPut('u', const PhotoIndex(), PhotoKind.gadget, at: 1, w: 1, h: 1).newIndex;
    final p = planPut('u', idx, PhotoKind.gadget, slot: 'g0', at: 2, w: 1, h: 1);
    expect(p.newVersion, 'b');
    expect(p.filesToUpload, ['users/u/gadgets/g0/main_b', 'users/u/gadgets/g0/thumb_b']);
    expect(p.filesToDelete, ['users/u/gadgets/g0/main_a', 'users/u/gadgets/g0/thumb_a']);
    expect(p.newIndex.gadgets.length, 1);
    final p2 = planPut('u', p.newIndex, PhotoKind.gadget, slot: 'g0', at: 3, w: 1, h: 1);
    expect(p2.newVersion, 'a'); // alternates back
  });

  test('profile: one photo, add == replace', () {
    final a = planPut('u', const PhotoIndex(), PhotoKind.profile, at: 1, w: 1, h: 1);
    expect(a.newIndex.profile!.v, 'a');
    final b = planPut('u', a.newIndex, PhotoKind.profile, at: 2, w: 1, h: 1);
    expect(b.newIndex.profile!.v, 'b');
    expect(b.filesToDelete, ['users/u/profile/main_a', 'users/u/profile/thumb_a']);
  });

  test('remove drops the entry and lists its files; removing nothing is a no-op', () {
    final idx = planPut('u', const PhotoIndex(), PhotoKind.story, at: 1, w: 1, h: 1).newIndex;
    final r = planRemove('u', idx, PhotoKind.story, slot: 's0');
    expect(r.newIndex.stories, isEmpty);
    expect(r.filesToDelete.length, 2);
    expect(planRemove('u', r.newIndex, PhotoKind.story, slot: 's0').filesToDelete, isEmpty);
  });

  test('orphans = stored files the index does not reference, minus protected', () {
    final idx = planPut('u', const PhotoIndex(), PhotoKind.gadget, at: 1, w: 1, h: 1).newIndex;
    final stored = ['users/u/gadgets/g0/main_a', 'users/u/gadgets/g0/thumb_a', 'users/u/gadgets/g0/main_b', 'users/u/gadgets/g1/main_a'];
    expect(findOrphans('u', idx, stored, protectedPaths: {'users/u/gadgets/g1/main_a'}), ['users/u/gadgets/g0/main_b']);
  });

  test('index round-trips through a map', () {
    final idx = planPut('u', const PhotoIndex(), PhotoKind.gadget, at: 5, w: 100, h: 80).newIndex;
    expect(PhotoIndex.fromMap(idx.toMap()).gadgets.first.w, 100);
  });

  test('sniffFormat and metadata detection', () {
    expect(sniffFormat(jpeg()), 'jpeg');
    expect(sniffFormat(webp()), 'webp');
    expect(sniffFormat(Uint8List.fromList([1, 2, 3, 4])), isNull);
    expect(containsMetadata(jpeg()), isFalse);
    expect(containsMetadata(jpeg(exif: true)), isTrue);
    expect(containsMetadata(webp()), isFalse);
    expect(containsMetadata(webp(exif: true)), isTrue);
  });

  test('validateOutput enforces format, size caps and clean metadata', () {
    expect(validateOutput(jpeg(), thumb: false), isEmpty);
    expect(validateOutput(jpeg(exif: true), thumb: false), isNotEmpty);
    expect(validateOutput(Uint8List(5), thumb: false), isNotEmpty);
    final big = Uint8List(PhotoLimits.maxBytes + 1)..setRange(0, 4, [0xFF, 0xD8, 0xFF, 0xDA]);
    expect(validateOutput(big, thumb: false), isNotEmpty);
    final bigThumb = Uint8List(PhotoLimits.thumbMaxBytes + 1)..setRange(0, 4, [0xFF, 0xD8, 0xFF, 0xDA]);
    expect(validateOutput(bigThumb, thumb: true), isNotEmpty);
  });
}
