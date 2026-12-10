import 'package:flutter_test/flutter_test.dart';
import 'package:godsmash/features/bill/logic/session_logic.dart';

void main() {
  group('receipt photos', () {
    test('receiptRefsOf lists only stored references', () {
      final s = {
        'courtReceipt': 'img:a',
        'shuttleReceipt': 'data:image/jpeg;base64,AAAA',
        'dinner': {'receiptUrl': 'img:b'},
        'otherCosts': [
          {'receipt': 'img:c'},
          {'receipt': null},
        ],
      };
      expect(receiptRefsOf(s), ['img:a', 'img:b', 'img:c']);
      expect(receiptRefsOf(null), isEmpty);
    });

    test('storeReceipts turns data URLs into references and leaves refs alone', () async {
      final data = <String, dynamic>{
        'courtReceipt': 'data:image/jpeg;base64,AAAA',
        'shuttleReceipt': 'img:keep',
        'dinner': {'receiptUrl': 'data:image/jpeg;base64,BBBB'},
        'otherCosts': [
          {'receipt': 'data:image/jpeg;base64,CCCC'},
          {'receipt': null},
        ],
      };
      var n = 0;
      final applied = <String>[];
      await storeReceipts(data, (u) async => 'img:n${n++}', apply: (f, i, r) => applied.add('$f${i ?? ''}=$r'));
      expect(data['courtReceipt'], 'img:n0');
      expect(data['shuttleReceipt'], 'img:keep');
      expect((data['dinner'] as Map)['receiptUrl'], 'img:n1');
      expect(((data['otherCosts'] as List)[0] as Map)['receipt'], 'img:n2');
      expect(applied, ['court=img:n0', 'dinner=img:n1', 'other0=img:n2']);
      expect(n, 3);
    });
  });
}
