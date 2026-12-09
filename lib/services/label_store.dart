import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/transaction.dart';

/// Offered on every money-out transaction; the user can add their own.
const kPresetLabels = ['Fuel', 'Shopping', 'Food', 'Transport', 'Bills'];

/// Labels the user put on transactions, e.g. Fuel or Shopping, kept on the
/// phone so Insights can show where money out went.
class LabelStore extends ChangeNotifier {
  LabelStore({SharedPreferencesAsync? preferences})
      : _preferences = preferences ?? SharedPreferencesAsync();

  static const _key = 'labels.byTransaction';

  final SharedPreferencesAsync _preferences;
  Map<String, String> _labels = {};

  /// A transaction's key. SMS carry no id on every shape, so the account and
  /// the SMS time stand in for one.
  static String keyOf(Transaction t) =>
      '${t.isMokash ? 'mokash' : 'momo'}:${t.date.millisecondsSinceEpoch}';

  Future<void> load() async {
    final saved = await _preferences.getString(_key);
    _labels = saved == null
        ? {}
        : (jsonDecode(saved) as Map<String, dynamic>).cast<String, String>();
    notifyListeners();
  }

  String? labelOf(Transaction t) => _labels[keyOf(t)];

  /// The presets, then the user's own labels in the order first used.
  List<String> get choices => {...kPresetLabels, ..._labels.values}.toList();

  /// Puts [label] on [t], or takes its label off when null.
  Future<void> setLabel(Transaction t, String? label) async {
    final name = label?.trim();
    if (name == null || name.isEmpty) {
      _labels.remove(keyOf(t));
    } else {
      _labels[keyOf(t)] = name;
    }
    notifyListeners();
    await _preferences.setString(_key, jsonEncode(_labels));
  }
}
