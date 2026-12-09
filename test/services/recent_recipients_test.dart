import 'package:flutter_test/flutter_test.dart';
import 'package:momoapp/services/payment_service.dart';
import 'package:momoapp/services/recent_recipients.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  late RecentRecipients recents;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    recents = RecentRecipients(preferences: SharedPreferencesAsync());
  });

  test('add puts the newest first and keeps one entry per number', () async {
    await recents.add(SendTo.momo, (number: '0788000001', name: 'Jane Doe'));
    await recents.add(SendTo.momo, (number: '0788000002', name: null));
    // Typed again by hand: the name saved earlier stays.
    await recents.add(SendTo.momo, (number: '0788000001', name: null));

    expect(await recents.load(SendTo.momo), [
      (number: '0788000001', name: 'Jane Doe'),
      (number: '0788000002', name: null),
    ]);
  });

  test('add keeps networks apart and only the last eight', () async {
    for (var i = 0; i < 10; i++) {
      await recents.add(SendTo.ekash, (number: '073800000$i', name: null));
    }

    final ekash = await recents.load(SendTo.ekash);
    expect(ekash, hasLength(8));
    expect(ekash.first.number, '0738000009');
    expect(await recents.load(SendTo.momo), isEmpty);
  });
}
