import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:momoapp/screens/splash_screen.dart';
import 'package:momoapp/theme/app_theme.dart';

void main() {
  testWidgets('the splash covers the app, then fades away', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const SplashGate(child: Text('app')),
      ),
    );
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.text('My MoMo Wallet'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1500));
    await tester.pumpAndSettle();
    expect(find.byType(SplashScreen), findsNothing);
    expect(find.text('app'), findsOneWidget);
  });
}
