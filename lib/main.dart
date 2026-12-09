import 'dart:convert';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'screens/home_screen.dart';
import 'screens/splash_screen.dart';
import 'services/notification_service.dart';
import 'services/sms_service.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const MyApp());
}

/// Started by MomoSmsReceiver for each MoMo SMS, even with the app closed.
/// [args] holds the SMS as JSON.
@pragma('vm:entry-point')
Future<void> momoSmsArrived(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  try {
    await notifyAboutSms(
      (jsonDecode(args.first) as Map<String, dynamic>).cast<String, Object?>(),
    );
  } finally {
    await SmsService.finishBackgroundWork();
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'My MoMo Wallet',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const SplashGate(child: HomeScreen()),
    );
  }
}
