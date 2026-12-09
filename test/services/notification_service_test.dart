import 'package:flutter_test/flutter_test.dart';
import 'package:momoapp/models/transaction.dart';
import 'package:momoapp/services/notification_service.dart';

void main() {
  test('money received says which account, who sent it and the balance', () {
    final momo = noticeFor(
      Transaction(
        amount: 25000,
        description:
            'You have received 25000 RWF from Jane UWASE (*********123) at x.',
        date: DateTime(2026, 12, 9),
        isIncoming: true,
        momoBalance: 44920,
      ),
    );
    expect(momo.title, 'Money received on MoMo');
    expect(momo.body, '25,000 RWF from Jane UWASE · Balance 44,920 RWF');

    final mokash = noticeFor(
      Transaction(
        amount: 5000,
        description: "Y'ello. RWF 5000 transferred to your Mokash account",
        date: DateTime(2026, 12, 9),
        isIncoming: true,
        isMokash: true,
      ),
    );
    expect(mokash.title, 'Money received on MoKash');
  });

  test('a limit is announced once, when spending uses it up', () {
    expect(
      limitsPassed(
        const [(name: 'Monthly budget', usedShare: 0.9)],
        const [(name: 'Monthly budget', usedShare: 1.1)],
      ).single.title,
      'Monthly budget is used up',
    );
    // Nearly used is not a notice, and used up again is not news.
    expect(
      limitsPassed(const [], const [(name: 'Airtime limit', usedShare: 0.9)]),
      isEmpty,
    );
    expect(
      limitsPassed(
        const [(name: 'Airtime limit', usedShare: 1.0)],
        const [(name: 'Airtime limit', usedShare: 1.2)],
      ),
      isEmpty,
    );
  });

  test('the weekly wrap is booked for the next Monday 07:00 UTC', () {
    // Wednesday 9 December 2026.
    final next = nextWeeklyWrap(DateTime.utc(2026, 12, 9, 12));
    expect(next, DateTime.utc(2026, 12, 14, 7));
    expect(next.weekday, DateTime.monday);
    // On Monday after 07:00, it is the Monday after.
    expect(
      nextWeeklyWrap(DateTime.utc(2026, 12, 14, 8)),
      DateTime.utc(2026, 12, 21, 7),
    );
  });

  test('the monthly wrap is booked for the next 1st at 07:00 UTC', () {
    expect(
      nextMonthlyWrap(DateTime.utc(2026, 12, 9, 12)),
      DateTime.utc(2027, 1, 1, 7),
    );
    // Before 07:00 on the 1st, it is that same day.
    expect(
      nextMonthlyWrap(DateTime.utc(2027, 1, 1, 6)),
      DateTime.utc(2027, 1, 1, 7),
    );
  });
}
