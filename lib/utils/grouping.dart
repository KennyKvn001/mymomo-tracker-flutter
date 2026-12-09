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

/// Shades a day grid has above "nothing".
const kHeatLevels = 4;

/// 1 to [kHeatLevels] for each key with an amount, by where it ranks among
/// the others, like GitHub's grid: one huge day does not wash out the rest.
/// Keys with nothing are left out.
Map<K, int> heatLevels<K>(Map<K, double> amounts) {
  final sorted = amounts.values.where((a) => a > 0).toList();
  return {
    for (final MapEntry(:key, :value) in amounts.entries)
      if (value > 0)
        key: (sorted.where((a) => a <= value).length *
                kHeatLevels /
                sorted.length)
            .ceil()
            .clamp(1, kHeatLevels),
  };
}
