import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;
import 'package:share_plus/share_plus.dart';

import '../models/statement.dart';
import '../services/label_store.dart';
import '../services/money_store.dart';
import '../services/notice_store.dart';
import '../services/report_pdf.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/grouping.dart';
import '../widgets/ledger.dart';

/// "Who you paid most" lists this many people or shops.
const _topPeople = 5;

/// Day squares stay between these sizes; past the smallest the grid
/// scrolls sideways.
const _minDaySquare = 12.0;
const _maxDaySquare = 30.0;
const _daySquareGap = 3.0;

/// Report tab: the weekly and monthly wraps, insights and statements, each
/// opened as its own screen above the nav.
class ReportView extends StatelessWidget {
  const ReportView({
    super.key,
    required this.store,
    required this.notices,
    required this.labels,
  });

  final MoneyStore store;
  final NoticeStore notices;
  final LabelStore labels;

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
            _RangeReport(
              store: store,
              labels: labels,
              page: _RangePage.insights,
            ),
          ),
        ),
        const SizedBox(height: kBrickGap),
        _ReportRow(
          icon: LucideIcons.fileDown,
          title: 'Get statement',
          subtitle: 'Every transaction for chosen dates, as a PDF',
          onTap: () => _open(
            context,
            _RangeReport(
              store: store,
              labels: labels,
              page: _RangePage.statement,
            ),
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
  const _RangeReport({
    required this.store,
    required this.labels,
    required this.page,
  });

  final MoneyStore store;
  final LabelStore labels;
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
        listenable: Listenable.merge([widget.store, widget.labels]),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            12,
            MediaQuery.paddingOf(context).top + 8,
            12,
            kBrickGap,
          ),
          child: _header(label),
        ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              12,
              0,
              12,
              MediaQuery.paddingOf(context).bottom + 24,
            ),
            children: _body(statement, insights: insights),
          ),
        ),
      ],
    );
  }

  /// Title, account and dates: they stay put while the figures scroll.
  Widget _header(String label) {
    final insights = widget.page == _RangePage.insights;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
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
      ],
    );
  }

  /// The figures for [statement], under the header.
  List<Widget> _body(Statement statement, {required bool insights}) {
    final count = statement.items.length;
    return [
      _Totals(statement: statement),
      if (insights) ...[
        const SizedBox(height: kBrickGap),
        _DayGrid(statement: statement, account: _account),
        if (statement.debit > 0) ...[
          const SizedBox(height: kBrickGap),
          _Groups(
            title: 'Where it went',
            subtitle: 'Money out by category: bank, merchants and more',
            groups: statement.debitsBy(kindOf),
            total: statement.debit,
          ),
          // Labels go on MoMo money out only, in Activity.
          if (!_isMokash) ...[
            const SizedBox(height: kBrickGap),
            _Groups(
              title: 'Your labels',
              subtitle: 'Money out by the labels you add in Activity',
              groups: statement.debitsBy(
                (t) => widget.labels.labelOf(t) ?? 'No label',
              ),
              total: statement.debit,
            ),
          ],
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
    ];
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

/// Money in and money out with how many transactions each, then fees and
/// net, like the top of a bank statement.
class _Totals extends StatelessWidget {
  const _Totals({required this.statement});

  final Statement statement;

  @override
  Widget build(BuildContext context) {
    final net = statement.net;
    final inCount = statement.items.where((t) => t.isIncoming).length;
    final outCount = statement.items.length - inCount;
    String transactions(int n) =>
        '$n ${n == 1 ? 'transaction' : 'transactions'}';
    return LedgerCard(
      child: Column(
        children: [
          _line(
            'Money in',
            signedAmount(statement.credit, isIncoming: true),
            AppColors.income,
            caption: transactions(inCount),
          ),
          _line(
            'Money out',
            signedAmount(statement.debit, isIncoming: false),
            AppColors.ink,
            caption: transactions(outCount),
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

  Widget _line(
    String label,
    String value,
    Color color, {
    bool strong = false,
    String? caption,
  }) {
    final note = caption;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: strong ? 16 : 14,
                    fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
                    color: strong ? AppColors.ink : AppColors.inkSoft,
                  ),
                ),
                if (note != null)
                  Text(
                    note,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.inkFaint,
                    ),
                  ),
              ],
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

/// Money out per day as a GitHub-style grid: a column per week from Monday,
/// a row per weekday, and darker squares for days more went out. Tapping a
/// square shows its day and amount.
class _DayGrid extends StatelessWidget {
  const _DayGrid({required this.statement, required this.account});

  final Statement statement;
  final String account;

  @override
  Widget build(BuildContext context) {
    final out = <DateTime, double>{};
    for (final t in statement.items.where((t) => !t.isIncoming)) {
      final day = DateTime(t.date.year, t.date.month, t.date.day);
      out[day] = (out[day] ?? 0) + t.amount;
    }
    final levels = heatLevels(out);
    final mondays = [
      for (var monday = weekStart(statement.start);
          monday.isBefore(statement.end);
          monday = DateTime(monday.year, monday.month, monday.day + 7))
        monday,
    ];
    return LedgerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle(
            'Money out by day',
            subtitle: 'Darker squares, more went out. Tap one.',
          ),
          const SizedBox(height: 16),
          if (out.isEmpty)
            EmptyNote('No $account money out on these dates.')
          else ...[
            LayoutBuilder(
              builder: (context, constraints) {
                const labelsWidth = 30.0;
                final size =
                    ((constraints.maxWidth - labelsWidth) / mondays.length -
                            _daySquareGap)
                        .clamp(_minDaySquare, _maxDaySquare);
                final overflows = mondays.length * (size + _daySquareGap) >
                    constraints.maxWidth - labelsWidth;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: labelsWidth,
                      child: _weekdayLabels(size),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        // A long range opens on its latest weeks, like GitHub.
                        reverse: overflows,
                        child: _weeks(mondays, out, levels, size),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            const _HeatLegend(),
          ],
        ],
      ),
    );
  }

  Widget _weekdayLabels(double size) {
    const shown = {0: 'Mon', 2: 'Wed', 4: 'Fri'};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Level with the month row over the squares.
        const SizedBox(height: 18),
        for (var row = 0; row < DateTime.daysPerWeek; row++)
          SizedBox(
            height: size + _daySquareGap,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(shown[row] ?? '', style: _gridLabel),
            ),
          ),
      ],
    );
  }

  Widget _weeks(
    List<DateTime> mondays,
    Map<DateTime, double> out,
    Map<DateTime, int> levels,
    double size,
  ) {
    final dayLabel = DateFormat('EEE d MMM');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, monday) in mondays.indexed)
          Column(
            children: [
              SizedBox(
                height: 18,
                width: size + _daySquareGap,
                child: Text(
                  _monthOver(monday, first: i == 0),
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  style: _gridLabel,
                ),
              ),
              for (var d = 0; d < DateTime.daysPerWeek; d++)
                _square(
                  DateTime(monday.year, monday.month, monday.day + d),
                  out,
                  levels,
                  size,
                  dayLabel,
                ),
            ],
          ),
      ],
    );
  }

  /// The month named over the week from [monday]: the first week's, then
  /// each month whose 1st falls in its week.
  String _monthOver(DateTime monday, {required bool first}) {
    final month = DateFormat('MMM');
    if (first) {
      return month.format(
        monday.isBefore(statement.start) ? statement.start : monday,
      );
    }
    final sunday = DateTime(monday.year, monday.month, monday.day + 6);
    if (monday.day == 1) return month.format(monday);
    return sunday.month == monday.month ? '' : month.format(sunday);
  }

  Widget _square(
    DateTime day,
    Map<DateTime, double> out,
    Map<DateTime, int> levels,
    double size,
    DateFormat dayLabel,
  ) {
    final inRange =
        !day.isBefore(statement.start) && day.isBefore(statement.end);
    final amount = out[day] ?? 0;
    final square = Container(
      width: size,
      height: size,
      margin: const EdgeInsets.all(_daySquareGap / 2),
      decoration: BoxDecoration(
        // Days outside the dates chosen are left blank.
        color: inRange ? _heatColor(levels[day] ?? 0) : Colors.transparent,
        borderRadius: BorderRadius.circular(size / 4),
      ),
    );
    if (!inRange) return square;
    return Tooltip(
      message: '${dayLabel.format(day)} · '
          '${amount > 0 ? '${formatAmount(amount)} RWF out' : 'nothing out'}',
      triggerMode: TooltipTriggerMode.tap,
      child: square,
    );
  }
}

const _gridLabel = TextStyle(
  fontSize: 10.5,
  fontWeight: FontWeight.w700,
  color: AppColors.inkSoft,
);

/// Empty days in the track colour, then four steps of lavender.
Color _heatColor(int level) => level == 0
    ? AppColors.line
    : AppColors.accent.withValues(alpha: 0.25 + 0.25 * (level - 1));

class _HeatLegend extends StatelessWidget {
  const _HeatLegend();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        const Text('Less', style: _gridLabel),
        const SizedBox(width: 6),
        for (var level = 0; level <= kHeatLevels; level++)
          Container(
            width: 11,
            height: 11,
            margin: const EdgeInsets.symmetric(horizontal: 1.5),
            decoration: BoxDecoration(
              color: _heatColor(level),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        const SizedBox(width: 6),
        const Text('More', style: _gridLabel),
      ],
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
