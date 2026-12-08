import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:momoapp/models/transaction.dart';
import 'package:momoapp/screens/analytics_view.dart';
import 'package:momoapp/screens/budget_view.dart';
import 'package:momoapp/screens/expenses_view.dart';
import 'package:momoapp/screens/home_view.dart';
import 'package:momoapp/screens/transactions.dart';
import 'package:momoapp/services/budget_store.dart';
import 'package:momoapp/services/money_store.dart';
import 'package:momoapp/services/sms_service.dart';
import 'package:momoapp/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Stands in for the SMS inbox. Data is synthetic and dated relative to now,
/// so "this month" always has activity.
class _FakeSms extends SmsService {
  @override
  Future<MomoSnapshot> getCategorizedTransactions() async {
    final now = DateTime.now();
    DateTime daysAgo(int days) => now.subtract(Duration(days: days));
    final all = [
      Transaction(
        amount: 1250000,
        description: '*165*S*1,250,000 RWF transferred to Bartholomew '
            'Fitzgerald-Nshimiyimana (250700000000) from 11111111 at '
            '2026-12-03 10:00:00',
        date: daysAgo(0),
        isIncoming: false,
        momoBalance: 12345678,
      ),
      Transaction(
        amount: 500,
        description: 'Your payment of 500 RWF to MTN Rwandacell airtime',
        date: daysAgo(0),
        isIncoming: false,
        isPayment: true,
      ),
      Transaction(
        amount: 30000,
        description: 'You have received 30,000 RWF from Jo',
        date: daysAgo(1),
        isIncoming: true,
      ),
      Transaction(
        amount: 5000,
        description: 'Your payment of 5,000 RWF to MTN Cash Power',
        date: daysAgo(2),
        isIncoming: false,
        isPayment: true,
      ),
      Transaction(
        amount: 2000,
        description: 'Your payment of 2,000 RWF to Corner Shop 4321',
        date: daysAgo(40),
        isIncoming: false,
        isPayment: true,
      ),
      Transaction(
        amount: 25000,
        description: "Y'ello. RWF 25000 transferred to your Mokash account",
        date: daysAgo(3),
        isIncoming: true,
        isMokash: true,
        mokashBalance: 987654,
      ),
    ];
    return (
      all: all,
      momo: all.where((t) => !t.isMokash).toList(),
      mokash: all.where((t) => t.isMokash).toList(),
      momoBalance: 12345678.0,
      mokashBalance: 987654.0,
    );
  }
}

Future<void> _pumpPage(
  WidgetTester tester,
  Widget page, {
  double textScale = 1,
}) async {
  // 360 x 780 logical pixels: a common Android phone.
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: Scaffold(body: page),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  late MoneyStore money;
  late BudgetStore budget;

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    money = MoneyStore(smsService: _FakeSms());
    budget = BudgetStore(preferences: SharedPreferencesAsync());
    await money.load();
    await budget.load();
  });

  for (final scale in [1.0, 1.3]) {
    group('at text scale $scale', () {
      testWidgets('Home lays out with a huge balance and long descriptions',
          (tester) async {
        await _pumpPage(
          tester,
          HomeView(store: money, onOpenInsights: () {}),
          textScale: scale,
        );
        expect(find.text('Recent'), findsOneWidget);
        expect(find.text('MoMo balance'), findsOneWidget);

        await tester.tap(find.text('MoKash'));
        await tester.pumpAndSettle();
        expect(find.text('MoKash balance'), findsOneWidget);

        await tester.tap(find.text('See all'));
        await tester.pumpAndSettle();
        expect(find.text('Search description or reference…'), findsOneWidget);
      });

      testWidgets('Expenses lays out and filters by category', (tester) async {
        await _pumpPage(tester, ExpensesView(store: money), textScale: scale);
        expect(find.text('Where it went'), findsOneWidget);

        final cashPower = find.text('Cash Power');
        await tester.scrollUntilVisible(cashPower, 200);
        await tester.ensureVisible(cashPower);
        await tester.pumpAndSettle();
        await tester.tap(cashPower);
        await tester.pumpAndSettle();
        expect(find.text('Show all'), findsOneWidget);

        await tester.drag(find.byType(ListView), const Offset(0, 3000));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Previous month'));
        await tester.pumpAndSettle();
        expect(find.text('Show all'), findsNothing);
      });

      testWidgets('Budget goes from empty to what is left after saving',
          (tester) async {
        await _pumpPage(
          tester,
          BudgetView(store: money, budget: budget),
          textScale: scale,
        );
        expect(find.text('No budget yet'), findsOneWidget);

        await tester.tap(find.text('Set budget'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '50000');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(budget.monthlyLimit, 50000);
        expect(find.text('Over budget by'), findsOneWidget);
        expect(find.textContaining('Over by'), findsOneWidget);
      });

      testWidgets('Insights switches account and period', (tester) async {
        await _pumpPage(tester, AnalyticsView(store: money), textScale: scale);
        expect(find.text('Where money moved'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Top expenses'), 200);

        await tester.drag(find.byType(ListView), const Offset(0, 3000));
        await tester.pumpAndSettle();
        await tester.tap(find.text('MoKash'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text('Top withdrawals'), 200);

        await tester.drag(find.byType(ListView), const Offset(0, 3000));
        await tester.pumpAndSettle();
        await tester.tap(find.text('This month'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('All time'));
        await tester.pumpAndSettle();
        expect(find.text('All time'), findsOneWidget);
      });

      testWidgets('Transactions searches, opens details and clears filters',
          (tester) async {
        await _pumpPage(tester, Transactions(store: money), textScale: scale);
        expect(find.text('6 total · 6 shown'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'Jo');
        await tester.pumpAndSettle();
        expect(find.text('6 total · 1 shown'), findsOneWidget);

        await tester.tap(find.text('You have received 30,000 RWF from Jo'));
        await tester.pumpAndSettle();
        expect(find.text('Description'), findsOneWidget);
        await tester.tapAt(const Offset(20, 20));
        await tester.pumpAndSettle();

        await tester.tap(find.textContaining('MoKash').first);
        await tester.pumpAndSettle();
        expect(find.text('Nothing matches'), findsOneWidget);
        await tester.tap(find.text('Clear filters'));
        await tester.pumpAndSettle();
        expect(find.text('6 total · 6 shown'), findsOneWidget);
      });
    });
  }

  test('budget limits survive a reload from storage', () async {
    await budget.setMonthlyLimit(80000);
    final reloaded = BudgetStore(preferences: SharedPreferencesAsync());
    await reloaded.load();
    expect(reloaded.monthlyLimit, 80000);

    await reloaded.setMonthlyLimit(null);
    final cleared = BudgetStore(preferences: SharedPreferencesAsync());
    await cleared.load();
    expect(cleared.monthlyLimit, isNull);
  });
}
