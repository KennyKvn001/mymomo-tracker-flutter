import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

import '../models/transaction.dart';
import '../services/money_store.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/ledger.dart';

enum _AnalyticsPeriod { week, month, all, custom }

/// Net flow, in/out breakdown and largest outflows for one account over a
/// chosen window.
class AnalyticsView extends StatefulWidget {
  const AnalyticsView({
    super.key,
    required this.store,
    this.showBackButton = false,
  });

  final MoneyStore store;

  /// For callers that push this view instead of showing it as a tab.
  final bool showBackButton;

  @override
  State<AnalyticsView> createState() => _AnalyticsViewState();
}

class _AnalyticsViewState extends State<AnalyticsView> {
  _AnalyticsPeriod _period = _AnalyticsPeriod.month;
  bool _isMokash = false;
  DateTimeRange? _customRange;

  String get _accountLabel => _isMokash ? 'MoKash' : 'MoMo';

  DateTime _periodStart(DateTime now) {
    switch (_period) {
      case _AnalyticsPeriod.week:
        return now.subtract(const Duration(days: 7));
      case _AnalyticsPeriod.month:
        return DateTime(now.year, now.month);
      case _AnalyticsPeriod.all:
        return DateTime(2000);
      case _AnalyticsPeriod.custom:
        return _customRange?.start ?? DateTime(2000);
    }
  }

  /// Start of the day after a custom range, so its last day is kept.
  DateTime? _periodEndExclusive() {
    final range = _customRange;
    if (_period != _AnalyticsPeriod.custom || range == null) return null;
    final end = range.end;
    return DateTime(end.year, end.month, end.day).add(const Duration(days: 1));
  }

  String _periodLabel() {
    switch (_period) {
      case _AnalyticsPeriod.week:
        return 'This week';
      case _AnalyticsPeriod.month:
        return 'This month';
      case _AnalyticsPeriod.all:
        return 'All time';
      case _AnalyticsPeriod.custom:
        final range = _customRange;
        if (range == null) return 'Custom';
        return '${_shortDate(range.start)} – ${_shortDate(range.end)}';
    }
  }

  Future<void> _choosePeriod() async {
    HapticFeedback.selectionClick();
    final picked = await showModalBottomSheet<_AnalyticsPeriod>(
      context: context,
      builder: (_) => _PeriodPickerSheet(current: _period),
    );
    if (picked == null || !mounted) return;

    if (picked != _AnalyticsPeriod.custom) {
      setState(() => _period = picked);
      return;
    }
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2018),
      lastDate: now,
      initialDateRange: _customRange ??
          DateTimeRange(
              start: now.subtract(const Duration(days: 30)), end: now),
    );
    if (range == null || !mounted) return;
    setState(() {
      _period = _AnalyticsPeriod.custom;
      _customRange = range;
    });
  }

  /// The selected account's transactions inside the active window.
  List<Transaction> _filtered(List<Transaction> all) {
    final scoped = all.where((t) => t.isMokash == _isMokash).toList();
    if (_period == _AnalyticsPeriod.all) return scoped;
    final start = _periodStart(DateTime.now());
    final endExclusive = _periodEndExclusive();
    return scoped.where((t) {
      if (t.date.isBefore(start)) return false;
      if (endExclusive != null && !t.date.isBefore(endExclusive)) return false;
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final content = ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        return RefreshIndicator(
          onRefresh: store.load,
          color: AppColors.ink,
          backgroundColor: AppColors.surface,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              20,
              MediaQuery.paddingOf(context).top + 16,
              20,
              120,
            ),
            children: [
              ScreenTitle(
                title: 'Insights',
                onBack:
                    widget.showBackButton ? () => Navigator.pop(context) : null,
                trailing: [
                  RoundIconButton(
                    icon: LucideIcons.refreshCw,
                    label: 'Refresh',
                    busy: store.isLoading,
                    onTap: store.load,
                  ),
                ],
              ),
              const SizedBox(height: 22),
              AccountSwitch(
                isMokash: _isMokash,
                onChanged: (value) => setState(() => _isMokash = value),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: ChipButton(
                  label: _periodLabel(),
                  icon: LucideIcons.calendarDays,
                  trailingIcon: LucideIcons.chevronsUpDown,
                  onTap: _choosePeriod,
                ),
              ),
              const SizedBox(height: 20),
              ..._body(store),
            ],
          ),
        );
      },
    );
    // Pushed on its own route it needs a page; as a tab the shell gives one.
    return widget.showBackButton ? Scaffold(body: content) : content;
  }

  List<Widget> _body(MoneyStore store) {
    if (store.snapshot == null) {
      if (store.hasError) {
        return [
          NoticeCard(
            title: 'Could not load insights',
            message: store.smsBlocked
                ? 'SMS access is turned off for this app.'
                : 'The MoMo messages could not be read.',
          ),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: PrimaryButton(
              label: store.smsBlocked ? 'Open settings' : 'Try again',
              onPressed: store.requestAccess,
            ),
          ),
        ];
      }
      return const [
        Padding(
          padding: EdgeInsets.only(top: 80),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }

    final txs = _filtered(store.transactions);
    return [
      _netFlow(txs),
      const SizedBox(height: 28),
      _breakdown(txs),
      const SizedBox(height: 16),
      _topOutflows(txs),
    ];
  }

  Widget _netFlow(List<Transaction> txs) {
    var income = 0.0;
    var expense = 0.0;
    for (final t in txs) {
      if (t.isIncoming) {
        income += t.amount;
      } else {
        expense += t.amount;
      }
    }
    final net = income - expense;
    final isUp = net >= 0;
    final spots = _netSpots(txs);
    final direction = _isMokash
        ? (isUp ? 'Growing' : 'Drawing')
        : (isUp ? 'Saving' : 'Spending');
    final directionColor = isUp ? AppColors.income : AppColors.danger;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$_accountLabel net · ${_periodLabel()}',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.inkSoft,
          ),
        ),
        const SizedBox(height: 2),
        BigAmount(
          txs.isEmpty ? '—' : '${isUp ? '+' : '−'}${formatAmount(net.abs())}',
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            if (txs.isNotEmpty) ...[
              Icon(
                isUp ? LucideIcons.trendingUp : LucideIcons.trendingDown,
                size: 15,
                color: directionColor,
              ),
              const SizedBox(width: 4),
              Text(
                direction,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: directionColor,
                ),
              ),
              const Text(
                ' · ',
                style: TextStyle(color: AppColors.inkFaint),
              ),
            ],
            Flexible(
              child: Text(
                txs.isEmpty
                    ? 'No transactions in this window'
                    : 'Across ${txs.length} transactions',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.inkSoft,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        LedgerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 72,
                child: spots.length < 2
                    ? const Center(
                        child: EmptyNote('Not enough activity to chart'),
                      )
                    : _Sparkline(spots: spots),
              ),
              const SizedBox(height: 8),
              Text(
                _isMokash
                    ? 'Deposits in − withdrawals out'
                    : 'Money in − money out',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.inkFaint,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: StatTile(
                label: _isMokash ? 'Deposits' : 'Money in',
                value: formatAmount(income),
                valueColor: AppColors.income,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: StatTile(
                label: _isMokash ? 'Withdrawals' : 'Money out',
                value: formatAmount(expense),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _breakdown(List<Transaction> txs) {
    var income = 0.0;
    var expense = 0.0;
    var payment = 0.0;
    for (final t in txs) {
      if (t.isIncoming) {
        income += t.amount;
      } else if (t.isPayment) {
        payment += t.amount;
      } else {
        expense += t.amount;
      }
    }
    final total = income + expense + payment;
    // Zero segments are dropped so the legend only lists what moved.
    final entries = <({Color color, String label, double amount})>[
      (
        color: AppColors.income,
        label: _isMokash ? 'Deposits' : 'Income',
        amount: income,
      ),
      (
        color: AppColors.ink,
        label: _isMokash ? 'Withdrawals' : 'Transfers',
        amount: expense,
      ),
      if (!_isMokash)
        (color: AppColors.accent, label: 'Payments', amount: payment),
    ].where((e) => e.amount > 0).toList();

    return LedgerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            'Where money moved',
            subtitle: '$_accountLabel in and out',
          ),
          const SizedBox(height: 16),
          if (total == 0)
            EmptyNote('No $_accountLabel activity in this window.')
          else
            Row(
              children: [
                SizedBox.square(
                  dimension: 124,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      PieChart(
                        PieChartData(
                          sectionsSpace: 2,
                          centerSpaceRadius: 42,
                          startDegreeOffset: -90,
                          sections: [
                            for (final e in entries)
                              PieChartSectionData(
                                value: e.amount,
                                color: e.color,
                                radius: 16,
                                showTitle: false,
                              ),
                          ],
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${txs.length}',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                              fontFeatures: kTabularFigures,
                            ),
                          ),
                          const Text(
                            'transactions',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < entries.length; i++) ...[
                        if (i > 0) const SizedBox(height: 12),
                        _LegendRow(
                          color: entries[i].color,
                          label: entries[i].label,
                          amount: entries[i].amount,
                          share: entries[i].amount / total,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _topOutflows(List<Transaction> txs) {
    final top = (txs.where((t) => !t.isIncoming).toList()
          ..sort((a, b) => b.amount.compareTo(a.amount)))
        .take(5)
        .toList();
    final maxAmount = top.isEmpty ? 1.0 : math.max(1.0, top.first.amount);

    return LedgerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            _isMokash ? 'Top withdrawals' : 'Top expenses',
            subtitle: 'Largest $_accountLabel outflows in this window',
          ),
          const SizedBox(height: 14),
          if (top.isEmpty)
            EmptyNote(
              _isMokash
                  ? 'No MoKash withdrawals in this window.'
                  : 'No outgoing MoMo transactions in this window.',
            )
          else
            for (var i = 0; i < top.length; i++)
              Padding(
                padding: EdgeInsets.only(bottom: i == top.length - 1 ? 0 : 16),
                child: _OutflowRow(
                  rank: i + 1,
                  label: _shortDescription(top[i].description),
                  detail:
                      '${_isMokash ? 'Withdrawal' : (top[i].isPayment ? 'Payment' : 'Transfer')}'
                      ' · ${_shortDate(top[i].date)}',
                  amount: top[i].amount,
                  ratio: (top[i].amount / maxAmount).clamp(0.05, 1.0),
                ),
              ),
        ],
      ),
    );
  }

  /// Net (in − out) across the window in at most 30 buckets, so the line
  /// reads cleanly even when the data has gaps.
  List<FlSpot> _netSpots(List<Transaction> txs) {
    if (txs.isEmpty) return const [];
    final now = DateTime.now();
    final start = _period == _AnalyticsPeriod.all
        ? txs.map((t) => t.date).reduce((a, b) => a.isBefore(b) ? a : b)
        : _periodStart(now);
    final spanDays = math.max(1, now.difference(start).inDays);
    final buckets = math.min(spanDays + 1, 30);
    final bucketSizeMs =
        (now.millisecondsSinceEpoch - start.millisecondsSinceEpoch) / buckets;
    if (bucketSizeMs <= 0) return const [];

    final values = List<double>.filled(buckets, 0);
    for (final t in txs) {
      final offset =
          t.date.millisecondsSinceEpoch - start.millisecondsSinceEpoch;
      if (offset < 0) continue;
      final index = math.min((offset / bucketSizeMs).floor(), buckets - 1);
      values[index] += t.isIncoming ? t.amount : -t.amount;
    }
    return [for (var i = 0; i < buckets; i++) FlSpot(i.toDouble(), values[i])];
  }
}

String _shortDate(DateTime date) => DateFormat('MMM d').format(date);

String _shortDescription(String raw) {
  var text = displayDescription(raw).replaceAll(RegExp(r'\s+'), ' ').trim();
  for (final prefix in [
    RegExp(r"^Y'ello[\.,]?\s*", caseSensitive: false),
    RegExp(r'^MTN[ -]?Rwandacell\s*', caseSensitive: false),
  ]) {
    text = text.replaceFirst(prefix, '');
  }
  if (text.isEmpty) return 'Transaction';
  return text.length > 40 ? '${text.substring(0, 40).trimRight()}…' : text;
}

class _Sparkline extends StatelessWidget {
  const _Sparkline({required this.spots});

  final List<FlSpot> spots;

  @override
  Widget build(BuildContext context) {
    final ys = spots.map((e) => e.y);
    return LineChart(
      LineChartData(
        gridData: const FlGridData(show: false),
        titlesData: const FlTitlesData(show: false),
        borderData: FlBorderData(show: false),
        lineTouchData: const LineTouchData(enabled: false),
        minY: ys.reduce(math.min) - 1,
        maxY: ys.reduce(math.max) + 1,
        extraLinesData: ExtraLinesData(
          horizontalLines: [
            HorizontalLine(y: 0, color: AppColors.line, strokeWidth: 1),
          ],
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.32,
            preventCurveOverShooting: true,
            barWidth: 2.4,
            color: AppColors.ink,
            dotData: const FlDotData(show: false),
          ),
        ],
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.color,
    required this.label,
    required this.amount,
    required this.share,
  });

  final Color color;
  final String label;
  final double amount;
  final double share;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 3),
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              Text(
                '${formatAmount(amount)} RWF · ${(share * 100).round()}%',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.inkSoft,
                  fontFeatures: kTabularFigures,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _OutflowRow extends StatelessWidget {
  const _OutflowRow({
    required this.rank,
    required this.label,
    required this.detail,
    required this.amount,
    required this.ratio,
  });

  final int rank;
  final String label;
  final String detail;
  final double amount;
  final double ratio;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: AppColors.paper,
            shape: BoxShape.circle,
          ),
          child: Text(
            '$rank',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatAmount(amount),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      fontFeatures: kTabularFigures,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              ProgressLine(value: ratio, height: 5),
              const SizedBox(height: 5),
              Text(
                detail,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.inkSoft,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Pops the chosen [_AnalyticsPeriod]; for `custom` the caller then opens
/// the date range picker.
class _PeriodPickerSheet extends StatelessWidget {
  const _PeriodPickerSheet({required this.current});

  final _AnalyticsPeriod current;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Show data for',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 10),
            _option(context, LucideIcons.calendarRange, 'This week',
                _AnalyticsPeriod.week),
            _option(context, LucideIcons.calendar, 'This month',
                _AnalyticsPeriod.month),
            _option(context, LucideIcons.infinity, 'All time',
                _AnalyticsPeriod.all),
            const Divider(height: 20),
            _option(context, LucideIcons.calendarClock, 'Custom range…',
                _AnalyticsPeriod.custom),
          ],
        ),
      ),
    );
  }

  Widget _option(
    BuildContext context,
    IconData icon,
    String label,
    _AnalyticsPeriod value,
  ) {
    final isSelected = current == value;
    return Semantics(
      selected: isSelected,
      child: InkWell(
        borderRadius: AppRadius.field,
        onTap: () => Navigator.of(context).pop(value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          child: Row(
            children: [
              CircleIcon(icon, size: 36, filled: isSelected),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
              if (isSelected)
                const Icon(LucideIcons.check, size: 18, color: AppColors.ink),
            ],
          ),
        ),
      ),
    );
  }
}
