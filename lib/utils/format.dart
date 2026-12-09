import 'package:intl/intl.dart';

final _amountFormat = NumberFormat('#,##0', 'en_US');

/// Whole-franc amount with thousand separators: 1234567.4 -> "1,234,567".
String formatAmount(double value) => _amountFormat.format(value.round());

/// "+1,200" for money in, "−1,200" (true minus sign) for money out.
String signedAmount(double value, {required bool isIncoming}) =>
    '${isIncoming ? '+' : '−'}${formatAmount(value)}';

final _leadingUssd = RegExp(r'^(?:\*[^\s*]*)+\*');

/// SMS text without the leading USSD code MTN puts on some messages:
/// "*165*S*1,000 RWF transferred to ..." -> "1,000 RWF transferred to ...".
String displayDescription(String description) =>
    description.replaceFirst(_leadingUssd, '').trim();

DateTime monthStart(DateTime date) => DateTime(date.year, date.month);

int daysInMonth(DateTime month) => DateTime(month.year, month.month + 1, 0).day;

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// "Today", "Yesterday", "Mon 3 Dec", or "3 Dec 2025" for another year.
String dayLabel(DateTime date, {DateTime? now}) {
  final today = now ?? DateTime.now();
  if (isSameDay(date, today)) return 'Today';
  if (isSameDay(date, DateTime(today.year, today.month, today.day - 1))) {
    return 'Yesterday';
  }
  if (date.year == today.year) return DateFormat('EEE d MMM').format(date);
  return DateFormat('d MMM y').format(date);
}

String timeLabel(DateTime date) => DateFormat('HH:mm').format(date);

String monthLabel(DateTime month) => DateFormat('MMMM y').format(month);

/// "December": the month name alone.
String monthNameLabel(DateTime month) => DateFormat('MMMM').format(month);

String timeAgo(DateTime date, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(date);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return DateFormat('d MMM').format(date);
}

/// "Dec 1 – 7, 2026", or "Nov 30 – Dec 6, 2026" across months.
String rangeLabel(DateTime first, DateTime last) {
  final end =
      DateFormat(first.month == last.month ? 'd, y' : 'MMM d, y').format(last);
  return '${DateFormat('MMM d').format(first)} – $end';
}
