import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;
import 'package:momoapp/screens/home_screen.dart';
import 'package:momoapp/theme/app_theme.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  testWidgets('the Send button in the bottom nav opens the send sheet',
      (tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const HomeScreen()),
    );
    // The SMS load never finishes in tests, so pumpAndSettle would time out.
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.bySemanticsLabel('Send money'));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Send money'), findsOneWidget);
  });

  testWidgets('Budget and Report are tabs in the nav', (tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const HomeScreen()),
    );
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.bySemanticsLabel('Budget'));
    // Frames to start the page slide, finish it, then build the page.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('No budget yet'), findsOneWidget);
    // A tab, not a pushed screen: no back arrow.
    expect(find.byIcon(LucideIcons.arrowLeft), findsNothing);

    await tester.tap(find.bySemanticsLabel('Report'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('Get statement'), findsOneWidget);
    expect(find.byIcon(LucideIcons.arrowLeft), findsNothing);
  });
}
