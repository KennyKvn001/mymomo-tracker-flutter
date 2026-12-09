import 'package:flutter_test/flutter_test.dart';
import 'package:momoapp/models/statement.dart';
import 'package:momoapp/models/transaction.dart';

// Synthetic SMS in MTN Rwanda's real shapes. Names and numbers are made up.
Transaction _momo(String sms) =>
    Transaction.fromSms(sms, messageDate: DateTime(2026, 12, 8))
        .firstWhere((t) => !t.isMokash);

Transaction _tx(DateTime date, double amount,
        {bool incoming = false, double fee = 0}) =>
    Transaction(
      amount: amount,
      description: 'x',
      date: date,
      isIncoming: incoming,
      fee: fee,
    );

void main() {
  test('weekStart is Monday 00:00 of the same week', () {
    expect(weekStart(DateTime(2026, 12, 8, 15)), DateTime(2026, 12, 7));
    expect(weekStart(DateTime(2026, 12, 7)), DateTime(2026, 12, 7));
    expect(weekStart(DateTime(2026, 12, 6, 23, 59)), DateTime(2026, 11, 30));
  });

  test('WrapPeriod looks back on the last full week or month', () {
    final wednesday = DateTime(2026, 12, 9, 12);
    expect(WrapPeriod.week.startBefore(wednesday), DateTime(2026, 11, 30));
    expect(
      WrapPeriod.week.startBefore(wednesday, back: 2),
      DateTime(2026, 11, 23),
    );
    final january = WrapPeriod.month.statementBefore(
      [_tx(DateTime(2026, 12, 31, 23), 10), _tx(DateTime(2027, 1, 1), 99)],
      DateTime(2027, 1, 15),
    );
    expect(january.start, DateTime(2026, 12));
    expect(january.lastDay, DateTime(2026, 12, 31));
    expect(january.debit, 10);
  });

  test('Statement.week keeps Monday to Sunday, oldest first, with totals', () {
    final monday = DateTime(2026, 11, 30);
    final statement = Statement.week([
      _tx(DateTime(2026, 12, 7), 999), // next Monday: left out
      _tx(DateTime(2026, 12, 6, 23), 2000, fee: 20),
      _tx(DateTime(2026, 11, 30, 8), 5000, incoming: true),
      _tx(DateTime(2026, 11, 29), 999), // Sunday before: left out
    ], monday);

    expect(statement.items.map((t) => t.amount), [5000, 2000]);
    expect(statement.credit, 5000);
    expect(statement.debit, 2000);
    expect(statement.fees, 20);
    expect(statement.net, 2980);
    expect(statement.lastDay, DateTime(2026, 12, 6));
  });

  test('debitsBy totals money out per group, biggest first', () {
    final statement = Statement(
      [
        _tx(DateTime(2026, 12, 1), 500),
        _tx(DateTime(2026, 12, 1), 3000),
        _tx(DateTime(2026, 12, 2), 1000),
        _tx(DateTime(2026, 12, 2), 9000, incoming: true),
      ],
      start: DateTime(2026, 12, 1),
      end: DateTime(2026, 12, 3),
    );

    final groups =
        statement.debitsBy((t) => t.amount >= 1000 ? 'big' : 'small');

    expect(groups, [
      (label: 'big', amount: 4000, count: 2),
      (label: 'small', amount: 500, count: 1),
    ]);
  });

  group('counterpartyOf', () {
    test('names the sender of money received', () {
      final t = _momo('You have received 25000 RWF from Jane DOE '
          '(*********123) at 2026-12-08 14:00:51 . Balance:29920 RWF.');
      expect(counterpartyOf(t), 'Jane DOE');
      expect(kindOf(t), 'Received');
    });

    test('names the person a transfer went to', () {
      final t = _momo('*165*S*1000 RWF transferred to Jane DOE (250700000000)'
          ' at 2026-12-08 12:51:57 .Fee: 20RWF.Balance: 10620RWF.*RW#');
      expect(counterpartyOf(t), 'Jane DOE');
      expect(kindOf(t), 'Transfer');
    });

    test('names the shop paid, without MTN filler', () {
      expect(
        counterpartyOf(_momo('TransactionId: 111 Your payment of 1000 RWF to '
            'SOME SHOP at IMBANK with token and ET Id:  SUCCESSFUL at '
            '2026-12-06T18:50:44.816+02:00.Fee: 20 RWF, Balance 13080 RWF.')),
        'SOME SHOP',
      );
      final undefined = _momo('TxId: C0FFEE1. Your payment of 5000 RWF to SHOP '
          'undefined 1 has been completed at 2026-12-08 10:01:00. Your new '
          'balance: 26,000 RWF. Fee was 100 RWF.');
      expect(counterpartyOf(undefined), 'SHOP');
      expect(kindOf(undefined), 'Merchant');
    });

    test('a payment that names a bank is Bank, others are Merchant', () {
      expect(
        kindOf(_momo('TransactionId: 111 Your payment of 1000 RWF to '
            'SOME SHOP at IMBANK with token and ET Id:  SUCCESSFUL at '
            '2026-12-06T18:50:44.816+02:00.Fee: 20 RWF, Balance 13080 RWF.')),
        'Bank',
      );
      expect(
        kindOf(_momo('Your payment of 2000 RWF to Corner Shop 4321 has been '
            'completed at 2026-12-08 10:01:00.')),
        'Merchant',
      );
    });

    test('names the agent for a cash out', () {
      final t = _momo('You have via agent: Jane AGENT (*********000), '
          'withdrawn 20000 RWF at 2026-12-08 10:03:00 Balance: 4650 RWF. '
          'Fee: 350 RWF. FT Id: 333.');
      expect(counterpartyOf(t), 'Jane AGENT');
      expect(kindOf(t), 'Cash out');
    });

    test('falls back to the direction when no name is in the SMS', () {
      expect(counterpartyOf(_tx(DateTime(2026), 1, incoming: true)),
          'Money received');
      expect(counterpartyOf(_tx(DateTime(2026), 1)), 'Money sent');
    });
  });
}
