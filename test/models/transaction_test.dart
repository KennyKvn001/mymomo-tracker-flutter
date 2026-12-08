import 'package:flutter_test/flutter_test.dart';
import 'package:momoapp/models/transaction.dart';

// Synthetic SMS in MTN Rwanda's real shapes. Names and numbers are made up.
Transaction _momo(String sms) =>
    Transaction.fromSms(sms, messageDate: DateTime(2026, 12, 8))
        .firstWhere((t) => !t.isMokash);

void main() {
  group('Transaction.fromSms fee', () {
    test('reads a transfer fee written without a space before RWF', () {
      final t = _momo(
        '*165*S*1000 RWF transferred to Jane DOE (250700000000) at '
        '2026-12-08 12:51:57 .Fee: 20RWF.Balance: 10620RWF.*RW#',
      );
      expect(t.amount, 1000);
      expect(t.fee, 20);
    });

    test('adds the SMS and USSD fee to the main fee', () {
      final t = _momo(
        'TransactionId: 111 Your payment of 1000 RWF to SOME SHOP at IMBANK '
        'with token and ET Id:  SUCCESSFUL at 2026-12-06T18:50:44.816+02:00.'
        'Fee: 20 RWF, Additional Fee: 20 RWF for SMS and USSD. '
        'Balance 13080 RWF.',
      );
      expect(t.fee, 40);
    });

    test('reads "Fee was" and agent withdrawal fees', () {
      expect(
        _momo('TxId: C0FFEE1. Your payment of 5000 RWF to SHOP undefined 1 '
                'has been completed at 2026-12-08 10:01:00. Your new '
                'balance: 26,000 RWF. Fee was 100 RWF.')
            .fee,
        100,
      );
      expect(
        _momo('You have via agent: Jane AGENT (*********000), withdrawn '
                '20000 RWF at 2026-12-08 10:03:00 Balance: 4650 RWF. Fee: '
                '350 RWF. FT Id: 333.')
            .fee,
        350,
      );
    });

    test('money received and MoKash rows carry no fee', () {
      expect(
        _momo('You have received 25000 RWF from Jane DOE (*********123) at '
                '2026-12-08 14:00:51 . Balance:29920 RWF. FT Id: 1.')
            .fee,
        0,
      );
      final mokash = Transaction.fromSms(
        "Y'ello. RWF 5700 transferred to your Mokash account on 0:53 PM at "
        '08/12/2026. Your new Mokash account balance is RWF 76900.Ref 1',
        sender: 'MoKash',
        messageDate: DateTime(2026, 12, 8),
      ).single;
      expect(mokash.fee, 0);
    });
  });
}
