import 'package:flutter_test/flutter_test.dart';
import 'package:momoapp/models/statement.dart';
import 'package:momoapp/models/transaction.dart';
import 'package:momoapp/services/notice_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

// Wednesday: last week is Nov 30 – Dec 6, last month is November.
final _now = DateTime(2026, 12, 9, 12);

Transaction _received(DateTime date, {bool mokash = false}) => Transaction(
      amount: 1000,
      description: 'You have received 1000 RWF from Jo',
      date: date,
      isIncoming: true,
      isMokash: mokash,
    );

Transaction _paid(DateTime date, {bool mokash = false}) => Transaction(
      amount: 500,
      description: 'Your payment of 500 RWF to Shop',
      date: date,
      isIncoming: false,
      isMokash: mokash,
    );

void main() {
  late NoticeStore notices;

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    notices = NoticeStore(preferences: SharedPreferencesAsync());
    await notices.load(now: _now);
  });

  test('on first run only the last week of money received is new', () {
    final unread = notices.unread([
      _received(DateTime(2026, 12, 8)),
      _paid(DateTime(2026, 12, 8)),
      _received(DateTime(2026, 11, 20)),
    ], _now);
    expect(unread.received.map((t) => t.date), [DateTime(2026, 12, 8)]);
  });

  test('money received leaves once read; later money on either account is new',
      () async {
    final seen = _received(DateTime(2026, 12, 8));
    final later = _received(DateTime(2026, 12, 9, 10), mokash: true);
    await notices.markReceivedRead(seen.date);
    expect(notices.unread([later, seen], _now).received, [later]);
  });

  test('a wrap stays until opened, and the next period brings a new one',
      () async {
    final transactions = [
      _paid(DateTime(2026, 12, 8)),
      _paid(DateTime(2026, 12, 2)),
      _paid(DateTime(2026, 11, 15)),
    ];
    List<WrapPeriod> wraps(DateTime now) =>
        [for (final w in notices.unread(transactions, now).wraps) w.period];

    expect(wraps(_now), WrapPeriod.values);
    await notices.markWrapRead(
      WrapPeriod.week,
      WrapPeriod.week.startBefore(_now),
    );
    expect(wraps(_now), [WrapPeriod.month]);
    // Next Wednesday: Dec 7 – 13 is the new weekly wrap.
    expect(wraps(DateTime(2026, 12, 16)), WrapPeriod.values);
  });

  test('a week or month where MoMo did not move has no wrap', () {
    final mokashOnly = [_paid(DateTime(2026, 12, 2), mokash: true)];
    expect(notices.unread(mokashOnly, _now).wraps, isEmpty);
  });

  test('a used-up limit shows until seen, then again only next month',
      () async {
    const warnings = [
      (name: 'Monthly budget', usedShare: 1.2),
      (name: 'Airtime limit', usedShare: 0.8),
    ];
    List<String> passed(DateTime now) => [
          for (final w
              in notices.unread(const [], now, warnings: warnings).limitsPassed)
            w.name,
        ];

    expect(passed(_now), ['Monthly budget']);
    await notices.markLimitsRead(
      notices.unread(const [], _now, warnings: warnings).limitsPassed,
      _now,
    );
    expect(passed(_now), isEmpty);
    expect(passed(DateTime(2027, 1, 5)), ['Monthly budget']);
  });

  test('what was read survives a restart', () async {
    await notices.markReceivedRead(DateTime(2026, 12, 8));
    const used = [(name: 'Monthly budget', usedShare: 1.5)];
    await notices.markLimitsRead(used, _now);
    await notices.markWrapRead(
      WrapPeriod.month,
      WrapPeriod.month.startBefore(_now),
    );
    final reloaded = NoticeStore(preferences: SharedPreferencesAsync());
    await reloaded.load(now: _now);
    final unread = reloaded.unread(
      [_received(DateTime(2026, 12, 8)), _paid(DateTime(2026, 11, 15))],
      _now,
      warnings: used,
    );
    expect(unread.received, isEmpty);
    expect(unread.wraps, isEmpty);
    expect(unread.limitsPassed, isEmpty);
  });
}
