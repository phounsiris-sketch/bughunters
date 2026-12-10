import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/core/core.dart';
import 'package:godsmash/core/ui/ui.dart';
import 'package:material_ui/material_ui.dart';

// 1x1 transparent PNG
const _png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

UserDoc _user(String id, {String name = 'Mali', String? photo, String? frame}) =>
    UserDoc(id, {'displayName': name, 'email': '', 'avatarUrl': ?photo, 'frame': ?frame});

Future<void> _pump(WidgetTester tester, Widget child, Map<String, UserDoc> users) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [usersByIdProvider.overrideWithValue(users)],
    child: MaterialApp(home: Scaffold(body: Center(child: child))),
  ));
  await tester.pump();
  await tester.pump();
}

GsAvatar _avatar(WidgetTester tester) => tester.widget<GsAvatar>(find.byType(GsAvatar));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('photo: the user data URL becomes the image', (tester) async {
    await _pump(tester, const GsPersonAvatar(uid: 'u1', size: 40), {'u1': _user('u1', photo: 'data:image/png;base64,$_png')});
    final a = _avatar(tester);
    expect(a.image, isA<MemoryImage>());
    expect(a.size, 40);
    expect(a.frame, GsAvatarFrame.none);
  });

  testWidgets('no photo: the first letter on the person colour', (tester) async {
    await _pump(tester, const GsPersonAvatar(uid: 'u1', size: 30), {'u1': _user('u1')});
    final a = _avatar(tester);
    expect(a.image, isNull);
    expect(a.name, 'Mali');
    expect(a.uid, 'u1');
    expect(find.text('M'), findsOneWidget);
  });

  testWidgets('unknown person uses the fallback name', (tester) async {
    await _pump(tester, const GsPersonAvatar(uid: 'zz', fallbackName: 'Kham'), {});
    expect(find.text('K'), findsOneWidget);
  });

  testWidgets('practice player shows its number', (tester) async {
    await _pump(tester, const GsPersonAvatar(uid: '__p3__', size: 26), {});
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('frame: own frame by default, "" removes it, a word overrides it', (tester) async {
    final users = {'u1': _user('u1', frame: 'neon')};
    await _pump(tester, const GsPersonAvatar(uid: 'u1', size: 40), users);
    expect(_avatar(tester).frame, GsAvatarFrame.neon);
    await _pump(tester, const GsPersonAvatar(uid: 'u1', size: 40, frame: ''), users);
    expect(_avatar(tester).frame, GsAvatarFrame.none);
    await _pump(tester, const GsPersonAvatar(uid: 'u1', size: 40, frame: 'gold'), users);
    expect(_avatar(tester).frame, GsAvatarFrame.gold);
  });

  testWidgets('big gold shows the crown, big court the shuttle, small none', (tester) async {
    final users = {'u1': _user('u1', frame: 'gold'), 'u2': _user('u2', frame: 'court')};
    await _pump(tester, const GsPersonAvatar(uid: 'u1', size: 64), users);
    expect(find.byKey(const ValueKey('gs-crown')), findsOneWidget);
    await _pump(tester, const GsPersonAvatar(uid: 'u2', size: 64), users);
    expect(find.byKey(const ValueKey('gs-shuttle')), findsOneWidget);
    await _pump(tester, const GsPersonAvatar(uid: 'u2', size: 40), users);
    expect(find.byKey(const ValueKey('gs-shuttle')), findsNothing);
    await _pump(tester, const GsPersonAvatar(uid: 'u1', size: 20), users);
    expect(_avatar(tester).frame, GsAvatarFrame.gold); // the widget keeps the word, GsAvatar draws no ring under 22
    expect(find.byKey(const ValueKey('gs-crown')), findsNothing);
  });

  testWidgets('GsPersonName shows avatar and name together', (tester) async {
    await _pump(tester, const GsPersonName('u1'), {'u1': _user('u1', name: 'Bounmy')});
    expect(find.byType(GsAvatar), findsOneWidget);
    expect(find.text('Bounmy'), findsOneWidget);
  });

  test('gsMockDigit', () {
    expect(gsMockDigit('__p6__'), '6');
    expect(gsMockDigit('__p7__'), isNull);
    expect(gsMockDigit(null), isNull);
  });
}
