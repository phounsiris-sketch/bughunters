import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/logic/auth_errors.dart';
import 'package:godsmash/logic/format.dart';

void main() {
  test('longDate', () {
    expect(longDate('2026-12-07'), 'Mon 7 Dec 2026');
    expect(longDate(''), '-');
    expect(longDate('nonsense'), 'nonsense');
  });
  test('monthShort and dayOfMonth', () {
    expect(monthShort('2026-01-31'), 'Jan');
    expect(dayOfMonth('2026-01-31'), '31');
    expect(dayOfMonth('x'), '');
  });
  test('hoursText', () {
    expect(hoursText(2), '2 h');
    expect(hoursText(1.5), '1.5 h');
  });
  test('auth errors are plain words', () {
    expect(authErrorText('invalid-credential'), 'Wrong email or password.');
    expect(authErrorText('wrong-password'), 'Wrong email or password.');
    expect(authErrorText('too-many-requests'), contains('Too many'));
    expect(authErrorText('network-request-failed'), contains('internet'));
    expect(authErrorText('something-new'), contains('Could not sign in'));
  });
  test('db errors', () {
    expect(dbErrorText('[cloud_firestore/permission-denied] x'), contains('refused'));
    expect(dbErrorText('[cloud_firestore/unavailable] x'), contains('Cannot reach'));
  });
}
