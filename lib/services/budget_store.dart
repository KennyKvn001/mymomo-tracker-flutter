import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/expense_category.dart';

/// Monthly spending limits, kept on the phone. The overall limit and each
/// category limit are optional; a missing value means "no limit".
class BudgetStore extends ChangeNotifier {
  BudgetStore({SharedPreferencesAsync? preferences})
      : _preferences = preferences ?? SharedPreferencesAsync();

  static const _monthlyKey = 'budget.monthly';
  static String _categoryKey(ExpenseCategory category) =>
      'budget.category.${category.name}';

  final SharedPreferencesAsync _preferences;
  double? _monthlyLimit;
  final Map<ExpenseCategory, double> _categoryLimits = {};
  bool _isLoaded = false;

  double? get monthlyLimit => _monthlyLimit;
  double? limitFor(ExpenseCategory category) => _categoryLimits[category];
  bool get isLoaded => _isLoaded;

  Future<void> load() async {
    _monthlyLimit = await _preferences.getDouble(_monthlyKey);
    for (final category in ExpenseCategory.spending) {
      final limit = await _preferences.getDouble(_categoryKey(category));
      if (limit != null) _categoryLimits[category] = limit;
    }
    _isLoaded = true;
    notifyListeners();
  }

  /// Saves [limit], or removes it when null.
  Future<void> setMonthlyLimit(double? limit) async {
    _monthlyLimit = limit;
    notifyListeners();
    await _write(_monthlyKey, limit);
  }

  /// Saves [limit] for [category], or removes it when null.
  Future<void> setCategoryLimit(ExpenseCategory category, double? limit) async {
    if (limit == null) {
      _categoryLimits.remove(category);
    } else {
      _categoryLimits[category] = limit;
    }
    notifyListeners();
    await _write(_categoryKey(category), limit);
  }

  Future<void> _write(String key, double? value) => value == null
      ? _preferences.remove(key)
      : _preferences.setDouble(key, value);
}
