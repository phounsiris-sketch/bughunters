import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/features/places_social/logic/photo_logic.dart';
import 'package:godsmash/features/places_social/logic/push_contract.dart';
import 'package:godsmash/features/places_social/services/photo_service.dart';
import 'package:godsmash/features/places_social/services/push_service.dart';
import 'package:image/image.dart' as img;

class FakeBackend implements WriteBackend {
  final List<List<WriteOp>> commits = [];
  int _n = 0;
  @override
  String newId(String collectionPath) => 'id${++_n}';
  @override
  Future<void> commit(List<WriteOp> ops) async => commits.add(List.of(ops));
  @override
  Future<bool> createIfAbsent(String path, Map<String, dynamic> data) async => true;
  Iterable<WriteOp> get ops => commits.expand((c) => c);
}

final testEnv = AppEnv.parse(envName: 'test', testApiKey: 'k', testAppId: 'a', testSenderId: 's');
GsRepos reposFor(AppEnv env, FakeBackend b) => GsRepos(env: env, db: () => throw StateError('no database in unit tests'), backend: b);

/// A noisy photo with EXIF (camera + GPS-like data) like a phone camera makes
Uint8List phonePhoto(int w, int h) {
  final rnd = math.Random(7);
  final im = img.Image(width: w, height: h);
  for (final p in im) {
    p
      ..r = rnd.nextInt(256)
      ..g = (p.x * 255 ~/ w)
      ..b = (p.y * 255 ~/ h);
  }
  im.exif.imageIfd['Make'] = 'TestCam';
  im.exif.gpsIfd['GPSLatitudeRef'] = 'N';
  return Uint8List.fromList(img.encodeJpg(im, quality: 95));
}

class FakeGateway implements PushGateway {
  bool granted = true;
  String? tokenValue = 'tok:abc_1-2';
  final refresh = StreamController<String>.broadcast();
  final opened = StreamController<Map<String, dynamic>>.broadcast();
  bool deleted = false;
  Map<String, dynamic>? initial;
  @override
  Future<bool> requestPermission() async => granted;
  @override
  Future<String?> getToken() async => tokenValue;
  @override
  Stream<String> get onTokenRefresh => refresh.stream;
  @override
  Future<void> deleteToken() async => deleted = true;
  @override
  Future<Map<String, dynamic>?> initialMessageData() async => initial;
  @override
  Stream<Map<String, dynamic>> get onOpenedData => opened.stream;
  @override
  Stream<Map<String, dynamic>> get onForegroundData => const Stream.empty();
  @override
  Future<String> appVersion() async => '1.0.3+12';
  @override
  bool get isIos => false;
  @override
  Future<void> showLocal({required String title, required String body, required Map<String, dynamic> data}) async {}
}

void main() {
  group('photo rules (from the photos-storage design)', () {
    test('limits: 5 stories, 10 gadgets, 1080 px, 150 KB', () {
      expect(PhotoLimits.story, 5);
      expect(PhotoLimits.gear, 10);
      expect(PhotoLimits.maxLongSide, 1080);
      expect(PhotoLimits.targetBytes, 150 * 1024);
      expect(PhotoLimits.maxCount(PhotoKind.story), 5);
      expect(PhotoLimits.maxCount(PhotoKind.avatar), isNull);
      expect(canAddGear(9), isTrue);
      expect(canAddGear(10), isFalse);
    });
    test('every kind stays at or under 1080 px', () {
      for (final k in PhotoKind.values) {
        expect(specOf(k).side, lessThanOrEqualTo(1080));
      }
    });
    test('fitLongSide never upscales', () {
      expect(fitLongSide(4000, 3000, 1080), (w: 1080, h: 810));
      expect(fitLongSide(300, 200, 1080), (w: 300, h: 200));
      expect(fitLongSide(5000, 1, 1080).h, 1);
    });
    test('story plan: add up to 5, remove returns the image doc as garbage', () {
      var l = <StoryItem>[];
      for (var i = 0; i < 5; i++) {
        l = planStoryAdd(l, 'img:s$i', i).list;
      }
      expect(() => planStoryAdd(l, 'img:s5', 6), throwsA(isA<PhotoLimitError>()));
      final p = planStoryRemove(l, 2);
      expect(p.list.length, 4);
      expect(p.garbage, ['img:s2']);
      expect(planStoryRemove(l, 9).garbage, isEmpty);
      expect(planStoryAdd(const [], 'img:a', 5).list.first.toMap(), {'img': 'img:a', 'at': 5});
      expect(storyFromRaw([{'img': 'img:x', 'at': 3}, 'junk', {'no': 1}]).length, 1);
    });
    test('replace deletes the old ref only when it is an image doc that changed', () {
      expect(garbageOnReplace('img:old', 'img:new'), ['img:old']);
      expect(garbageOnReplace('img:old', 'img:old'), isEmpty);
      expect(garbageOnReplace('data:image/jpeg;base64,AA', 'img:n'), isEmpty);
      expect(garbageOnReplace(null, 'img:n'), isEmpty);
    });
    test('format sniffing and EXIF detection', () {
      final src = phonePhoto(200, 100);
      expect(sniffFormat(src), 'jpeg');
      expect(containsMetadata(src), isTrue, reason: 'the test photo really carries EXIF');
      expect(sniffFormat(Uint8List.fromList([1, 2, 3])), isNull);
      expect(validateOutput(src, maxBytes: 10 * 1024 * 1024), contains('EXIF/XMP metadata present'));
      expect(validateOutput(Uint8List(0)), contains('empty'));
    });
  });

  group('compression', () {
    test('a 3000x2000 phone photo: max 1080 px, <= 150 KB, no EXIF/GPS, still a jpeg', () async {
      final src = phonePhoto(3000, 2000);
      final out = await const DartPhotoCompressor().compress(src, PhotoKind.story);
      final im = img.decodeJpg(out)!;
      expect(math.max(im.width, im.height), lessThanOrEqualTo(1000));
      expect(out.length, lessThanOrEqualTo(150 * 1024));
      expect(containsMetadata(out), isFalse);
      expect(sniffFormat(out), 'jpeg');
      expect(validateOutput(out), isEmpty);
    });
    test('avatar is a 256 px centre-cropped square', () async {
      final out = await const DartPhotoCompressor().compress(phonePhoto(900, 600), PhotoKind.avatar);
      final im = img.decodeJpg(out)!;
      expect([im.width, im.height], [256, 256]);
    });
    test('small photos are not upscaled; not an image is refused', () async {
      final out = await const DartPhotoCompressor().compress(phonePhoto(120, 80), PhotoKind.gear);
      final im = img.decodeJpg(out)!;
      expect([im.width, im.height], [120, 80]);
      expect(() => const DartPhotoCompressor().compress(Uint8List.fromList([1, 2, 3, 4]), PhotoKind.story), throwsFormatException);
    });
  });

  group('inline image store (images/{id}, "img:ID")', () {
    test('saves the web shape through the guarded writer and returns img:<id>', () async {
      final be = FakeBackend();
      final store = InlineImageStore(reposFor(testEnv, be), nowMs: () => 42);
      final ref = await PhotoService(store: store, nowMs: () => 42).put('u1', PhotoKind.gear, phonePhoto(400, 300));
      expect(ref, 'img:id1');
      final op = be.ops.single as SetOp;
      expect(op.path, 'images/id1');
      expect(op.data.keys.toSet(), {'data', 'kind', 'createdBy', 'createdAt'});
      expect(op.data['kind'], 'gear');
      expect(op.data['createdBy'], 'u1');
      expect(op.data['createdAt'], 42);
      final data = op.data['data'] as String;
      expect(RegExp(r'^data:image/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$').hasMatch(data), isTrue, reason: 'the images rule');
      expect(data.length, lessThan(900000));
      expect(decodeDataUrl(data), isNotNull);
      expect(await store.load(ref), isNotNull, reason: 'served from the memory cache after saving');
    });
    test('delete removes the image doc; a plain https or data URL is ignored; live read-only refuses', () async {
      final be = FakeBackend();
      final store = InlineImageStore(reposFor(testEnv, be));
      await store.delete('img:abc');
      expect((be.ops.single as DeleteOp).path, 'images/abc');
      await store.delete('https://x/y.jpg');
      await store.delete('data:image/jpeg;base64,AA');
      expect(be.ops.length, 1);
      final live = InlineImageStore(reposFor(AppEnv.parse(envName: 'live'), FakeBackend()));
      expect(() => live.save(Uint8List.fromList([0xFF, 0xD8, 0xFF, 1]), kind: PhotoKind.story, uid: 'u'), throwsA(isA<LiveWriteBlocked>()));
      expect(() => live.delete('img:abc'), throwsA(isA<LiveWriteBlocked>()));
    });
    test('story add: 5 max, 6th refused before anything is uploaded', () async {
      final be = FakeBackend();
      final svc = PhotoService(store: InlineImageStore(reposFor(testEnv, be)), nowMs: () => 1);
      final full = [for (var i = 0; i < 5; i++) StoryItem('img:s$i', i)];
      await expectLater(svc.planAddStory('u', full, phonePhoto(100, 100)), throwsA(isA<PhotoLimitError>()));
      expect(be.ops, isEmpty);
      final plan = await svc.planAddStory('u', full.take(4).toList(), phonePhoto(100, 100));
      expect(plan.list.length, 5);
      expect(plan.list.last.img, 'img:id1');
      await svc.discard(['img:old1', 'img:old2']);
      expect(be.ops.whereType<DeleteOp>().map((o) => o.path), ['images/old1', 'images/old2']);
    });
    test('the backend is chosen by config (default inline)', () {
      expect(configuredPhotoBackend, PhotoBackendKind.firestoreInline);
    });
  });

  group('push contract (push-native NATIVE-TOKENS.md)', () {
    test('token doc: platform, token, updatedAt, appVersion, at; merged', () {
      final d = pushTokenDoc(lang: 'la', platform: 'android', token: 'tok:1', nowMs: 5, appVersion: '1.0.3+12');
      expect(d, {
        'lang': 'la',
        'updatedAt': 5,
        'tokens': {
          'tok:1': {'platform': 'android', 'token': 'tok:1', 'updatedAt': 5, 'at': 5, 'appVersion': '1.0.3+12'},
        },
      });
      expect(pushChannelId, 'godsmash_default');
      expect(pushPlatform(true), 'ios');
      expect(pushPlatform(false), 'android');
      expect(tokenFieldPath('a:b_c-d'), 'tokens.a:b_c-d');
    });
    test('tap payload -> app target', () {
      expect(pushTargetFor({'route': 'session', 'id': 's1'}).path, '/session/s1');
      expect(pushTargetFor({'route': 'session', 'id': ''}).path, '/games');
      expect(pushTargetFor({'route': 'group', 'id': 'g9'}), const PushTarget('/home', switchGroupId: 'g9'));
      expect(pushTargetFor({'route': 'polls'}).path, '/polls');
      expect(pushTargetFor({'route': 'payments'}).path, '/payments');
      expect(pushTargetFor({'route': 'public'}).path, '/public');
      expect(pushTargetFor({'route': 'buddies'}).path, '/public?tab=buddies');
      expect(pushTargetFor({'route': 'settings'}).path, '/settings');
      expect(pushTargetFor({'route': 'home'}).path, '/home');
      expect(pushTargetFor({}).path, '/home');
      expect(pushTargetFor({'route': 'nope'}).path, '/home');
    });
    test('foreground local payload "route|id" round trips', () {
      expect(localPayload({'route': 'session', 'id': 's1'}), 'session|s1');
      expect(dataFromLocalPayload('session|s1'), {'route': 'session', 'id': 's1'});
      expect(dataFromLocalPayload(null), {'route': 'home', 'id': ''});
    });
  });

  group('push service', () {
    test('enable merges the token into pushTokens/{uid} (guarded), refresh saves again', () async {
      final be = FakeBackend(), gw = FakeGateway();
      final svc = PushService(repos: reposFor(testEnv, be), gateway: gw, nowMs: () => 7);
      expect(await svc.enable('u1', 'en'), isTrue);
      final op = be.ops.single as SetOp;
      expect(op.path, 'pushTokens/u1');
      expect(op.merge, isTrue);
      expect((op.data['tokens'] as Map).keys, ['tok:abc_1-2']);
      gw.refresh.add('tok:new');
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(be.ops.length, 2);
      expect(((be.ops.last as SetOp).data['tokens'] as Map).keys, ['tok:new']);
      expect(svc.token, 'tok:new');
    });
    test('permission refused or no token: nothing is written', () async {
      final be = FakeBackend(), gw = FakeGateway()..granted = false;
      final svc = PushService(repos: reposFor(testEnv, be), gateway: gw);
      expect(await svc.enable('u1', 'en'), isFalse);
      gw.granted = true;
      gw.tokenValue = null;
      expect(await svc.enable('u1', 'en'), isFalse);
      expect(be.ops, isEmpty);
    });
    test('disable removes only this device entry and deletes the FCM token', () async {
      final be = FakeBackend(), gw = FakeGateway();
      final svc = PushService(repos: reposFor(testEnv, be), gateway: gw);
      await svc.enable('u1', 'en');
      await svc.disable('u1');
      final up = be.ops.whereType<UpdateOp>().single;
      expect(up.path, 'pushTokens/u1');
      expect(up.fields, {'tokens.tok:abc_1-2': FieldOp.delete});
      expect(gw.deleted, isTrue);
    });
    test('live read-only build: enabling push refuses to write', () async {
      final svc = PushService(repos: reposFor(AppEnv.parse(envName: 'live'), FakeBackend()), gateway: FakeGateway());
      await expectLater(svc.enable('u1', 'en'), throwsA(isA<LiveWriteBlocked>()));
    });
    test('tap routing: killed app, background tap', () async {
      final gw = FakeGateway()..initial = {'route': 'polls'};
      final svc = PushService(repos: reposFor(testEnv, FakeBackend()), gateway: gw);
      final got = <PushTarget>[];
      final sub = await svc.attachTapRouting(got.add);
      expect(got.single.path, '/polls');
      gw.opened.add({'route': 'session', 'id': 'abc'});
      await Future<void>.delayed(Duration.zero);
      expect(got.last.path, '/session/abc');
      await sub.cancel();
      expect(jsonEncode(got.length), '2');
    });
  });
}
