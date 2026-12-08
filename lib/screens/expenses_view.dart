import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

import '../models/expense_category.dart';
import '../models/spending_summary.dart';
import '../services/money_store.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/grouping.dart';
import '../widgets/ledger.dart';

/// Where the MoMo money went, month by month.
class ExpensesView extends StatefulWidget {
  const ExpensesView({super.key, required this.store});

  final MoneyStore store;

  @override
  State<ExpensesView> createState() => _ExpensesViewState();
}

class _ExpensesViewState extends State<ExpensesView> {
  DateTime _month = monthStart(DateTime.now());
  ExpenseCategory? _filter;

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
      _filter = null;
    });
  }

  void _toggleFilter(ExpenseCategory category) {
    setState(() => _filter = _filter == category ? null : category);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) => ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          MediaQuery.paddingOf(context).top + 16,
          20,
          120,
        ),
        children: [
          ScreenTitle(
            title: 'Expenses',
            trailing: [
              _MonthSwitcher(
                month: _month,
                isCurrent: _month == monthStart(DateTime.now()),
                onShift: _shiftMonth,
              ),
            ],
          ),
          const SizedBox(height: 22),
          ..._content(),
        ],
      ),
    );
  }

  List<Widget> _content() {
    final store = widget.store;
    if (store.snapshot == null) {
      return [
        store.hasError
            ? const NoticeCard(
                title: 'No SMS access',
                message: 'Open Home and allow access to your MoMo messages.',
              )
            : const NoticeCard(
                title: 'Reading your messages…',
                message: 'Adding up every payment. One moment.',
              ),
      ];
    }

    final now = DateTime.now();
    final isCurrent = _month == monthStart(now);
    final summary = SpendingSummary.forMonth(store.transactions, _month);
    final previous = SpendingSummary.forMonth(
      store.transactions,
      DateTime(_month.year, _month.month - 1),
    );
    final throughDay = isCurrent ? now.day : summary.byDay.length;
    final filter = _filter;
    final items = filter == null
        ? summary.items
        : summary.items.where((t) => ExpenseCategory.of(t) == filter).toList();

    return [
      _Total(
        summary: summary,
        previousTotal: previous.totalThroughDay(throughDay),
        isCurrent: isCurrent,
      ),
      const SizedBox(height: 20),
      _DailyCard(summary: summary, today: isCurrent ? now.day - 1 : null),
      const SizedBox(height: 28),
      const SectionTitle('Where it went'),
      const SizedBox(height: 10),
      if (summary.total == 0)
        NoticeCard(
          title: 'Nothing spent',
          message:
              'No payments from your MoMo wallet in ${monthLabel(_month)}.',
        )
      else
        _CategoryList(
          summary: summary,
          selected: filter,
          onSelect: _toggleFilter,
        ),
      if (items.isNotEmpty) ...[
        const SizedBox(height: 28),
        SectionTitle(
          filter == null ? 'Payments' : filter.label,
          trailing: filter == null
              ? null
              : TextButton(
                  onPressed: () => setState(() => _filter = null),
                  child: const Text('Show all'),
                ),
        ),
        const SizedBox(height: 10),
        for (final group in groupByDay(items))
          DayGroup(day: group.$1, transactions: group.$2),
      ],
    ];
  }
}

class _MonthSwitcher extends StatelessWidget {
  const _MonthSwitcher({
    required this.month,
    required this.isCurrent,
    required this.onShift,
  });

  final DateTime month;
  final bool isCurrent;
  final ValueChanged<int> onShift;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.pill,
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _arrow(LucideIcons.chevronLeft, 'Previous month', () => onShift(-1)),
          SizedBox(
            width: 44,
            child: Text(
              shortMonthLabel(month),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
          ),
          _arrow(
            LucideIcons.chevronRight,
            'Next month',
            isCurrent ? null : () => onShift(1),
          ),
        ],
      ),
    );
  }

  Widget _arrow(IconData icon, String label, VoidCallback? onTap) {
    return IconButton(
      onPressed: onTap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onTap();
            },
      tooltip: label,
      icon: Icon(icon, size: 18),
      color: AppColors.ink,
      disabledColor: AppColors.line,
      visualDensity: VisualDensity.compact,
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({
    required this.summary,
    required this.previousTotal,
    required this.isCurrent,
  });

  final SpendingSummary summary;

  /// The previous month over the same stretch of days.
  final double previousTotal;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final count = summary.items.length;
    final countText = count == 1 ? '1 payment' : '$count payments';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Spent in ${monthLabel(summary.month)}',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.inkSoft,
          ),
        ),
        const SizedBox(height: 2),
        BigAmount(formatAmount(summary.total)),
        const SizedBox(height: 4),
        Text(
          '$countText${_comparison()}',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.inkSoft,
          ),
        ),
      ],
    );
  }

  String _comparison() {
    if (previousTotal <= 0) return '';
    final change =
        ((summary.total - previousTotal) / previousTotal * 100).round();
    final previousMonth = shortMonthLabel(
      DateTime(summary.month.year, summary.month.month - 1),
    );
    final soFar = isCurrent ? ' so far' : '';
    if (change == 0) return ' · same as $previousMonth$soFar';
    final direction = change > 0 ? 'more' : 'less';
    return ' · ${change.abs()}% $direction than $previousMonth$soFar';
  }
}

class _DailyCard extends StatelessWidget {
  const _DailyCard({required this.summary, required this.today});

  final SpendingSummary summary;
  final int? today;

  @override
  Widget build(BuildContext context) {
    final peak = summary.byDay.fold<double>(0, (a, b) => a > b ? a : b);
    final days = summary.byDay.length;
    const small = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w600,
      color: AppColors.inkFaint,
    );
    return LedgerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Day by day',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
              ),
              if (peak > 0)
                Text(
                  'Top day ${formatAmount(peak)}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.inkSoft,
                    fontFeatures: kTabularFigures,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          DayBars(
            values: summary.byDay,
            today: today,
            semanticLabel:
                'Spending per day. Highest day ${formatAmount(peak)} RWF.',
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('1', style: small),
              Text('$days', style: small),
            ],
          ),
        ],
      ),
    );
  }
}

class _CategoryList extends StatelessWidget {
  const _CategoryList({
    required this.summary,
    required this.selected,
    required this.onSelect,
  });

  final SpendingSummary summary;
  final ExpenseCategory? selected;
  final ValueChanged<ExpenseCategory> onSelect;

  @override
  Widget build(BuildContext context) {
    final ranked = summary.ranked;
    return Material(
      color: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: AppRadius.card,
        side: BorderSide(color: AppColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < ranked.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14),
            _CategoryRow(
              category: ranked[i].key,
              amount: ranked[i].value,
              share: ranked[i].value / summary.total,
              selected: selected == ranked[i].key,
              onTap: () => onSelect(ranked[i].key),
            ),
          ],
        ],
      ),
    );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    required this.category,
    required this.amount,
    required this.share,
    required this.selected,
    required this.onTap,
  });

  final ExpenseCategory category;
  final double amount;
  final double share;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${category.label}, ${formatAmount(amount)} RWF',
      excludeSemantics: true,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          color: selected ? AppColors.accentTint : Colors.transparent,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Column(
            children: [
              Row(
                children: [
                  CircleIcon(
                    categoryIcon(category),
                    size: 36,
                    filled: selected,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          category.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        Text(
                          '${_percentLabel(share)} of spending',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.inkSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    formatAmount(amount),
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      fontFeatures: kTabularFigures,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ProgressLine(value: share),
            ],
          ),
        ),
      ),
    );
  }
}

/// "<1%" instead of a misleading "0%" for a small but real share.
String _percentLabel(double share) {
  final percent = (share * 100).round();
  return percent == 0 && share > 0 ? '<1%' : '$percent%';
}
