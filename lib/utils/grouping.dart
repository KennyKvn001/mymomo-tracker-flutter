import '../models/transaction.dart';
import 'format.dart';

/// Splits a newest-first list into consecutive same-day groups.
List<(DateTime, List<Transaction>)> groupByDay(Iterable<Transaction> list) {
  final groups = <(DateTime, List<Transaction>)>[];
  for (final t in list) {
    if (groups.isNotEmpty && isSameDay(groups.last.$1, t.date)) {
      groups.last.$2.add(t);
    } else {
      groups.add((t.date, [t]));
    }
  }
  return groups;
}
