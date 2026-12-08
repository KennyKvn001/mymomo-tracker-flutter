import 'package:flutter_test/flutter_test.dart';
import 'package:momoapp/utils/format.dart';

void main() {
  group('displayDescription', () {
    test('strips a leading USSD code', () {
      expect(
        displayDescription('*165*S*1,000 RWF transferred to Jane Doe'),
        '1,000 RWF transferred to Jane Doe',
      );
      expect(
        displayDescription('*162*TxId:123*S*Your payment of 500 RWF'),
        'Your payment of 500 RWF',
      );
    });

    test('leaves normal text and inner stars alone', () {
      expect(
        displayDescription('You have received 5,000 RWF from Jo (*****123)'),
        'You have received 5,000 RWF from Jo (*****123)',
      );
    });
  });

  test('dayLabel names today and yesterday across a month boundary', () {
    final now = DateTime(2026, 12, 1, 9);
    expect(dayLabel(DateTime(2026, 12, 1, 1), now: now), 'Today');
    expect(dayLabel(DateTime(2026, 11, 30, 23), now: now), 'Yesterday');
  });
}
