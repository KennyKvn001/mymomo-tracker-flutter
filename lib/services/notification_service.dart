import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../models/spending_summary.dart';
import '../models/statement.dart';
import '../models/transaction.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import 'budget_store.dart';
import 'sms_service.dart';

/// A notification's text.
typedef MomoNotice = ({String title, String body});

final _plugin = FlutterLocalNotificationsPlugin();

/// White bricks on transparent, so Android can tint it in the status bar.
const _icon = '@mipmap/ic_launcher_foreground';

const _weeklyWrapId = 1;
const _monthlyWrapId = 2;

/// 09:00 in Kigali, when wraps are announced.
/// shortcut: Rwanda is UTC+2 all year, so the time is pinned in UTC instead
/// of loading time zone data; use the phone's zone if the app is ever used
/// outside Rwanda.
const _wrapHourUtc = 7;

// One channel each, so each kind can be turned off in system settings.
// Private: the lock screen hides amounts unless the phone is unlocked.
const _moneyChannel = AndroidNotificationDetails(
  'money',
  'Money received',
  channelDescription: 'Each time money arrives in MoMo or MoKash.',
  importance: Importance.high,
  priority: Priority.high,
  color: AppColors.fill,
  visibility: NotificationVisibility.private,
);
const _budgetChannel = AndroidNotificationDetails(
  'budget',
  'Budget limits',
  channelDescription: 'When spending uses up a limit you set.',
  importance: Importance.high,
  priority: Priority.high,
  color: AppColors.fill,
  visibility: NotificationVisibility.private,
);
const _weeklyChannel = AndroidNotificationDetails(
  'weekly_wrap',
  'Weekly wrap',
  channelDescription: 'Every Monday: how last week went.',
  color: AppColors.fill,
);
const _monthlyChannel = AndroidNotificationDetails(
  'monthly_wrap',
  'Monthly wrap',
  channelDescription: 'On the 1st: how last month went.',
  color: AppColors.fill,
);

Future<void> _init() => _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(_icon),
      ),
    );

/// Asks to show notifications and books the weekly and monthly wraps.
Future<void> startNotifications() async {
  await _init();
  await _plugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.requestNotificationsPermission();
  final nowUtc = DateTime.now().toUtc();
  // Same ids each start, so this replaces the bookings instead of adding.
  await _plugin.zonedSchedule(
    id: _weeklyWrapId,
    title: 'Your weekly wrap is ready',
    body: 'See where your MoMo went last week.',
    scheduledDate: nextWeeklyWrap(nowUtc),
    notificationDetails: const NotificationDetails(android: _weeklyChannel),
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
  );
  await _plugin.zonedSchedule(
    id: _monthlyWrapId,
    title: 'Your monthly wrap is ready',
    body: 'See where your MoMo went last month.',
    scheduledDate: nextMonthlyWrap(nowUtc),
    notificationDetails: const NotificationDetails(android: _monthlyChannel),
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    matchDateTimeComponents: DateTimeComponents.dayOfMonthAndTime,
  );
}

/// The first Monday 09:00 Kigali time after [nowUtc].
tz.TZDateTime nextWeeklyWrap(DateTime nowUtc) {
  var day = tz.TZDateTime.utc(
    nowUtc.year,
    nowUtc.month,
    nowUtc.day,
    _wrapHourUtc,
  );
  while (day.weekday != DateTime.monday || !day.isAfter(nowUtc)) {
    day = day.add(const Duration(days: 1));
  }
  return day;
}

/// The first 1st-of-the-month 09:00 Kigali time after [nowUtc].
tz.TZDateTime nextMonthlyWrap(DateTime nowUtc) {
  final thisMonth =
      tz.TZDateTime.utc(nowUtc.year, nowUtc.month, 1, _wrapHourUtc);
  return thisMonth.isAfter(nowUtc)
      ? thisMonth
      : tz.TZDateTime.utc(nowUtc.year, nowUtc.month + 1, 1, _wrapHourUtc);
}

/// Notifies about a MoMo SMS that just arrived: money received, then any
/// budget limit the money spent used up. Other SMS make no notification.
Future<void> notifyAboutSms(Map<String, Object?> message) async {
  final arrived = SmsService.snapshotFrom([message]).all;
  // Not a money SMS: OTPs, promos, failed-transaction notices.
  if (arrived.isEmpty) return;
  await _init();
  // Seconds since 1970 fit Android's 32-bit ids; each notice adds one.
  final id = arrived.first.date.millisecondsSinceEpoch ~/ 1000;
  for (final (i, t) in arrived.indexed) {
    if (!t.isIncoming) continue;
    final notice = noticeFor(t);
    await _plugin.show(
      id: id + i,
      title: notice.title,
      body: notice.body,
      notificationDetails: const NotificationDetails(android: _moneyChannel),
    );
  }
  // Only money out can use up a limit.
  if (arrived.every((t) => t.isIncoming)) return;

  final budget = BudgetStore();
  await budget.load();
  // The inbox may or may not hold the new SMS yet, so it is set aside.
  final inbox = (await SmsService().inboxMessages())
      .where((m) => m['body'] != message['body'])
      .toList();
  final now = DateTime.now();
  List<BudgetWarning> warnings(List<dynamic> messages) => budget.warningsFor(
        SpendingSummary.forMonth(SmsService.snapshotFrom(messages).all, now),
      );
  final passed = limitsPassed(warnings(inbox), warnings([...inbox, message]));
  for (final (i, notice) in passed.indexed) {
    await _plugin.show(
      id: id + arrived.length + i,
      title: notice.title,
      body: notice.body,
      notificationDetails: const NotificationDetails(android: _budgetChannel),
    );
  }
}

/// Limits [after] has used up that [before] had not; a limit already used
/// up is not announced again.
List<MomoNotice> limitsPassed(
  List<BudgetWarning> before,
  List<BudgetWarning> after,
) {
  bool wasPassed(String name) =>
      before.any((w) => w.name == name && w.usedShare >= 1);
  return [
    for (final w in after)
      if (w.usedShare >= 1 && !wasPassed(w.name))
        (
          title: '${w.name} is used up',
          body: 'Spending this month passed the limit you set.',
        ),
  ];
}

/// Which account money was received on, who sent it, how much and the
/// balance after.
MomoNotice noticeFor(Transaction t) {
  final balance = t.isMokash ? t.mokashBalance : t.momoBalance;
  return (
    title: 'Money received on ${t.isMokash ? 'MoKash' : 'MoMo'}',
    body: '${formatAmount(t.amount)} RWF from ${counterpartyOf(t)}'
        '${balance == null ? '' : ' · Balance ${formatAmount(balance)} RWF'}',
  );
}
