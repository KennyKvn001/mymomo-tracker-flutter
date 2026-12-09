import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;
import 'package:share_plus/share_plus.dart';

import '../models/statement.dart';
import '../models/transaction.dart';
import '../services/money_store.dart';
import '../services/notice_store.dart';
import '../services/report_pdf.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/ledger.dart';

/// "Who you paid most" lists this many people or shops.
const _topPeople = 5;

enum _BarUnit { day, week, month }

/// Ranges up to this many days get a bar per day, then per week.
const _dailyUpTo = 14;
const _weeklyUpTo = 92;

/// Only the latest bars are kept so each stays wide enough to read.
const _maxBars = 14;

/// Report tab: the weekly and monthly wraps, insights and statements, each
/// opened as its own screen above the nav.
class ReportView extends StatelessWidget {
  const ReportView({super.key, required this.store, required this.notices});

  final MoneyStore store;
  final NoticeStore notices;

  void _open(BuildContext context, Widget page) {
    HapticFeedback.selectionClick();
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
  }

  void _openWrap(BuildContext context, WrapPeriod period) {
    HapticFeedback.selectionClick();
    openWrap(context, store: store, notices: notices, period: period);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.fromLTRB(
        12,
        MediaQuery.paddingOf(context).top + 8,
        12,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      children: [
        const ScreenTitle(
          title: 'Report',
          subtitle: 'Wraps, insights and statements',
        ),
        const BrickJoint.below(),
        _ReportRow(
          icon: LucideIcons.sparkles,
          title: 'Weekly wrap',
          subtitle: 'How last week went, Monday to Sunday',
          onTap: () => _openWrap(context, WrapPeriod.week),
        ),
        const SizedBox(height: kBrickGap),
        _ReportRow(
          icon: LucideIcons.calendarDays,
          title: 'Monthly wrap',
          subtitle: 'How last month went, start to end',
          onTap: () => _openWrap(context, WrapPeriod.month),
        ),
        const SizedBox(height: kBrickGap),
        _ReportRow(
          icon: LucideIcons.chartColumn,
          title: 'Insights',
          subtitle: 'In and out, where money went, who you paid',
          onTap: () => _open(
            context,
            _RangeReport(store: store, page: _RangePage.insights),
          ),
        ),
        const SizedBox(height: kBrickGap),
        _ReportRow(
          icon: LucideIcons.fileDown,
          title: 'Get statement',
          subtitle: 'Every transaction for chosen dates, as a PDF',
          onTap: () => _open(
            context,
            _RangeReport(store: store, page: _RangePage.statement),
          ),
        ),
      ],
    );
  }
}

/// One section of the report tab: icon, title, what it holds and a chevron.
class _ReportRow extends StatelessWidget {
  const _ReportRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return LedgerCard(
      padding: EdgeInsets.zero,
      child: Semantics(
        button: true,
        label: title,
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.card,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 18, 16),
            child: Row(
              children: [
                CircleIcon(icon, size: 42, filled: true),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.inkSoft,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                const Icon(
                  LucideIcons.chevronRight,
                  size: 18,
                  color: AppColors.inkSoft,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens last week's or last month's wrap and marks it read.
void openWrap(
  BuildContext context, {
  required MoneyStore store,
  required NoticeStore notices,
  required WrapPeriod period,
}) {
  notices.markWrapRead(period, period.startBefore(DateTime.now()));
  Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => WrapView(store: store, period: period),
    ),
  );
}

/// Last week (Monday to Sunday) or last month of MoMo, against the one
/// before. It changes when a new week or month starts.
class WrapView extends StatelessWidget {
  const WrapView({super.key, required this.store, required this.period});

  final MoneyStore store;
  final WrapPeriod period;

  @override
  Widget build(BuildContext context) {
    return BackdropPage(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final momo = store.transactions.where((t) => !t.isMokash);
          final now = DateTime.now();
          return ListView(
            padding: EdgeInsets.fromLTRB(
              12,
              MediaQuery.paddingOf(context).top + 8,
              12,
              MediaQuery.paddingOf(context).bottom + 24,
            ),
            children: [
              ScreenTitle(
                title:
                    period == WrapPeriod.week ? 'Weekly wrap' : 'Monthly wrap',
                subtitle: period == WrapPeriod.week
                    ? 'Your MoMo, Monday to Sunday'
                    : 'Your MoMo, the whole month',
                onBack: () => Navigator.pop(context),
              ),
              const BrickJoint.below(),
              _Wrap(
                period: period,
                last: period.statementBefore(momo, now),
                before: period.statementBefore(momo, now, back: 2),
              ),
            ],
          );
        },
      ),
    );
  }
}

enum _RangePage { insights, statement }

/// Insights or a statement for an account and the dates chosen; both start
/// on this month. Every transaction is only in the shared PDF.
class _RangeReport extends StatefulWidget {
  const _RangeReport({required this.store, required this.page});

  final MoneyStore store;
  final _RangePage page;

  @override
  State<_RangeReport> createState() => _RangeReportState();
}

class _RangeReportState extends State<_RangeReport> {
  late DateTimeRange _range = DateTimeRange(
    start: monthStart(DateTime.now()),
    end: DateTime.now(),
  );
  bool _isMokash = false;
  bool _sharing = false;

  String get _account => _isMokash ? 'MoKash' : 'MoMo';

  Future<void> _chooseDates() async {
    HapticFeedback.selectionClick();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2018),
      lastDate: DateTime.now(),
      initialDateRange: _range,
    );
    if (picked == null || !mounted) return;
    setState(() => _range = picked);
  }

  Future<void> _share(Statement statement) async {
    setState(() => _sharing = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await buildStatementPdf(
        statement,
        account: _account,
        generatedAt: DateTime.now(),
      );
      final day = DateFormat('yyyy-MM-dd');
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: 'application/pdf')],
          fileNameOverrides: [
            '${_account.toLowerCase()}-statement-'
                '${day.format(statement.start)}-to-'
                '${day.format(statement.lastDay)}.pdf',
          ],
          subject: '$_account statement, '
              '${rangeLabel(statement.start, statement.lastDay)}',
        ),
      );
    } on PlatformException {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not share the statement.')),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BackdropPage(
      child: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) => _content(context),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final insights = widget.page == _RangePage.insights;
    final account =
        widget.store.transactions.where((t) => t.isMokash == _isMokash);
    final first = _range.start;
    final last = _range.end;
    final statement = Statement(
      account,
      start: DateTime(first.year, first.month, first.day),
      end: DateTime(last.year, last.month, last.day + 1),
    );
    final label = rangeLabel(statement.start, statement.lastDay);
    final count = statement.items.length;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        12,
        MediaQuery.paddingOf(context).top + 8,
        12,
        MediaQuery.paddingOf(context).bottom + 24,
      ),
      children: [
        ScreenTitle(
          title: insights ? 'Insights' : 'Get statement',
          subtitle: insights
              ? 'Your money on any dates'
              : 'Every transaction as a PDF',
          onBack: () => Navigator.pop(context),
        ),
        const BrickJoint.below(),
        LedgerCard(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AccountSwitch(
                isMokash: _isMokash,
                onChanged: (value) => setState(() => _isMokash = value),
              ),
              ChipButton(
                label: label,
                icon: LucideIcons.calendarDays,
                trailingIcon: LucideIcons.chevronsUpDown,
                onTap: _chooseDates,
              ),
            ],
          ),
        ),
        const SizedBox(height: kBrickGap),
        _Totals(statement: statement),
        if (insights) ...[
          const SizedBox(height: kBrickGap),
          _InOutOverTime(statement: statement, account: _account),
          if (statement.debit > 0) ...[
            const SizedBox(height: kBrickGap),
            _Groups(
              title: 'Where it went',
              subtitle: 'Money out by type',
              groups: statement.debitsBy(kindOf),
              total: statement.debit,
            ),
            const SizedBox(height: kBrickGap),
            _Groups(
              title: 'Who you paid most',
              subtitle: 'People, shops and agents',
              groups:
                  statement.debitsBy(counterpartyOf).take(_topPeople).toList(),
              total: statement.debit,
            ),
          ],
        ] else ...[
          const SizedBox(height: 16),
          Text(
            count == 0
                ? 'No $_account transactions on these dates.'
                : '$count ${count == 1 ? 'transaction' : 'transactions'}, '
                    'with date, details, type, debit, credit and balance.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.inkSoft,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          PrimaryButton(
            label: _sharing ? 'Preparing PDF' : 'Share PDF',
            onPressed: _sharing || count == 0 ? null : () => _share(statement),
          ),
        ],
      ],
    );
  }
}

/// Last week or month of MoMo in one brick: what went out, against the one
/// before, where most of it went and the biggest payment.
class _Wrap extends StatelessWidget {
  const _Wrap({
    required this.period,
    required this.last,
    required this.before,
  });

  final WrapPeriod period;
  final Statement last;
  final Statement before;

  @override
  Widget build(BuildContext context) {
    final out = last.items.where((t) => !t.isIncoming).toList();
    final biggest =
        out.isEmpty ? null : out.reduce((a, b) => b.amount > a.amount ? b : a);
    final top = last.debitsBy(kindOf).firstOrNull;
    final previous = before.debit;
    final change = previous > 0 ? (last.debit - previous) / previous : null;
    return LedgerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${period == WrapPeriod.week ? 'Weekly' : 'Monthly'} wrap · '
                    '${rangeLabel(last.start, last.lastDay)}'
                .toUpperCase(),
            style: kCapsLabel.copyWith(fontSize: 11, color: AppColors.inkSoft),
          ),
          const SizedBox(height: 10),
          BigAmount(formatAmount(last.debit), size: 38),
          const SizedBox(height: 4),
          Text(
            out.isEmpty
                ? 'Nothing went out of MoMo last ${period.name}.'
                : 'went out of MoMo in ${out.length} '
                    '${out.length == 1 ? 'transaction' : 'transactions'}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.inkSoft,
            ),
          ),
          if (change != null)
            _fact(
              change <= 0 ? LucideIcons.trendingDown : LucideIcons.trendingUp,
              change <= 0 ? AppColors.income : AppColors.warning,
              '${(change.abs() * 100).round()}% '
              '${change <= 0 ? 'less' : 'more'} than the ${period.name} before',
            ),
          if (top != null)
            _fact(
              LucideIcons.chartPie,
              AppColors.accent,
              'Most went to ${top.label}: '
              '${(top.amount / last.debit * 100).round()}%',
            ),
          if (biggest != null)
            _fact(
              LucideIcons.arrowUpRight,
              AppColors.accent,
              'Biggest: ${formatAmount(biggest.amount)} RWF to '
              '${counterpartyOf(biggest)}, '
              '${DateFormat('EEE d MMM').format(biggest.date)}',
            ),
          if (last.credit > 0)
            _fact(
              LucideIcons.arrowDownLeft,
              AppColors.income,
              'Came in: ${formatAmount(last.credit)} RWF',
            ),
        ],
      ),
    );
  }

  Widget _fact(IconData icon, Color color, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Credit, debit, fees and net, like the top of a bank statement.
class _Totals extends StatelessWidget {
  const _Totals({required this.statement});

  final Statement statement;

  @override
  Widget build(BuildContext context) {
    final net = statement.net;
    return LedgerCard(
      child: Column(
        children: [
          _line(
            'Money in (credit)',
            signedAmount(statement.credit, isIncoming: true),
            AppColors.income,
          ),
          _line(
            'Money out (debit)',
            signedAmount(statement.debit, isIncoming: false),
            AppColors.ink,
          ),
          _line(
            'Fees',
            signedAmount(statement.fees, isIncoming: false),
            AppColors.inkSoft,
          ),
          const Divider(height: 20),
          _line(
            'Net',
            '${signedAmount(net.abs(), isIncoming: net >= 0)} RWF',
            net >= 0 ? AppColors.income : AppColors.ink,
            strong: true,
          ),
        ],
      ),
    );
  }

  Widget _line(String label, String value, Color color, {bool strong = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: strong ? 16 : 14,
                fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
                color: strong ? AppColors.ink : AppColors.inkSoft,
              ),
            ),
          ),
          // Shrinks a very large amount instead of overflowing.
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: strong ? 18 : 15,
                  fontWeight: FontWeight.w800,
                  color: color,
                  fontFeatures: kTabularFigures,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FlowBucket {
  _FlowBucket(this.start);

  final DateTime start;
  double inflow = 0;
  double outflow = 0;
}

/// Money in and out per day, week or month of [statement], oldest first.
/// Days, weeks or months with no activity stay in as zero.
({_BarUnit unit, List<_FlowBucket> buckets}) _flowBuckets(Statement statement) {
  final first = statement.start;
  final today = DateTime.now();
  final last = statement.lastDay.isAfter(today) ? today : statement.lastDay;
  final days = last.difference(first).inDays + 1;
  final unit = days <= _dailyUpTo
      ? _BarUnit.day
      : (days <= _weeklyUpTo ? _BarUnit.week : _BarUnit.month);
  DateTime keyOf(DateTime d) => switch (unit) {
        _BarUnit.day => DateTime(d.year, d.month, d.day),
        _BarUnit.week => weekStart(d),
        _BarUnit.month => DateTime(d.year, d.month),
      };
  DateTime after(DateTime key) => switch (unit) {
        _BarUnit.day => DateTime(key.year, key.month, key.day + 1),
        _BarUnit.week => DateTime(key.year, key.month, key.day + 7),
        _BarUnit.month => DateTime(key.year, key.month + 1),
      };

  final buckets = <DateTime, _FlowBucket>{};
  for (var key = keyOf(first); !key.isAfter(last); key = after(key)) {
    buckets[key] = _FlowBucket(key);
  }
  for (final Transaction t in statement.items) {
    final bucket = buckets[keyOf(t.date)];
    if (bucket == null) continue;
    if (t.isIncoming) {
      bucket.inflow += t.amount;
    } else {
      bucket.outflow += t.amount;
    }
  }
  final list = buckets.values.toList();
  return (
    unit: unit,
    buckets:
        list.length > _maxBars ? list.sublist(list.length - _maxBars) : list,
  );
}

class _InOutOverTime extends StatelessWidget {
  const _InOutOverTime({required this.statement, required this.account});

  final Statement statement;
  final String account;

  @override
  Widget build(BuildContext context) {
    final (:unit, :buckets) = _flowBuckets(statement);
    final labelFormat = switch (unit) {
      _BarUnit.day => DateFormat(buckets.length <= 8 ? 'E' : 'd'),
      _BarUnit.week => DateFormat('MMM d'),
      _BarUnit.month => DateFormat('MMM'),
    };
    final hasMoney = buckets.any((b) => b.inflow > 0 || b.outflow > 0);
    return LedgerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            'In and out over time',
            subtitle: switch (unit) {
              _BarUnit.day => 'By day',
              _BarUnit.week => 'By week, from Monday',
              _BarUnit.month => 'By month',
            },
            trailing: const _BarLegend(),
          ),
          const SizedBox(height: 18),
          if (!hasMoney)
            EmptyNote('No $account activity on these dates.')
          else
            SizedBox(
              height: 180,
              child: _FlowBars(
                bars: [
                  for (final b in buckets)
                    (
                      label: labelFormat.format(b.start),
                      inflow: b.inflow,
                      outflow: b.outflow,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _BarLegend extends StatelessWidget {
  const _BarLegend();

  @override
  Widget build(BuildContext context) {
    Widget key(Color color, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: kCapsLabel.copyWith(
                fontSize: 10.5,
                color: AppColors.inkSoft,
              ),
            ),
          ],
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        key(AppColors.income, 'IN'),
        const SizedBox(width: 10),
        key(AppColors.accent, 'OUT'),
      ],
    );
  }
}

/// Pill-shaped in and out bars side by side per period, on faint dashed
/// guides; touching a bar shows its amount.
class _FlowBars extends StatelessWidget {
  const _FlowBars({required this.bars});

  final List<({String label, double inflow, double outflow})> bars;

  @override
  Widget build(BuildContext context) {
    final top =
        bars.map((b) => math.max(b.inflow, b.outflow)).fold(0.0, math.max);
    final width = bars.length <= 8 ? 10.0 : 6.0;
    BarChartRodData rod(double value, Color color) => BarChartRodData(
          toY: value,
          color: color,
          width: width,
          borderRadius: BorderRadius.circular(width / 2),
        );
    const hidden = AxisTitles(sideTitles: SideTitles(showTitles: false));

    return BarChart(
      BarChartData(
        maxY: top * 1.15,
        alignment: BarChartAlignment.spaceAround,
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: top / 3,
          getDrawingHorizontalLine: (_) => const FlLine(
            color: AppColors.line,
            strokeWidth: 1,
            dashArray: [3, 5],
          ),
        ),
        titlesData: FlTitlesData(
          leftTitles: hidden,
          rightTitles: hidden,
          topTitles: hidden,
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (value, meta) {
                final i = value.toInt();
                // Every other label when bars are narrow, so none overlap.
                if (i < 0 || i >= bars.length || (bars.length > 8 && i.isOdd)) {
                  return const SizedBox.shrink();
                }
                return SideTitleWidget(
                  axisSide: meta.axisSide,
                  space: 8,
                  child: Text(
                    bars[i].label,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.inkSoft,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            tooltipBgColor: AppColors.paper,
            tooltipRoundedRadius: 12,
            tooltipPadding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                BarTooltipItem(
              '${rodIndex == 0 ? 'In' : 'Out'} ${formatAmount(rod.toY)}',
              TextStyle(
                color: rod.color,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        barGroups: [
          for (var i = 0; i < bars.length; i++)
            BarChartGroupData(
              x: i,
              barsSpace: 3,
              barRods: [
                rod(bars[i].inflow, AppColors.income),
                rod(bars[i].outflow, AppColors.accent),
              ],
            ),
        ],
      ),
    );
  }
}

/// Money out in groups, each with its share of [total] on a tick bar.
class _Groups extends StatelessWidget {
  const _Groups({
    required this.title,
    required this.subtitle,
    required this.groups,
    required this.total,
  });

  final String title;
  final String subtitle;
  final List<({String label, double amount, int count})> groups;
  final double total;

  @override
  Widget build(BuildContext context) {
    return LedgerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(title, subtitle: subtitle),
          for (final group in groups) ...[
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        group.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${group.count}× · '
                        '${(group.amount / total * 100).round()}% of money out',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.inkSoft,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${formatAmount(group.amount)} RWF',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    fontFeatures: kTabularFigures,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ProgressLine(value: group.amount / total),
          ],
        ],
      ),
    );
  }
}
