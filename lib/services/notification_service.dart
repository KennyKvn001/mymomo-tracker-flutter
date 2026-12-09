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

/// Monday 09:00 in Kigali.
/// shortcut: Rwanda is UTC+2 all year, so the time is pinned in UTC instead
/// of loading time zone data; use the phone's zone if the app is ever used
/// outside Rwanda.
const _weeklyWrapHourUtc = 7;

// One channel each, so each kind can be turned off in system settings.
// Private: the lock screen hides amounts unless the phone is unlocked.
const _moneyChannel = AndroidNotificationDetails(
  'money',
  'Money in and out',
  channelDescription: 'Each MoMo payment, transfer and deposit.',
  importance: Importance.high,
  priority: Priority.high,
  color: AppColors.fill,
  visibility: NotificationVisibility.private,
);
const _budgetChannel = AndroidNotificationDetails(
  'budget',
  'Budget warnings',
  channelDescription: 'When a limit is nearly or fully used.',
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

Future<void> _init() => _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings(_icon),
      ),
    );

/// Asks to show notifications and books the Monday weekly wrap.
Future<void> startNotifications() async {
  await _init();
  await _plugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.requestNotificationsPermission();
  // Same id each start, so this replaces the booking instead of adding one.
  await _plugin.zonedSchedule(
    id: _weeklyWrapId,
    title: 'Your weekly wrap is ready',
    body: 'See where your MoMo went last week.',
    scheduledDate: nextWeeklyWrap(DateTime.now().toUtc()),
    notificationDetails: const NotificationDetails(android: _weeklyChannel),
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
  );
}

/// The first Monday 09:00 Kigali time after [nowUtc].
tz.TZDateTime nextWeeklyWrap(DateTime nowUtc) {
  var day = tz.TZDateTime.utc(
    nowUtc.year,
    nowUtc.month,
    nowUtc.day,
    _weeklyWrapHourUtc,
  );
  while (day.weekday != DateTime.monday || !day.isAfter(nowUtc)) {
    day = day.add(const Duration(days: 1));
  }
  return day;
}

/// Notifies about a MoMo SMS that just arrived: the money moved, then any
/// budget limit it pushed past 75% or 100%.
Future<void> notifyAboutSms(Map<String, Object?> message) async {
  final arrived = SmsService.snapshotFrom([message]).all;
  // Not a money SMS: OTPs, promos, failed-transaction notices.
  if (arrived.isEmpty) return;
  // A MoMo-to-MoKash SMS makes a row on each side; the MoMo one says it.
  final moved =
      arrived.firstWhere((t) => !t.isMokash, orElse: () => arrived.first);
  await _init();
  // Seconds since 1970 fit Android's 32-bit ids; budget ids follow it.
  final id = moved.date.millisecondsSinceEpoch ~/ 1000;
  final money = noticeFor(moved);
  await _plugin.show(
    id: id,
    title: money.title,
    body: money.body,
    notificationDetails: const NotificationDetails(android: _moneyChannel),
  );

  // The inbox may or may not hold the new SMS yet, so it is set aside.
  final inbox = (await SmsService().inboxMessages())
      .where((m) => m['body'] != message['body'])
      .toList();
  final budget = BudgetStore();
  await budget.load();
  final now = DateTime.now();
  List<BudgetWarning> warnings(List<dynamic> messages) => budget.warningsFor(
        SpendingSummary.forMonth(SmsService.snapshotFrom(messages).all, now),
      );
  final notices = budgetNotices(warnings(inbox), warnings([...inbox, message]));
  for (final (i, notice) in notices.indexed) {
    await _plugin.show(
      id: id + 1 + i,
      title: notice.title,
      body: notice.body,
      notificationDetails: const NotificationDetails(android: _budgetChannel),
    );
  }
}

/// "Money received" or the kind of money out, with who, how much and the
/// balance after.
MomoNotice noticeFor(Transaction t) {
  final balance = t.isMokash ? t.mokashBalance : t.momoBalance;
  final account = t.isMokash ? 'MoKash' : 'MoMo';
  return (
    title: t.isIncoming ? 'Money received' : kindOf(t),
    body: '${formatAmount(t.amount)} RWF '
        '${t.isIncoming ? 'from' : 'to'} ${counterpartyOf(t)}'
        '${balance == null ? '' : ' · $account balance '
            '${formatAmount(balance)} RWF'}',
  );
}

/// Limits that crossed 75% or 100% between [before] and [after]; a limit
/// already past a line is not announced again.
List<MomoNotice> budgetNotices(
  List<BudgetWarning> before,
  List<BudgetWarning> after,
) {
  double was(String name) =>
      before.where((w) => w.name == name).firstOrNull?.usedShare ?? 0;
  return [
    for (final w in after)
      if (w.usedShare >= 1 ? was(w.name) < 1 : was(w.name) < kBudgetWarnShare)
        w.usedShare >= 1
            ? (
                title: '${w.name} is used up',
                body: 'Spending this month is past the limit.',
              )
            : (
                title: '${w.name} is ${(w.usedShare * 100).round()}% used',
                body: 'Spending this month is close to the limit.',
              ),
  ];
}
