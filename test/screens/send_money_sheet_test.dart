import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:momoapp/screens/send_money_sheet.dart';
import 'package:momoapp/services/payment_service.dart';
import 'package:momoapp/services/recent_recipients.dart';
import 'package:momoapp/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class _FakePayments extends PaymentService {
  final sent = <(String, int)>[];
  final ekash = <(String, int)>[];
  final paid = <(String, int)>[];
  final menus = <String>[];

  @override
  Future<bool> payCode(String momoCode, int amount) async {
    paid.add((momoCode, amount));
    return true;
  }

  @override
  Future<bool> openMenu(String menuCode) async {
    menus.add(menuCode);
    return true;
  }

  @override
  Future<PickedContact?> pickContact() async =>
      (name: 'Jane Doe', phone: '+250 788 123 456');

  @override
  Future<bool> sendMoney(String mtnNumber, int amount) async {
    sent.add((mtnNumber, amount));
    return true;
  }

  @override
  Future<bool> sendEkash(String airtelNumber, int amount) async {
    ekash.add((airtelNumber, amount));
    return true;
  }

  @override
  Future<bool> sendEkashToBank(String account, int amount) async {
    ekash.add((account, amount));
    return true;
  }
}

late RecentRecipients _recents;

Future<_FakePayments> _openSheet(
  WidgetTester tester, {
  bool ekash = false,
}) async {
  final payments = _FakePayments();
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSendMoneySheet(
              context,
              ekash: ekash,
              payments: payments,
              recents: _recents,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return payments;
}

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    _recents = RecentRecipients(preferences: SharedPreferencesAsync());
  });

  testWidgets('a picked contact and an amount dial the send-money code',
      (tester) async {
    final payments = await _openSheet(tester);

    await tester.tap(find.byTooltip('Choose from contacts'));
    await tester.pumpAndSettle();
    expect(find.text('Jane Doe · 0788123456'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, '1500');
    await tester.pumpAndSettle();
    await tester.tap(find.text('SEND 1,500 RWF TO JANE DOE'));
    await tester.pumpAndSettle();

    expect(payments.sent, [('0788123456', 1500)]);
  });

  testWidgets('a non-MTN number is flagged and cannot be sent to',
      (tester) async {
    final payments = await _openSheet(tester);

    await tester.enterText(find.byType(TextField).first, '0722123456');
    await tester.enterText(find.byType(TextField).last, '1000');
    await tester.pumpAndSettle();

    expect(find.text('Use an MTN number (078 or 079).'), findsOneWidget);
    await tester.tap(find.text('SEND').last);
    await tester.pumpAndSettle();
    expect(payments.sent, isEmpty);
  });

  testWidgets('a person sent to before is one tap away next time',
      (tester) async {
    await _recents.add(SendTo.momo, (number: '0788123456', name: 'Jane Doe'));
    final payments = await _openSheet(tester);

    await tester.tap(find.bySemanticsLabel('Send to Jane Doe'));
    await tester.enterText(find.byType(TextField).last, '700');
    await tester.pumpAndSettle();
    await tester.tap(find.text('SEND 700 RWF TO JANE DOE'));
    await tester.pumpAndSettle();

    expect(payments.sent, [('0788123456', 700)]);
  });

  testWidgets('eKash takes an Airtel number and dials eKash', (tester) async {
    final payments = await _openSheet(tester, ekash: true);

    expect(find.text('Send with eKash'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '0788123456');
    await tester.pumpAndSettle();
    expect(find.text('Use an Airtel number (072 or 073).'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '0738123456');
    await tester.enterText(find.byType(TextField).last, '2000');
    await tester.pumpAndSettle();
    await tester.tap(find.text('SEND 2,000 RWF TO 0738123456'));
    await tester.pumpAndSettle();

    expect(payments.ekash, [('0738123456', 2000)]);
    expect(await _recents.load(SendTo.ekash), [
      (number: '0738123456', name: null),
    ]);
  });

  testWidgets('Pay takes a MoMo code and an amount and dials MoMo Pay',
      (tester) async {
    final payments = await _openSheet(tester);
    await tester.tap(find.bySemanticsLabel('Pay'));
    await tester.pumpAndSettle();

    // Letters and symbols never reach the code field.
    await tester.enterText(find.byType(TextField).first, '12*34#56');
    await tester.enterText(find.byType(TextField).last, '2000');
    await tester.pumpAndSettle();
    await tester.tap(find.text('PAY 2,000 RWF TO 123456'));
    await tester.pumpAndSettle();

    expect(payments.paid, [('123456', 2000)]);
  });

  testWidgets('Pay stays off until the code and amount are valid',
      (tester) async {
    final payments = await _openSheet(tester);
    await tester.tap(find.bySemanticsLabel('Pay'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, '12');
    await tester.enterText(find.byType(TextField).last, '500');
    await tester.pumpAndSettle();
    await tester.tap(find.text('PAY').last);
    await tester.pumpAndSettle();

    expect(payments.paid, isEmpty);
  });

  testWidgets('eKash to a bank dials the account and amount', (tester) async {
    final payments = await _openSheet(tester, ekash: true);
    await tester.tap(find.bySemanticsLabel('Bank'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '400-123 456');
    await tester.enterText(find.byType(TextField).last, '7000');
    await tester.pumpAndSettle();
    await tester.tap(find.text('SEND 7,000 RWF TO 400123456'));
    await tester.pumpAndSettle();

    expect(payments.ekash, [('400123456', 7000)]);
  });
}
