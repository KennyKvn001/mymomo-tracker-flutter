import 'package:flutter_test/flutter_test.dart';
import 'package:momoapp/models/transaction.dart';
import 'package:momoapp/services/label_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

Transaction _paid(DateTime date) => Transaction(
      amount: 2000,
      description: 'Your payment of 2000 RWF to Petrol Station',
      date: date,
      isIncoming: false,
      isPayment: true,
    );

void main() {
  late LabelStore labels;

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    labels = LabelStore(preferences: SharedPreferencesAsync());
    await labels.load();
  });

  test('a label stays with its transaction only, and survives a restart',
      () async {
    final fuel = _paid(DateTime(2026, 12, 8, 9));
    final other = _paid(DateTime(2026, 12, 8, 10));
    await labels.setLabel(fuel, 'Fuel');

    final reloaded = LabelStore(preferences: SharedPreferencesAsync());
    await reloaded.load();
    expect(reloaded.labelOf(fuel), 'Fuel');
    expect(reloaded.labelOf(other), isNull);
  });

  test('a new label joins the choices; an empty one takes the label off',
      () async {
    final t = _paid(DateTime(2026, 12, 8));
    await labels.setLabel(t, '  Rent ');
    expect(labels.labelOf(t), 'Rent');
    expect(labels.choices, [...kPresetLabels, 'Rent']);

    await labels.setLabel(t, '');
    expect(labels.labelOf(t), isNull);
    expect(labels.choices, kPresetLabels);
  });
}
