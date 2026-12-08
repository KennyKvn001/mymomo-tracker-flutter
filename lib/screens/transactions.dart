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

  bool get _isMokash => _tabController.index == 1;

  void _onTabChanged() {
    if (mounted) setState(() {});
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
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: widget.store,
          builder: (context, _) {
            final store = widget.store;
            final all = store.transactions;
            final shown = _filtered(all);
            final range = _selectedDateRange;
            return RefreshIndicator(
              onRefresh: store.load,
              color: AppColors.ink,
              backgroundColor: AppColors.surface,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                    child: ScreenTitle(
                      title: 'Transactions',
                      subtitle: '${all.length} total · ${shown.length} shown',
                      onBack: () => Navigator.pop(context),
                      trailing: [
                        RoundIconButton(
                          icon: LucideIcons.calendarDays,
                          label: 'Filter by date',
                          highlighted: range != null,
                          onTap: _selectDateRange,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _AccountTabs(
                    controller: _tabController,
                    counts: [
                      shown.where((t) => !t.isMokash).length,
                      shown.where((t) => t.isMokash).length,
                    ],
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _SearchField(
                      controller: _searchController,
                      onChanged: () => setState(() {}),
                    ),
                  ),
                  if (range != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: ChipButton(
                          label: '${DateFormat('MMM d').format(range.start)} — '
                              '${DateFormat('MMM d, y').format(range.end)}',
                          icon: LucideIcons.calendar,
                          trailingIcon: LucideIcons.x,
                          active: true,
                          onTap: () =>
                              setState(() => _selectedDateRange = null),
                        ),
                      ),
                    ),
                  if (store.snapshot != null) ...[
                    const SizedBox(height: 14),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _Summary(
                        transactions:
                            shown.where((t) => t.isMokash == _isMokash),
                        isMokash: _isMokash,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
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
          hasFilters:
              _searchController.text.isNotEmpty || _selectedDateRange != null,
          onClear: _clearFilters,
        );
      } else {
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            for (final group in groupByDay(items))
              DayGroup(
                day: group.$1,
                transactions: group.$2,
                onTap: _openDetail,
              ),
          ],
        );
      }
    }
    // Scrollable so pull-to-refresh also works on the empty and error states.
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [body],
    );
  }

  void _openDetail(Transaction tx) {
    showModalBottomSheet<void>(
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
    return TabBar(
      controller: controller,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      labelPadding: const EdgeInsets.symmetric(horizontal: 8),
      dividerColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      overlayColor: WidgetStateProperty.all(Colors.transparent),
      indicatorSize: TabBarIndicatorSize.label,
      indicator: const UnderlineTabIndicator(
        borderSide: BorderSide(color: AppColors.ink, width: 2.5),
        borderRadius: AppRadius.pill,
      ),
      labelColor: AppColors.ink,
      unselectedLabelColor: AppColors.inkFaint,
      labelStyle: const TextStyle(
        fontFamily: AppFonts.body,
        fontSize: 17,
        fontWeight: FontWeight.w800,
      ),
      unselectedLabelStyle: const TextStyle(
        fontFamily: AppFonts.body,
        fontSize: 17,
        fontWeight: FontWeight.w800,
      ),
      tabs: [
        for (var i = 0; i < _accounts.length; i++)
          Tab(
            height: 40,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_accounts[i]),
                const SizedBox(width: 6),
                Text(
                  '${counts[i]}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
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

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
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
  const _Summary({required this.transactions, required this.isMokash});

  final Iterable<Transaction> transactions;
  final bool isMokash;

  @override
  Widget build(BuildContext context) {
    var income = 0.0;
    var expenses = 0.0;
    var payments = 0.0;
    for (final t in transactions) {
      if (t.isIncoming) {
        income += t.amount;
      } else if (t.isPayment) {
        payments += t.amount;
      } else {
        expenses += t.amount;
      }
    }
    final tiles = [
      StatTile(
        label: isMokash ? 'Deposits' : 'Income',
        value: formatAmount(income),
        valueColor: AppColors.income,
      ),
      StatTile(
        label: isMokash ? 'Withdrawals' : 'Expenses',
        value: formatAmount(expenses),
      ),
      // MoKash never makes merchant payments.
      if (!isMokash) StatTile(label: 'Payments', value: formatAmount(payments)),
    ];
    return Row(
      children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(child: tiles[i]),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NoticeCard(
          title: "Couldn't load transactions",
          message: blocked
              ? 'SMS access is turned off for this app.'
              : 'The MoMo messages could not be read.',
        ),
        const SizedBox(height: 14),
        PrimaryButton(
          label: blocked ? 'Open settings' : 'Try again',
          onPressed: onRetry,
        ),
      ],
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NoticeCard(
          title: hasFilters ? 'Nothing matches' : 'No $account activity yet',
          message: hasFilters
              ? 'Try clearing the search or date range.'
              : 'New transactions from this account will appear here.',
        ),
        if (hasFilters) ...[
          const SizedBox(height: 14),
          PrimaryButton(label: 'Clear filters', onPressed: onClear),
        ],
      ],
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
