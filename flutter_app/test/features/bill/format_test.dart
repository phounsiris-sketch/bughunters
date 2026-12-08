import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/bill/logic/format.dart';

import 'helpers.dart';

void main() {
  setUpAll(installTestI18n);

  group('money formatting (tests/ledger.test.js, money-parse.test.js)', () {
    test('no -0', () => expect(fmtLak(-0.4, '₭'), '0 ₭'));
    test('never 1000K', () => expect(fmtShort(999950, '₭'), '1M ₭'));
    test('999.5K', () => expect(fmtShort(999499, '₭'), '999.5K ₭'));
    test('1.25M', () => expect(fmtShort(1250000, '₭'), '1.25M ₭'));
    test('1B', () => expect(fmtShort(1e9, '₭'), '1B ₭'));
    test('small', () {
      expect(fmtShort(930, '₭'), '930 ₭');
      expect(fmtShort(0, '₭'), '0 ₭');
      expect(fmtShort(-0.2, '₭'), '0 ₭');
      expect(fmtShort(930000, '₭'), '930K ₭');
    });
    test('exact', () => expect(fmtLak(206000, '₭'), '206,000 ₭'));
    test('parseMoney', () {
      expect(parseMoney('1,234,567'), 1234567);
      expect(parseMoney('1.234.567'), 1234567);
      expect(parseMoney('1.234'), 1234);
      expect(parseMoney('12.5'), 12.5);
      expect(parseMoney('50000'), 50000);
      expect(parseMoney(''), 0);
      expect(parseMoney('abc'), 0);
      expect(parseMoney('-500'), 500);
    });
  });

  group('dates', () {
    test('fmtDate', () {
      expect(fmtDate('2026-10-01'), '1 Oct 2026');
      expect(fmtDate(''), '');
      expect(fmtDate('nope'), 'nope');
    });
    test('addDays crosses months and years', () {
      expect(addDays('2026-12-28', 7), '2027-01-04');
      expect(addDays('2026-02-25', 7), '2026-03-04');
      expect(addDays('2026-10-01', 0), '2026-10-01');
    });
    test('fmtHours', () {
      expect(fmtHours(2), '2h');
      expect(fmtHours(1.5), '1.5h');
    });
    test('fmtCloseTime is Bangkok time', () {
      // 2026-10-09 17:00 UTC = Fri 10 Oct 2026, 00:00 in Bangkok (a Saturday in 2026: weekday check by calendar)
      final ms = DateTime.utc(2026, 10, 9, 17).millisecondsSinceEpoch;
      expect(fmtCloseTime(ms), endsWith('10 Oct, 00:00'));
    });
    test('colorFor is stable', () {
      expect(colorFor('abc'), colorFor('abc'));
      expect(avatarColors, contains(colorFor('someone')));
    });
  });
}
