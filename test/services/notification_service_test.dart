import 'package:flutter_test/flutter_test.dart';
import 'package:momoapp/models/transaction.dart';
import 'package:momoapp/services/notification_service.dart';

void main() {
  group('noticeFor', () {
    test('money in says who sent it and the balance after', () {
      final notice = noticeFor(
        Transaction(
          amount: 25000,
          description:
              'You have received 25000 RWF from Jane UWASE (*********123) at x.',
          date: DateTime(2026, 12, 9),
          isIncoming: true,
          momoBalance: 44920,
        ),
      );
      expect(notice.title, 'Money received');
      expect(
        notice.body,
        '25,000 RWF from Jane UWASE · MoMo balance 44,920 RWF',
      );
    });

    test('money out names its kind and who was paid', () {
      final notice = noticeFor(
        Transaction(
          amount: 12000,
          description: '*165*S*12000 RWF transferred to Eric MUGABO '
              '(250700000000) at x .Fee: 100RWF.',
          date: DateTime(2026, 12, 9),
          isIncoming: false,
        ),
      );
      expect(notice.title, 'Transfer');
      expect(notice.body, '12,000 RWF to Eric MUGABO');
    });
  });

  group('budgetNotices', () {
    test('warns once when a limit passes 75%', () {
      final crossed = budgetNotices(
        const [],
        const [(name: 'Transfer limit', usedShare: 0.8)],
      );
      expect(crossed.single.title, 'Transfer limit is 80% used');

      expect(
        budgetNotices(
          const [(name: 'Transfer limit', usedShare: 0.8)],
          const [(name: 'Transfer limit', usedShare: 0.9)],
        ),
        isEmpty,
      );
    });

    test('warns again when a limit is used up', () {
      final crossed = budgetNotices(
        const [(name: 'Monthly budget', usedShare: 0.9)],
        const [(name: 'Monthly budget', usedShare: 1.1)],
      );
      expect(crossed.single.title, 'Monthly budget is used up');
    });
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
}
