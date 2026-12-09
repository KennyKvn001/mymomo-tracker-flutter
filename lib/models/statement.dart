import 'expense_category.dart';
import 'transaction.dart';

/// Monday 00:00 of [date]'s week.
DateTime weekStart(DateTime date) => DateTime(
    date.year, date.month, date.day - (date.weekday - DateTime.monday));

/// Transactions from [start] up to [end] (exclusive), oldest first, with
/// bank-style totals: credit is money in, debit is money out.
class Statement {
  Statement(
    Iterable<Transaction> transactions, {
    required this.start,
    required this.end,
  }) : items = transactions
            .where((t) => !t.date.isBefore(start) && t.date.isBefore(end))
            .toList()
          ..sort((a, b) => a.date.compareTo(b.date));

  /// Monday to Sunday, from [monday].
  factory Statement.week(Iterable<Transaction> transactions, DateTime monday) =>
      Statement(
        transactions,
        start: monday,
        end: DateTime(monday.year, monday.month, monday.day + 7),
      );

  final DateTime start;
  final DateTime end;
  final List<Transaction> items;

  /// The last day the statement covers.
  DateTime get lastDay => DateTime(end.year, end.month, end.day - 1);

  double get credit => _sum(items.where((t) => t.isIncoming));
  double get debit => _sum(items.where((t) => !t.isIncoming));
  double get fees => items.fold(0, (sum, t) => sum + t.fee);

  /// What the period added to the balance, fees included.
  double get net => credit - debit - fees;

  /// Money out grouped by [keyOf] (e.g. [kindOf] or [counterpartyOf]),
  /// biggest total first.
  List<({String label, double amount, int count})> debitsBy(
    String Function(Transaction t) keyOf,
  ) {
    final groups = <String, ({double amount, int count})>{};
    for (final t in items.where((t) => !t.isIncoming)) {
      final group = groups[keyOf(t)] ?? (amount: 0.0, count: 0);
      groups[keyOf(t)] =
          (amount: group.amount + t.amount, count: group.count + 1);
    }
    return [
      for (final MapEntry(key: label, value: group) in groups.entries)
        (label: label, amount: group.amount, count: group.count),
    ]..sort((a, b) => b.amount.compareTo(a.amount));
  }
}

/// What a wrap looks back on: a full Monday-to-Sunday week or calendar month.
enum WrapPeriod {
  week,
  month;

  /// Where the period [back] periods before the one holding [now] starts;
  /// 1 is the last full one.
  DateTime startBefore(DateTime now, {int back = 1}) {
    final monday = weekStart(now);
    return switch (this) {
      WrapPeriod.week =>
        DateTime(monday.year, monday.month, monday.day - 7 * back),
      WrapPeriod.month => DateTime(now.year, now.month - back),
    };
  }

  /// [transactions] in the period [back] periods before the one holding
  /// [now].
  Statement statementBefore(
    Iterable<Transaction> transactions,
    DateTime now, {
    int back = 1,
  }) {
    final start = startBefore(now, back: back);
    return switch (this) {
      WrapPeriod.week => Statement.week(transactions, start),
      WrapPeriod.month => Statement(
          transactions,
          start: start,
          end: DateTime(start.year, start.month + 1),
        ),
    };
  }
}

double _sum(Iterable<Transaction> transactions) =>
    transactions.fold(0, (sum, t) => sum + t.amount);

// Names in MTN's SMS wording; a name always ends before " (" (the masked
// number) or the words that follow a shop name.
final _namePatterns = [
  RegExp(r'received .*? from (.+?)\s*\(', caseSensitive: false),
  RegExp(r'transferred to (.+?)\s*\(', caseSensitive: false),
  RegExp(r'via agent:\s*(.+?)\s*\(', caseSensitive: false),
  RegExp(
    r'payment of .*? to (.+?)(?:\s+with token|\s+has been|\s+was\s|\s+at\s|[.,]|$)',
    caseSensitive: false,
  ),
];

// MTN fills an empty merchant field with "undefined" and a code.
final _merchantFiller = RegExp(r'\s+undefined(\s+\d+)?', caseSensitive: false);

/// Who was paid, or who paid: a person, shop, agent or service.
String counterpartyOf(Transaction t) {
  final text = t.description.toLowerCase();
  if (t.isMokash) {
    return text.contains('transferred') ? 'Your MoMo wallet' : 'MoKash';
  }
  if (text.contains('mokash')) return 'Your MoKash savings';
  if (text.contains('bank deposit')) return 'Bank deposit';
  if (!t.isIncoming) {
    switch (ExpenseCategory.of(t)) {
      case ExpenseCategory.airtime:
        return 'Airtime';
      case ExpenseCategory.electricity:
        return 'Cash Power';
      default:
        break;
    }
  }
  for (final pattern in _namePatterns) {
    final name = pattern
        .firstMatch(t.description)
        ?.group(1)
        ?.replaceAll(_merchantFiller, '')
        .trim();
    if (name != null && name.isNotEmpty) return name;
  }
  return t.isIncoming ? 'Money received' : 'Money sent';
}

/// Short type for a statement row, e.g. "Received" or "Merchant".
String kindOf(Transaction t) {
  if (t.isMokash) return t.isIncoming ? 'Deposit' : 'Withdrawal';
  if (t.isIncoming) return 'Received';
  final text = t.description.toLowerCase();
  if (text.contains('withdrawn')) return 'Cash out';
  // Money out that names a bank went to one, e.g. "... to X at IMBANK".
  if (text.contains('bank')) return 'Bank';
  return switch (ExpenseCategory.of(t)) {
    ExpenseCategory.airtime => 'Airtime',
    ExpenseCategory.electricity => 'Cash Power',
    ExpenseCategory.transfer => 'Transfer',
    ExpenseCategory.payment => 'Merchant',
    ExpenseCategory.savings => 'To MoKash',
    ExpenseCategory.other => 'Other',
  };
}
