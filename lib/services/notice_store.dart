import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/statement.dart';
import '../models/transaction.dart';
import 'budget_store.dart';

/// On first run, money received this recently still counts as new.
const _firstRunWindow = Duration(days: 7);

/// A weekly or monthly wrap that has not been opened yet.
typedef UnreadWrap = ({WrapPeriod period, Statement statement});

/// What the bell holds: money received and budget limits used up since the
/// bell was last opened, and last week's and last month's wraps until each
/// is opened.
typedef Notices = ({
  List<Transaction> received,
  List<UnreadWrap> wraps,
  List<BudgetWarning> limitsPassed,
});

/// Which notifications were read, kept on the phone. Read ones leave the
/// bell.
class NoticeStore extends ChangeNotifier {
  NoticeStore({SharedPreferencesAsync? preferences})
      : _preferences = preferences ?? SharedPreferencesAsync();

  static const _seenKey = 'notices.seenUpTo';
  static const _limitsKey = 'notices.limitsSeen';
  static String _wrapKey(WrapPeriod period) =>
      'notices.wrapOpened.${period.name}';

  final SharedPreferencesAsync _preferences;

  /// Money received at or before this is read. Null until loaded, and
  /// nothing is unread until then.
  DateTime? _seenUpTo;

  /// Where each kind of wrap last opened starts.
  final Map<WrapPeriod, DateTime> _wrapOpened = {};

  /// Limits used up and already shown, as "<year>-<month>:<name>", so each
  /// comes back only in a later month.
  Set<String> _limitsSeen = {};

  static String _limitKey(DateTime now, String name) =>
      '${now.year}-${now.month}:$name';

  Future<void> load({DateTime? now}) async {
    final seen = await _preferences.getInt(_seenKey);
    _limitsSeen = {...?await _preferences.getStringList(_limitsKey)};
    for (final period in WrapPeriod.values) {
      final opened = await _preferences.getInt(_wrapKey(period));
      if (opened != null) {
        _wrapOpened[period] = DateTime.fromMillisecondsSinceEpoch(opened);
      }
    }
    if (seen == null) {
      // First run: years of SMS history on the phone are not news.
      await markReceivedRead((now ?? DateTime.now()).subtract(_firstRunWindow));
      return;
    }
    _seenUpTo = DateTime.fromMillisecondsSinceEpoch(seen);
    notifyListeners();
  }

  /// The unread notices in [transactions] and this month's budget
  /// [warnings] at [now]. Wraps cover MoMo only, like the wrap screens, and
  /// a period where nothing moved has none.
  Notices unread(
    List<Transaction> transactions,
    DateTime now, {
    List<BudgetWarning> warnings = const [],
  }) {
    final seenUpTo = _seenUpTo;
    if (seenUpTo == null) {
      return (received: const [], wraps: const [], limitsPassed: const []);
    }
    final momo = transactions.where((t) => !t.isMokash);
    return (
      received: [
        for (final t in transactions)
          if (t.isIncoming && t.date.isAfter(seenUpTo)) t,
      ],
      wraps: [
        for (final period in WrapPeriod.values)
          if (period.statementBefore(momo, now) case final statement
              when statement.items.isNotEmpty &&
                  statement.start != _wrapOpened[period])
            (period: period, statement: statement),
      ],
      limitsPassed: [
        for (final w in warnings)
          if (w.usedShare >= 1 && !_limitsSeen.contains(_limitKey(now, w.name)))
            w,
      ],
    );
  }

  /// Marks budget [limits] used up this month read.
  Future<void> markLimitsRead(List<BudgetWarning> limits, DateTime now) async {
    if (limits.isEmpty) return;
    final month = _limitKey(now, '');
    _limitsSeen = {
      // Older months are dropped so the list stays small.
      for (final key in _limitsSeen)
        if (key.startsWith(month)) key,
      for (final w in limits) _limitKey(now, w.name),
    };
    notifyListeners();
    await _preferences.setStringList(_limitsKey, _limitsSeen.toList());
  }

  /// Marks money received up to [newest] read.
  Future<void> markReceivedRead(DateTime newest) async {
    if (_seenUpTo case final seen? when !newest.isAfter(seen)) return;
    _seenUpTo = newest;
    notifyListeners();
    await _preferences.setInt(_seenKey, newest.millisecondsSinceEpoch);
  }

  /// Marks the [period] wrap that starts at [start] read.
  Future<void> markWrapRead(WrapPeriod period, DateTime start) async {
    _wrapOpened[period] = start;
    notifyListeners();
    await _preferences.setInt(_wrapKey(period), start.millisecondsSinceEpoch);
  }
}
