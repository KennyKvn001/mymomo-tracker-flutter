import 'package:flutter_test/flutter_test.dart';
import 'package:momoapp/models/expense_category.dart';
import 'package:momoapp/models/spending_summary.dart';
import 'package:momoapp/models/transaction.dart';

Transaction _out(double amount, String description, DateTime date) =>
    Transaction(
      amount: amount,
      description: description,
      date: date,
      isIncoming: false,
    );

void main() {
  final transactions = [
    _out(500, 'Your payment of 500 RWF to MTN Rwandacell',
        DateTime(2026, 12, 1, 9)),
    _out(2000, 'Your payment of 2,000 RWF to Corner Shop',
        DateTime(2026, 12, 1, 18)),
    _out(5000, '5,000 RWF transferred to Jane Doe', DateTime(2026, 12, 3)),
    _out(9999, '9,999 RWF transferred to Jane Doe',
        DateTime(2026, 11, 30, 23, 59)),
    _out(7000, '7,000 RWF transferred to Jane Doe', DateTime(2027, 1, 1)),
    Transaction(
      amount: 8000,
      description: 'You have received 8,000 RWF',
      date: DateTime(2026, 12, 2),
      isIncoming: true,
    ),
  ];

  group('SpendingSummary.forMonth', () {
    final summary =
        SpendingSummary.forMonth(transactions, DateTime(2026, 12, 15));

    test('keeps only spending inside the calendar month, newest first', () {
      expect(summary.month, DateTime(2026, 12));
      expect(summary.items.map((t) => t.amount), [5000, 2000, 500]);
      expect(summary.total, 7500);
    });

    test('splits by day with one slot per day of the month', () {
      expect(summary.byDay, hasLength(31));
      expect(summary.byDay[0], 2500);
      expect(summary.byDay[1], 0);
      expect(summary.byDay[2], 5000);
      expect(summary.totalThroughDay(2), 2500);
      expect(summary.totalThroughDay(31), 7500);
    });

    test('ranks categories by amount', () {
      expect(summary.ranked.map((e) => e.key), [
        ExpenseCategory.transfer,
        ExpenseCategory.payment,
        ExpenseCategory.airtime,
      ]);
      expect(summary.spentOn(ExpenseCategory.electricity), 0);
    });

    test('an empty month has zero totals', () {
      final empty = SpendingSummary.forMonth(transactions, DateTime(2026, 2));
      expect(empty.total, 0);
      expect(empty.byDay, hasLength(28));
      expect(empty.ranked, isEmpty);
    });
  });

  group('BudgetStatus', () {
    test('spreads what is left over the remaining days, today included', () {
      final status =
          BudgetStatus(limit: 31000, spent: 1000, today: DateTime(2026, 12, 2));
      expect(status.daysLeft, 30);
      expect(status.perDay, 1000);
      expect(status.remainingRatio, closeTo(30 / 31, 1e-9));
      expect(status.isOver, isFalse);
    });

    test('on the last day the whole remainder is available', () {
      final status = BudgetStatus(
          limit: 10000, spent: 4000, today: DateTime(2026, 12, 31));
      expect(status.daysLeft, 1);
      expect(status.perDay, 6000);
    });

    test('over budget has no allowance and an empty bar', () {
      final status = BudgetStatus(
          limit: 10000, spent: 12000, today: DateTime(2026, 12, 10));
      expect(status.isOver, isTrue);
      expect(status.perDay, isNull);
      expect(status.remainingRatio, 0);
      expect(status.usedRatio, 1.2);
    });
  });
}
