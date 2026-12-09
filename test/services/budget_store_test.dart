import 'package:flutter_test/flutter_test.dart';
import 'package:momoapp/models/expense_category.dart';
import 'package:momoapp/models/spending_summary.dart';
import 'package:momoapp/models/transaction.dart';
import 'package:momoapp/services/budget_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  late BudgetStore budget;

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    budget = BudgetStore(preferences: SharedPreferencesAsync());
    await budget.load();
  });

  SpendingSummary spent(double amount, {String what = 'Airtime purchase'}) {
    final now = DateTime.now();
    return SpendingSummary.forMonth([
      Transaction(
        amount: amount,
        description: 'Your payment of $amount RWF to MTN for $what',
        date: now,
        isIncoming: false,
        isPayment: true,
      ),
    ], now);
  }

  test('warningsFor lists limits at 75% or more, most used first', () async {
    await budget.setMonthlyLimit(10000);
    final summary = spent(8000);
    final category = ExpenseCategory.of(summary.items.single);
    await budget.setCategoryLimit(category, 4000);

    final warnings = budget.warningsFor(summary);

    expect(warnings.map((w) => w.name), [
      '${category.label} limit',
      'Monthly budget',
    ]);
    expect(warnings.first.usedShare, 2);
    expect(warnings.last.usedShare, 0.8);
  });

  test('warningsFor is empty below 75% and without limits', () async {
    expect(budget.warningsFor(spent(9000)), isEmpty);
    await budget.setMonthlyLimit(20000);
    expect(budget.warningsFor(spent(9000)), isEmpty);
  });
}
