import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;
import 'package:momoapp/models/statement.dart';
import 'package:momoapp/models/transaction.dart';
import 'package:momoapp/screens/budget_view.dart';
import 'package:momoapp/screens/home_view.dart';
import 'package:momoapp/screens/report_view.dart';
import 'package:momoapp/screens/transactions.dart';
import 'package:momoapp/services/budget_store.dart';
import 'package:momoapp/services/label_store.dart';
import 'package:momoapp/services/payment_service.dart';
import 'package:momoapp/services/money_store.dart';
import 'package:momoapp/services/notice_store.dart';
import 'package:momoapp/services/sms_service.dart';
import 'package:momoapp/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Records MoKash dials instead of dialling.
class _FakePayments extends PaymentService {
  final menus = <String>[];
  final saved = <int>[];
  final withdrawn = <int>[];

  @override
  Future<bool> openMenu(String menuCode) async {
    menus.add(menuCode);
    return true;
  }

  @override
  Future<bool> saveToMokash(int amount) async {
    saved.add(amount);
    return true;
  }

  @override
  Future<bool> withdrawFromMokash(int amount) async {
    withdrawn.add(amount);
    return true;
  }
}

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
        // A second apart: labels key on the SMS time, which real SMS never share.
        date: daysAgo(0).subtract(const Duration(seconds: 1)),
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
  late NoticeStore notices;
  late LabelStore labels;

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    money = MoneyStore(smsService: _FakeSms());
    budget = BudgetStore(preferences: SharedPreferencesAsync());
    await money.load();
    await budget.load();
    notices = NoticeStore(preferences: SharedPreferencesAsync());
    await notices.load();
    labels = LabelStore(preferences: SharedPreferencesAsync());
    await labels.load();
  });

  for (final scale in [1.0, 1.3]) {
    group('at text scale $scale', () {
      testWidgets('Home lays out with a huge balance and long descriptions',
          (tester) async {
        var openedTransactions = false;
        await _pumpPage(
          tester,
          HomeView(
            store: money,
            budget: budget,
            notices: notices,
            onOpenTransactions: () => openedTransactions = true,
          ),
          textScale: scale,
        );
        expect(find.text('My wallet'), findsOneWidget);
        expect(find.text('Recent'), findsOneWidget);
        final mokashRow = find.textContaining('transferred to your Mokash');
        expect(mokashRow, findsNothing);

        // Swiping to the MoKash card switches the recent list to MoKash.
        await tester.fling(find.text('MoMo'), const Offset(-400, 0), 1000);
        await tester.pumpAndSettle();
        expect(mokashRow, findsOneWidget);

        await tester.tap(find.text('See all'));
        expect(openedTransactions, isTrue);
      });

      testWidgets('Report opens the wraps, insights and statement',
          (tester) async {
        await labels.setLabel(
          money.transactions.firstWhere((t) => t.amount == 1250000),
          'Fuel',
        );
        await _pumpPage(
            tester, ReportView(store: money, notices: notices, labels: labels),
            textScale: scale);
        expect(find.text('Report'), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('Weekly wrap'));
        await tester.pumpAndSettle();
        expect(find.textContaining('WEEKLY WRAP'), findsOneWidget);
        await tester.tap(find.byIcon(LucideIcons.arrowLeft));
        await tester.pumpAndSettle();

        await tester.tap(find.bySemanticsLabel('Monthly wrap'));
        await tester.pumpAndSettle();
        expect(find.textContaining('MONTHLY WRAP'), findsOneWidget);
        await tester.tap(find.byIcon(LucideIcons.arrowLeft));
        await tester.pumpAndSettle();
        // Opened, so neither wrap is unread any more.
        expect(
            notices.unread(money.transactions, DateTime.now()).wraps, isEmpty);

        await tester.tap(find.bySemanticsLabel('Insights'));
        await tester.pumpAndSettle();
        // Every transaction is only in the PDF.
        expect(find.text('DEBIT'), findsNothing);
        // Money in and out, each with how many transactions.
        expect(find.text('Money in'), findsOneWidget);
        expect(find.text('Money out'), findsOneWidget);
        expect(find.textContaining(' transaction'), findsWidgets);
        // The page, not the day grid that scrolls sideways inside it.
        final page = find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        );
        await tester.scrollUntilVisible(
          find.text('Money out by day'),
          200,
          scrollable: page,
        );
        await tester.scrollUntilVisible(
          find.text('Your labels'),
          200,
          scrollable: page,
        );
        expect(find.text('Fuel'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Who you paid most'),
          200,
          scrollable: page,
        );
        expect(
          find.text('Bartholomew Fitzgerald-Nshimiyimana'),
          findsOneWidget,
        );
        // The header stays put, so the back arrow is still there.
        await tester.tap(find.byIcon(LucideIcons.arrowLeft));
        await tester.pumpAndSettle();

        await tester.tap(find.bySemanticsLabel('Get statement'));
        await tester.pumpAndSettle();
        expect(find.text('SHARE PDF'), findsOneWidget);
      });

      testWidgets('Home cards move money with eKash and MoKash',
          (tester) async {
        final payments = _FakePayments();
        await _pumpPage(
          tester,
          HomeView(
            store: money,
            budget: budget,
            notices: notices,
            onOpenTransactions: () {},
            payments: payments,
          ),
          textScale: scale,
        );

        await tester.tap(find.text('TO MOKASH'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '5000');
        await tester.pump();
        await tester.tap(find.text('SAVE 5,000 RWF'));
        await tester.pumpAndSettle();
        expect(payments.saved, [5000]);

        await tester.tap(find.text('WITHDRAW'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('BUY'));
        await tester.pumpAndSettle();
        expect(payments.menus, [kWithdrawMenuUssd, kBuyMenuUssd]);

        await tester.tap(find.text('EKASH'));
        await tester.pumpAndSettle();
        expect(find.text('Send with eKash'), findsOneWidget);
        Navigator.of(tester.element(find.text('Send with eKash'))).pop();
        await tester.pumpAndSettle();

        // The MoKash card has its own moves.
        await tester.fling(find.text('MoMo'), const Offset(-400, 0), 1000);
        await tester.pumpAndSettle();
        await tester.tap(find.text('TO MOMO'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '1200');
        await tester.pump();
        await tester.tap(find.text('WITHDRAW 1,200 RWF'));
        await tester.pumpAndSettle();
        expect(payments.withdrawn, [1200]);

        await tester.tap(find.text('MOKASH OPTIONS'));
        await tester.pumpAndSettle();
        expect(payments.menus.last, kMokashMenuUssd);
      });

      testWidgets(
          'Home bell counts money received and limits used up, and '
          'drops them once read', (tester) async {
        await budget.setMonthlyLimit(1000);
        // Wraps depend on today's date, so they are read to fix the count.
        final now = DateTime.now();
        for (final period in WrapPeriod.values) {
          await notices.markWrapRead(period, period.startBefore(now));
        }
        await _pumpPage(
          tester,
          HomeView(
            store: money,
            budget: budget,
            notices: notices,
            onOpenTransactions: () {},
          ),
          textScale: scale,
        );

        // 30,000 from Jo into MoMo, 25,000 into MoKash and the budget.
        await tester.tap(find.bySemanticsLabel('Notifications, 3 unread'));
        await tester.pumpAndSettle();

        Finder inSheet(Finder finder) =>
            find.descendant(of: find.byType(BottomSheet), matching: finder);
        expect(inSheet(find.text('MONEY RECEIVED')), findsOneWidget);
        expect(inSheet(find.text('Your MoMo wallet')), findsOneWidget);
        expect(inSheet(find.textContaining('Into MoMo')), findsOneWidget);
        expect(inSheet(find.textContaining('Into MoKash')), findsOneWidget);
        expect(inSheet(find.text('Monthly budget is used up')), findsOneWidget);
        // Money in only: no payments.
        expect(inSheet(find.textContaining('Cash Power')), findsNothing);

        // Seen, so read: the badge goes and the bell is empty next time.
        await tester.tapAt(const Offset(20, 20));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Notifications'));
        await tester.pumpAndSettle();
        expect(inSheet(find.text('MONEY RECEIVED')), findsNothing);
        expect(inSheet(find.text('BUDGET')), findsNothing);
        expect(inSheet(find.textContaining('all caught up')), findsOneWidget);
      });

      testWidgets('Budget goes from empty to what is left after saving',
          (tester) async {
        await _pumpPage(
          tester,
          BudgetView(store: money, budget: budget),
          textScale: scale,
        );
        expect(find.text('No budget yet'), findsOneWidget);

        await tester.tap(find.text('SET BUDGET'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '50000');
        await tester.pumpAndSettle();
        await tester.tap(find.text('SAVE'));
        await tester.pumpAndSettle();

        expect(budget.monthlyLimit, 50000);
        expect(find.text('Over budget by'), findsOneWidget);
        expect(find.textContaining('Over by'), findsOneWidget);
      });

      testWidgets('Transactions searches, opens details and clears filters',
          (tester) async {
        await _pumpPage(tester, Transactions(store: money, labels: labels),
            textScale: scale);
        expect(find.text('6 total · 6 shown'), findsOneWidget);

        await tester.enterText(find.byType(TextField), 'Jo');
        await tester.pumpAndSettle();
        expect(find.text('6 total · 1 shown'), findsOneWidget);

        await tester.tap(find.text('You have received 30,000 RWF from Jo'));
        await tester.pumpAndSettle();
        expect(find.text('Description'), findsOneWidget);
        await tester.tapAt(const Offset(20, 20));
        await tester.pumpAndSettle();

        await tester.tap(find.textContaining('MOKASH').first);
        await tester.pumpAndSettle();
        expect(find.text('Nothing matches'), findsOneWidget);
        await tester.tap(find.text('CLEAR FILTERS'));
        await tester.pumpAndSettle();
        expect(find.text('6 total · 6 shown'), findsOneWidget);
      });

      testWidgets('Transactions filters money in and out per account',
          (tester) async {
        await _pumpPage(
          tester,
          Transactions(store: money, labels: labels),
          textScale: scale,
        );

        // Four MoMo payments out, and MoKash's one row is left alone.
        await tester.tap(find.bySemanticsLabel('Money out'));
        await tester.pumpAndSettle();
        expect(find.text('6 total · 5 shown'), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('Money out'));
        await tester.pumpAndSettle();
        expect(find.text('6 total · 6 shown'), findsOneWidget);

        // All clears whichever filter is on.
        await tester.tap(find.bySemanticsLabel('Money out'));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('All'));
        await tester.pumpAndSettle();
        expect(find.text('6 total · 6 shown'), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('Money in'));
        await tester.pumpAndSettle();
        expect(find.text('6 total · 2 shown'), findsOneWidget);

        // Each account keeps its own filter: one never changes the other.
        await tester.tap(find.bySemanticsLabel('Money in'));
        await tester.tap(find.bySemanticsLabel('Money out'));
        await tester.pumpAndSettle();
        expect(find.text('MOMO  4'), findsOneWidget);
        expect(find.text('MOKASH  1'), findsOneWidget);
        await tester.tap(find.textContaining('MOKASH').first);
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Money out'));
        await tester.pumpAndSettle();
        expect(find.text('MOKASH  0'), findsOneWidget);
        expect(find.text('MOMO  4'), findsOneWidget);
      });

      testWidgets('Transactions labels where money out went', (tester) async {
        await _pumpPage(
          tester,
          Transactions(store: money, labels: labels),
          textScale: scale,
        );

        await tester.tap(find.textContaining('to Bartholomew').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('ADD LABEL'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('FUEL'));
        await tester.pumpAndSettle();

        final transfer =
            money.transactions.firstWhere((t) => t.amount == 1250000);
        expect(labels.labelOf(transfer), 'Fuel');
        // The detail sheet now shows the label in place of the button.
        expect(find.text('ADD LABEL'), findsNothing);
        expect(find.text('FUEL'), findsOneWidget);

        // Money in takes no label.
        await tester.tapAt(const Offset(20, 20));
        await tester.pumpAndSettle();
        // The list row shows the label too.
        expect(find.textContaining('Fuel'), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('Money in'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('You have received 30,000 RWF from Jo'));
        await tester.pumpAndSettle();
        expect(find.text('ADD LABEL'), findsNothing);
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
