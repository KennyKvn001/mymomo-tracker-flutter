import 'expense_category.dart';
import 'transaction.dart';

/// Spending for one calendar month, split by category and by day.
class SpendingSummary {
  SpendingSummary._({
    required this.month,
    required this.items,
    required this.byCategory,
    required this.byDay,
    required this.total,
  });

  factory SpendingSummary.forMonth(
    Iterable<Transaction> transactions,
    DateTime month,
  ) {
    final start = DateTime(month.year, month.month);
    final end = DateTime(month.year, month.month + 1);
    final items = transactions
        .where((t) =>
            isSpending(t) && !t.date.isBefore(start) && t.date.isBefore(end))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    final byCategory = <ExpenseCategory, double>{};
    final byDay =
        List<double>.filled(DateTime(start.year, start.month + 1, 0).day, 0);
    var total = 0.0;
    for (final t in items) {
      final category = ExpenseCategory.of(t);
      byCategory[category] = (byCategory[category] ?? 0) + t.amount;
      byDay[t.date.day - 1] += t.amount;
      total += t.amount;
    }
    return SpendingSummary._(
      month: start,
      items: items,
      byCategory: byCategory,
      byDay: byDay,
      total: total,
    );
  }

  /// First day of the month, at midnight.
  final DateTime month;

  /// Spending transactions in the month, newest first.
  final List<Transaction> items;
  final Map<ExpenseCategory, double> byCategory;

  /// Index 0 is the 1st of the month.
  final List<double> byDay;
  final double total;

  /// Categories with spending, biggest first.
  List<MapEntry<ExpenseCategory, double>> get ranked =>
      byCategory.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

  double spentOn(ExpenseCategory category) => byCategory[category] ?? 0;

  /// Total from the 1st up to and including [day], for a fair comparison
  /// between a month in progress and the same stretch of an earlier month.
  double totalThroughDay(int day) =>
      byDay.take(day).fold(0, (sum, value) => sum + value);
}

/// Where a monthly limit stands on a given day.
class BudgetStatus {
  BudgetStatus(
      {required this.limit, required this.spent, required DateTime today})
      : daysLeft = DateTime(today.year, today.month + 1, 0).day - today.day + 1;

  final double limit;
  final double spent;

  /// Days left in the month, today included.
  final int daysLeft;

  double get remaining => limit - spent;
  bool get isOver => spent > limit;

  /// Share of the limit still unspent, 0 to 1.
  double get remainingRatio =>
      limit <= 0 ? 0 : (remaining / limit).clamp(0.0, 1.0);

  /// Share of the limit already spent; above 1 when over.
  double get usedRatio => limit <= 0 ? 0 : spent / limit;

  /// Even daily allowance for the rest of the month, or null when over.
  double? get perDay => isOver ? null : remaining / daysLeft;
}
