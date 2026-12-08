import 'package:flutter_test/flutter_test.dart';
import 'package:momoapp/models/expense_category.dart';
import 'package:momoapp/models/transaction.dart';

// Synthetic SMS in MTN Rwanda's shape. Names and numbers are made up.
Transaction _parseOne(String sms) =>
    Transaction.fromSms(sms, messageDate: DateTime(2026, 12, 3)).single;

void main() {
  group('ExpenseCategory.of', () {
    test('person-to-person transfer is "Sent to people"', () {
      final t = _parseOne(
        '*165*S*5,000 RWF transferred to Jane Doe (250700000000) from 11111111 '
        'at 2026-12-03 10:00:00 . Fee was: 100 RWF. New balance: 20,000 RWF.',
      );
      expect(t.isIncoming, isFalse);
      expect(ExpenseCategory.of(t), ExpenseCategory.transfer);
      expect(isSpending(t), isTrue);
    });

    test('airtime payment wins over the generic payment rule', () {
      final t = _parseOne(
        'Your payment of 500 RWF to MTN Rwandacell airtime has been completed '
        'at 2026-12-03 10:00:00. Your new balance: 19,500 RWF. Fee was 0 RWF.',
      );
      expect(ExpenseCategory.of(t), ExpenseCategory.airtime);
    });

    test('MTN voice pack bought by merchant debit is airtime', () {
      final t = _parseOne(
        "*164*S*Y'ello, A transaction of 5000 RWF by Voice Pack MTN was "
        'completed at 2026-12-03 10:00:00. Balance:47749 RWF. Fee 0 RWF. '
        'FT Id: 111. ET Id: 222.*RW#',
      );
      expect(ExpenseCategory.of(t), ExpenseCategory.airtime);
    });

    test('Cash Power payment is electricity', () {
      final t = _parseOne(
        'Your payment of 5,000 RWF to MTN Cash Power with token 1234-5678 has '
        'been completed at 2026-12-03 10:00:00. Your new balance: 14,500 RWF.',
      );
      expect(ExpenseCategory.of(t), ExpenseCategory.electricity);
    });

    test('merchant payment is "Payments"', () {
      final t = _parseOne(
        'TxId: 222. Your payment of 2,000 RWF to Corner Shop 4321 has been '
        'completed at 2026-12-03 10:00:00. Your new balance: 12,500 RWF.',
      );
      expect(ExpenseCategory.of(t), ExpenseCategory.payment);
    });

    test('unknown outgoing wording falls back to "Other"', () {
      final t = Transaction(
        amount: 300,
        description: 'Something new from MTN',
        date: DateTime(2026, 12, 3),
        isIncoming: false,
      );
      expect(ExpenseCategory.of(t), ExpenseCategory.other);
    });
  });

  group('isSpending', () {
    test('money received is not spending', () {
      final t = _parseOne(
        'You have received 10,000 RWF from John Doe (*********000) on your '
        'mobile money account at 2026-12-03 10:00:00. New balance: 30,000 RWF.',
      );
      expect(t.isIncoming, isTrue);
      expect(isSpending(t), isFalse);
    });

    test('moving MoMo money into MoKash is savings, not spending', () {
      final t = Transaction(
        amount: 5000,
        description: 'Your payment of 5,000 RWF to Mokash Savings',
        date: DateTime(2026, 12, 3),
        isIncoming: false,
        isPayment: true,
      );
      expect(ExpenseCategory.of(t), ExpenseCategory.savings);
      expect(isSpending(t), isFalse);
    });

    test('rows the parser could not price are ignored', () {
      final t = Transaction(
        amount: 0,
        description: 'Your payment of ? RWF',
        date: DateTime(2026, 12, 3),
        isIncoming: false,
      );
      expect(isSpending(t), isFalse);
    });
  });
}
