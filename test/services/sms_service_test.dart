import 'package:flutter_test/flutter_test.dart';
import 'package:momoapp/services/sms_service.dart';

// Synthetic SMS in MTN Rwanda's real shapes. Names and numbers are made up.
Map<String, Object> _sms(String address, String body, int minute) => {
      'address': address,
      'body': body,
      'date': DateTime(2026, 12, 8, 10, minute).millisecondsSinceEpoch,
    };

void main() {
  group('SmsService.snapshotFrom', () {
    test(
        'MoMo app payments, merchant debits, bank deposits and agent '
        'withdrawals are all read', () {
      final snapshot = SmsService.snapshotFrom([
        _sms(
            'M-Money',
            '*113*R*A bank deposit of 30000 RWF has been added to your mobile '
                'money account at 2026-12-08 10:00:00. Your NEW BALANCE :31000 '
                'RWF. rent.Thank you for using MTN MobileMoney.*EN#',
            0),
        _sms(
            'MoMoApp',
            'TxId: C0FFEE12345. Your payment of 5000 RWF to SOME SHOP LTD '
                'undefined 012345 has been completed at 2026-12-08 10:01:00. '
                'Your new balance: 26,000 RWF. Fee was 0 RWF.',
            1),
        _sms(
            'M-Money',
            "*164*S*Y'ello, A transaction of 1000 RWF by MTN RWANDACELL  "
                'LIMITED was completed at 2026-12-08 10:02:00. Balance:25000 '
                'RWF. Fee  0 RWF. FT Id: 111. ET  Id: 222.*RW#',
            2),
        _sms(
            'M-Money',
            'You have via agent: Jane AGENT (*********000), withdrawn 20000 '
                'RWF at 2026-12-08 10:03:00 Balance: 4650 RWF. Fee: 350 RWF. '
                'FT Id: 333.',
            3),
      ]);

      expect(snapshot.momo.map((t) => (t.amount, t.isIncoming)), [
        (20000, false),
        (1000, false),
        (5000, false),
        (30000, true),
      ]);
      expect(snapshot.momoBalance, 4650);
    });

    test(
        'a "Yello." MoKash withdrawal is a MoKash row and does not set the '
        'MoMo balance', () {
      final snapshot = SmsService.snapshotFrom([
        _sms(
            'M-Money',
            'You have received 15000 RWF from Jane DOE (*********123) at '
                '2026-12-08 10:00:00. Balance:16000 RWF. FT Id: 444.',
            0),
        _sms(
            'MoKash',
            'Yello. You have transferred RWF 15000 from your Mokash account '
                'on 08/12/2026 at 10:00 AM. Mokash balance is RWF 70000. '
                'Ref 444',
            1),
      ]);

      expect(snapshot.momoBalance, 16000);
      expect(snapshot.mokashBalance, 70000);
      expect(snapshot.mokash.single.isIncoming, isFalse);
    });

    test(
        'MoKash interest is incoming and loan offers, OTPs and failed '
        'transactions are ignored', () {
      final snapshot = SmsService.snapshotFrom([
        _sms(
            'Mokash',
            'Congratulations! Saving with MoKash earns you interest! You have '
                'received RWF  1,156.  New balance: RWF 81,156. Keep saving.',
            0),
        _sms(
            'MoKash',
            'Yello! Need quick cash? Dial *182*5*1# now and get your MoKash '
                'loan of up to Rwf 7200 instantly!',
            1),
        _sms(
            'Mokash',
            'Your loan limit is RWF 7200 Save more on MoKash to grow your '
                'loan limit!',
            2),
        _sms(
            'M-Money',
            "*143*R*Y'ello, the transaction with amount 10000 RWF for MTN "
                'RWANDACELL  LIMITED with message:  failed at 2026-12-08 '
                '10:03:00 .Please Contact MobileMoney HelpLine.*EN#',
            3),
        _sms(
            'M-Money',
            'Dear Customer, your Mobile Money Rwanda application one-time '
                'password is : 1234.',
            4),
      ]);

      expect(snapshot.momo, isEmpty);
      expect(snapshot.mokash.single.isIncoming, isTrue);
      expect(snapshot.mokash.single.amount, 1156);
      expect(snapshot.mokashBalance, 81156);
    });

    test(
        'a MoKash withdrawal with no MoKash SMS is inferred from the MoMo '
        'side and lowers the MoKash balance', () {
      final snapshot = SmsService.snapshotFrom([
        // Withdrawal with both SMS: teaches the user's own masked number.
        _sms(
            'M-Money',
            'You have received 10000 RWF from Jane DOE (*********123) at '
                '2026-12-08 10:00:00. Balance:10000 RWF. FT Id: 555.',
            0),
        _sms(
            'MoKash',
            "Y'ello. You have transferred RWF 10000 from your Mokash account "
                'on 08/12/2026 at 10:00 AM. Mokash balance is RWF 50000. '
                'Ref 555',
            1),
        // Withdrawal whose MoKash SMS never came.
        _sms(
            'M-Money',
            'You have received 20000 RWF from Jane DOE (*********123) at '
                '2026-12-08 10:05:00. Balance:30000 RWF. FT Id: 666.',
            5),
        // Money from someone else is not a MoKash withdrawal.
        _sms(
            'M-Money',
            'You have received 1000 RWF from John ROE (*********999) at '
                '2026-12-08 10:06:00. Balance:31000 RWF. FT Id: 777.',
            6),
      ]);

      expect(snapshot.mokash.map((t) => (t.amount, t.isIncoming)), [
        (20000, false),
        (10000, false),
      ]);
      expect(snapshot.mokashBalance, 30000);
      expect(snapshot.momoBalance, 31000);
    });

    test(
        'a deposit announced by both the combined M-Money SMS and the '
        'MoKash SMS is counted once', () {
      const ref = '32400000001';
      final snapshot = SmsService.snapshotFrom([
        _sms(
            'M-Money',
            '*162*TxId:$ref*S*Your payment of 5700 RWF to Mokash Savings with '
                'token  and ET Id: 1 was completed at 2026-12-08 10:00:00. Fee '
                "0 RWF. Balance: 4920 RWF . Message: - Y'ello. RWF 5700 "
                'transferred to your Mokash account on 10:00 AM at '
                '08/12/2026. Your new Mokash account balance is RWF 76900.'
                'Ref $ref. *RW#',
            0),
        _sms(
            'MoKash',
            "Y'ello. RWF 5700 transferred to your Mokash account on 10:00 AM "
                'at 08/12/2026. Your new Mokash account balance is RWF 76900.'
                'Ref $ref',
            1),
      ]);

      expect(snapshot.momo.single.isIncoming, isFalse);
      expect(snapshot.mokash.single.amount, 5700);
      expect(snapshot.momoBalance, 4920);
      expect(snapshot.mokashBalance, 76900);
    });
  });
}
