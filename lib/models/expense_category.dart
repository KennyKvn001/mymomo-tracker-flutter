import 'transaction.dart';

/// Spending buckets read from MTN's SMS wording.
enum ExpenseCategory {
  airtime('Airtime'),
  electricity('Cash Power'),
  transfer('Sent to people'),
  payment('Payments'),
  savings('MoKash savings'),
  other('Other');

  const ExpenseCategory(this.label);

  final String label;

  /// Categories shown on the Expenses and Budget screens. [savings] is left
  /// out: moving money into MoKash keeps it, it does not spend it.
  static const spending = [airtime, electricity, transfer, payment, other];

  /// Order matters: airtime and Cash Power SMS also say "payment of", so the
  /// specific rules run before the generic payment rule.
  static ExpenseCategory of(Transaction transaction) {
    final text = transaction.description.toLowerCase();
    if (transaction.isMokash || text.contains('mokash')) return savings;
    if (_containsAny(
        text, const ['airtime', 'bundle', 'rwandacell', 'voice pack'])) {
      return airtime;
    }
    if (_containsAny(text, const ['cash power', 'cashpower', 'electricity'])) {
      return electricity;
    }
    if (text.contains('transferred to')) return transfer;
    if (_containsAny(text, const ['payment of', 'a transaction of', 'paid'])) {
      return payment;
    }
    return other;
  }

  static bool _containsAny(String text, List<String> needles) =>
      needles.any(text.contains);
}

/// Money that left the MoMo wallet to someone else. Excludes MoKash rows and
/// MoMo-to-MoKash moves, which only shift money between the user's accounts.
bool isSpending(Transaction transaction) =>
    !transaction.isIncoming &&
    !transaction.isMokash &&
    transaction.amount > 0 &&
    ExpenseCategory.of(transaction) != ExpenseCategory.savings;
