import 'package:flutter_test/flutter_test.dart';
import 'package:momoapp/services/payment_service.dart';

void main() {
  group('normalizeMtnNumber', () {
    test('accepts MTN numbers in the forms contacts store them', () {
      for (final raw in [
        '0788123456',
        '+250 788 123 456',
        '250788123456',
        '0788-123-456',
        '788123456',
        '(079) 912 3456',
      ]) {
        expect(normalizeMtnNumber(raw), anyOf('0788123456', '0799123456'),
            reason: raw);
      }
    });

    test('refuses non-MTN and malformed numbers', () {
      for (final raw in ['0722123456', '0731234567', '078812345', '', 'abc']) {
        expect(normalizeMtnNumber(raw), isNull, reason: raw);
      }
    });
  });

  group('sendMoneyCode', () {
    test('builds the MTN send-money USSD code', () {
      expect(sendMoneyCode('0788123456', 1500), '*182*1*1*0788123456*1500#');
    });

    test('refuses anything that could change the dialled code', () {
      expect(() => sendMoneyCode('0788*1#', 100), throwsArgumentError);
      expect(() => sendMoneyCode('0788123456', 0), throwsArgumentError);
      expect(() => sendMoneyCode('0788123456', -5), throwsArgumentError);
    });
  });

  group('payCodeUssd', () {
    test('builds the MoMo Pay USSD code for a merchant or personal code', () {
      expect(payCodeUssd('123456', 2000), '*182*8*1*123456*2000#');
    });

    test('refuses anything that could change the dialled code', () {
      expect(() => payCodeUssd('12*3#', 100), throwsArgumentError);
      expect(() => payCodeUssd('12', 100), throwsArgumentError);
      expect(() => payCodeUssd('123456', 0), throwsArgumentError);
    });
  });

  group('eKash', () {
    test('normalizeAirtelNumber accepts only Airtel numbers', () {
      expect(normalizeAirtelNumber('+250 738 123 456'), '0738123456');
      expect(normalizeAirtelNumber('0722123456'), '0722123456');
      expect(normalizeAirtelNumber('0788123456'), isNull);
    });

    test('ekashCode builds the eKash USSD code and refuses bad input', () {
      expect(ekashCode('0738123456', 1500), '*182*1*2*0738123456*1500#');
      expect(() => ekashCode('0788123456', 1500), throwsArgumentError);
      expect(() => ekashCode('0738*1#', 1500), throwsArgumentError);
      expect(() => ekashCode('0738123456', 0), throwsArgumentError);
    });

    test('ekashBankCode puts a digits-only account in the eKash code', () {
      expect(ekashBankCode('400123456', 7000), '*182*1*2*400123456*7000#');
      expect(() => ekashBankCode('400*1#', 7000), throwsArgumentError);
      expect(() => ekashBankCode('', 7000), throwsArgumentError);
      expect(() => ekashBankCode('400123456', 0), throwsArgumentError);
    });
  });

  group('MoKash', () {
    test('save and withdraw codes carry the amount', () {
      expect(mokashSaveCode(5000), '*182*5*1*1*1*5000#');
      expect(mokashWithdrawCode(1200), '*182*5*1*1*2*1200#');
      expect(() => mokashSaveCode(0), throwsArgumentError);
      expect(() => mokashWithdrawCode(-5), throwsArgumentError);
    });
  });
}
