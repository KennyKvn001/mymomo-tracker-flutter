import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

import '../models/transaction.dart';
import '../services/money_store.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/grouping.dart';
import '../widgets/ledger.dart';

const _accounts = ['MoMo', 'MoKash'];

/// The three summary tiles, which double as list filters.
enum _Flow {
  income,
  expense,
  payment;

  static _Flow of(Transaction t) =>
      t.isIncoming ? income : (t.isPayment ? payment : expense);
}

/// Every MoMo and MoKash message, searchable and filterable by date.
class Transactions extends StatefulWidget {
  const Transactions({super.key, required this.store});

  final MoneyStore store;

  @override
  State<Transactions> createState() => _TransactionsState();
}

class _TransactionsState extends State<Transactions>
    with SingleTickerProviderStateMixin {
  final _searchController = TextEditingController();
  late final TabController _tabController =
      TabController(length: _accounts.length, vsync: this)
        ..addListener(_onTabChanged);
  DateTimeRange? _selectedDateRange;
  _Flow? _flow;

  bool get _isMokash => _tabController.index == 1;

  void _onTabChanged() {
    if (!mounted) return;
    setState(() {
      // MoKash has no Payments tile to switch the filter back off.
      if (_isMokash && _flow == _Flow.payment) _flow = null;
    });
  }

  /// Tapping the selected tile again, or the All tile (null), shows all.
  void _toggleFlow(_Flow? flow) {
    setState(() => _flow = _flow == flow ? null : flow);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  List<Transaction> _filtered(List<Transaction> all) {
    final query = _searchController.text.toLowerCase();
    final range = _selectedDateRange;
    return all.where((t) {
      final matchesSearch = query.isEmpty ||
          t.description.toLowerCase().contains(query) ||
          (t.reference?.toLowerCase().contains(query) ?? false);
      final matchesDate = range == null ||
          (t.date.isAfter(range.start) &&
              t.date.isBefore(range.end.add(const Duration(days: 1))));
      return matchesSearch && matchesDate;
    }).toList();
  }

  Future<void> _selectDateRange() async {
    HapticFeedback.selectionClick();
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now,
      initialDateRange: _selectedDateRange ??
          DateTimeRange(
              start: now.subtract(const Duration(days: 30)), end: now),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDateRange = picked);
    }
  }

  void _clearFilters() {
    setState(() {
      _searchController.clear();
      _selectedDateRange = null;
      _flow = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // The shell paints the grain backdrop behind every tab.
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: widget.store,
          builder: (context, _) {
            final store = widget.store;
            final all = store.transactions;
            final searched = _filtered(all);
            final flow = _flow;
            final shown = flow == null
                ? searched
                : searched.where((t) => _Flow.of(t) == flow).toList();
            final range = _selectedDateRange;
            return RefreshIndicator(
              onRefresh: store.load,
              color: AppColors.ink,
              backgroundColor: AppColors.surface,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ScreenTitle(
                          title: 'Transactions',
                          subtitle:
                              '${all.length} total · ${shown.length} shown',
                          trailing: [
                            RoundIconButton(
                              icon: LucideIcons.calendarDays,
                              label: 'Filter by date',
                              highlighted: range != null,
                              onTap: _selectDateRange,
                            ),
                          ],
                        ),
                        const BrickJoint.below(),
                        LedgerCard(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _AccountTabs(
                                controller: _tabController,
                                counts: [
                                  shown.where((t) => !t.isMokash).length,
                                  shown.where((t) => t.isMokash).length,
                                ],
                              ),
                              const SizedBox(height: 12),
                              _SearchField(
                                controller: _searchController,
                                onChanged: () => setState(() {}),
                              ),
                              if (range != null) ...[
                                const SizedBox(height: 10),
                                ChipButton(
                                  label:
                                      '${DateFormat('MMM d').format(range.start)} — '
                                      '${DateFormat('MMM d, y').format(range.end)}',
                                  icon: LucideIcons.calendar,
                                  trailingIcon: LucideIcons.x,
                                  active: true,
                                  onTap: () =>
                                      setState(() => _selectedDateRange = null),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (store.snapshot != null) ...[
                          const SizedBox(height: kBrickGap),
                          // Totals ignore the flow filter, so every tile keeps
                          // its amount while one of them filters the list.
                          _Summary(
                            transactions:
                                searched.where((t) => t.isMokash == _isMokash),
                            isMokash: _isMokash,
                            selected: flow,
                            onSelect: _toggleFlow,
                          ),
                        ],
                        const SizedBox(height: kBrickGap),
                      ],
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        for (var i = 0; i < _accounts.length; i++)
                          _list(store, shown, isMokash: i == 1),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// One account's scrolling list of days; the filters above stay put.
  Widget _list(
    MoneyStore store,
    List<Transaction> shown, {
    required bool isMokash,
  }) {
    final Widget body;
    if (store.snapshot == null) {
      body = store.hasError
          ? _ErrorState(
              blocked: store.smsBlocked,
              onRetry: store.requestAccess,
            )
          : const Padding(
              padding: EdgeInsets.only(top: 60),
              child: Center(child: CircularProgressIndicator()),
            );
    } else {
      final items = shown.where((t) => t.isMokash == isMokash).toList();
      if (items.isEmpty) {
        body = _EmptyState(
          account: _accounts[isMokash ? 1 : 0],
          hasFilters: _searchController.text.isNotEmpty ||
              _selectedDateRange != null ||
              _flow != null,
          onClear: _clearFilters,
        );
      } else {
        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 120),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            for (final (i, group) in groupByDay(items).indexed) ...[
              if (i > 0) const SizedBox(height: kBrickGap),
              DayGroup(
                day: group.$1,
                transactions: group.$2,
                onTap: _openDetail,
              ),
            ],
          ],
        );
      }
    }
    // Scrollable so pull-to-refresh also works on the empty and error states.
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 120),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [body],
    );
  }

  void _openDetail(Transaction tx) {
    showModalBottomSheet<void>(
      useRootNavigator: true,
      context: context,
      isScrollControlled: true,
      builder: (_) => _DetailSheet(transaction: tx),
    );
  }
}

class _AccountTabs extends StatelessWidget {
  const _AccountTabs({required this.controller, required this.counts});

  final TabController controller;
  final List<int> counts;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: kSegmentTrack,
      child: TabBar(
        controller: controller,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        padding: EdgeInsets.zero,
        labelPadding: const EdgeInsets.symmetric(horizontal: 16),
        dividerHeight: 0,
        splashFactory: NoSplash.splashFactory,
        overlayColor: WidgetStateProperty.all(Colors.transparent),
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: const BoxDecoration(
          color: AppColors.accent,
          borderRadius: AppRadius.pill,
        ),
        labelColor: AppColors.paper,
        unselectedLabelColor: AppColors.inkSoft,
        labelStyle: kCapsLabel,
        unselectedLabelStyle: kCapsLabel,
        tabs: [
          for (var i = 0; i < _accounts.length; i++)
            Tab(
              height: 36,
              text: '${_accounts[i].toUpperCase()}  ${counts[i]}',
            ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: AppRadius.field,
        border: Border.all(color: AppColors.line),
      ),
      child: TextField(
        controller: controller,
        onChanged: (_) => onChanged(),
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.ink,
        ),
        decoration: InputDecoration(
          isDense: true,
          hintText: 'Search description or reference…',
          hintStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.inkFaint,
          ),
          prefixIcon: const Padding(
            padding: EdgeInsets.only(left: 14, right: 8),
            child: Icon(LucideIcons.search, size: 17, color: AppColors.inkSoft),
          ),
          prefixIconConstraints: const BoxConstraints(),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  icon: const Icon(LucideIcons.x, size: 16),
                  color: AppColors.inkSoft,
                  onPressed: () {
                    controller.clear();
                    onChanged();
                  },
                ),
          border: InputBorder.none,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.transactions,
    required this.isMokash,
    required this.selected,
    required this.onSelect,
  });

  final Iterable<Transaction> transactions;
  final bool isMokash;

  /// The active flow filter; null means All.
  final _Flow? selected;
  final ValueChanged<_Flow?> onSelect;

  @override
  Widget build(BuildContext context) {
    final totals = {for (final flow in _Flow.values) flow: 0.0};
    for (final t in transactions) {
      totals.update(_Flow.of(t), (sum) => sum + t.amount);
    }
    StatTile tile(_Flow flow, String label, {Color? valueColor}) => StatTile(
          label: label,
          value: formatAmount(totals[flow] ?? 0),
          valueColor: valueColor ?? AppColors.ink,
          selected: selected == flow,
          onTap: () => onSelect(flow),
        );
    final tiles = [
      StatTile(
        label: 'All',
        value: '${transactions.length}',
        selected: selected == null,
        onTap: () => onSelect(null),
      ),
      tile(_Flow.income, isMokash ? 'Deposits' : 'Income',
          valueColor: AppColors.income),
      tile(_Flow.expense, isMokash ? 'Withdrawals' : 'Expenses'),
      // MoKash never makes merchant payments.
      if (!isMokash) tile(_Flow.payment, 'Payments'),
    ];
    // Four amounts in one row would shrink unreadably, so MoMo gets a 2x2.
    final columns = tiles.length == 4 ? 2 : tiles.length;
    return Column(
      children: [
        for (var row = 0; row < tiles.length; row += columns) ...[
          if (row > 0) const SizedBox(height: kBrickGap),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = row; i < row + columns; i++) ...[
                  if (i > row) const BrickJoint.beside(),
                  Expanded(child: tiles[i]),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.blocked, required this.onRetry});

  final bool blocked;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return NoticeCard(
      title: "Couldn't load transactions",
      message: blocked
          ? 'SMS access is turned off for this app.'
          : 'The MoMo messages could not be read.',
      action: PrimaryButton(
        label: blocked ? 'Open settings' : 'Try again',
        onPressed: onRetry,
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.account,
    required this.hasFilters,
    required this.onClear,
  });

  final String account;
  final bool hasFilters;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return NoticeCard(
      title: hasFilters ? 'Nothing matches' : 'No $account activity yet',
      message: hasFilters
          ? 'Try clearing the search or date range.'
          : 'New transactions from this account will appear here.',
      action: hasFilters
          ? PrimaryButton(label: 'Clear filters', onPressed: onClear)
          : null,
    );
  }
}

class _DetailSheet extends StatelessWidget {
  const _DetailSheet({required this.transaction});

  final Transaction transaction;

  @override
  Widget build(BuildContext context) {
    final tx = transaction;
    final account = tx.isMokash ? 'MoKash' : 'MoMo';
    final kind =
        tx.isIncoming ? 'Incoming' : (tx.isPayment ? 'Payment' : 'Outgoing');
    final balance = tx.balance;
    final reference = tx.reference;
    final hasFee = tx.fee > 0;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$account · $kind',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.inkSoft,
              ),
            ),
            const SizedBox(height: 4),
            // With a fee, the headline is what actually left the wallet.
            BigAmount(
              signedAmount(tx.amount + tx.fee, isIncoming: tx.isIncoming),
              size: 34,
              color: tx.isIncoming ? AppColors.income : AppColors.ink,
            ),
            const SizedBox(height: 4),
            Text(
              DateFormat('EEEE, MMM d, y · HH:mm').format(tx.date),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.inkSoft,
              ),
            ),
            const SizedBox(height: 18),
            LedgerCard(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  _DetailRow(label: 'Description', value: tx.description),
                  if (hasFee) ...[
                    const Divider(height: 1),
                    _DetailRow(
                      label: 'Amount',
                      value: '${formatAmount(tx.amount)} RWF',
                    ),
                    const Divider(height: 1),
                    _DetailRow(
                      label: 'Fee',
                      value: '${formatAmount(tx.fee)} RWF',
                    ),
                  ],
                  if (balance != null) ...[
                    const Divider(height: 1),
                    _DetailRow(
                      label: '$account balance after',
                      value: '${formatAmount(balance)} RWF',
                    ),
                  ],
                  if (reference != null && reference.isNotEmpty) ...[
                    const Divider(height: 1),
                    _DetailRow(label: 'Reference', value: reference),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.inkSoft,
              ),
            ),
            const SizedBox(height: 3),
            SelectableText(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
