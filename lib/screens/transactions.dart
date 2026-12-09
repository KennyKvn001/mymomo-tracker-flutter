import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

import '../models/statement.dart';
import '../models/transaction.dart';
import '../services/label_store.dart';
import '../services/money_store.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/grouping.dart';
import '../widgets/ledger.dart';

const _accounts = ['MoMo', 'MoKash'];

/// Every MoMo and MoKash message, searchable and filterable by date.
class Transactions extends StatefulWidget {
  const Transactions({super.key, required this.store, required this.labels});

  final MoneyStore store;
  final LabelStore labels;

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

  /// Each account's filter, by tab index, so one never filters the other:
  /// true for money in, false for money out, null for all.
  final _flows = List<bool?>.filled(_accounts.length, null);

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  /// Tapping the selected filter again, or All (null), shows all.
  void _toggleFlow(bool? flow) {
    final account = _tabController.index;
    setState(() => _flows[account] = _flows[account] == flow ? null : flow);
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

  void _clearFilters(int account) {
    setState(() {
      _searchController.clear();
      _selectedDateRange = null;
      _flows[account] = null;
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
          listenable: Listenable.merge([widget.store, widget.labels]),
          builder: (context, _) {
            final store = widget.store;
            final all = store.transactions;
            final searched = _filtered(all);
            // Per account, by tab index: its transactions that pass its tile.
            final shown = [
              for (final (i, flow) in _flows.indexed)
                [
                  for (final t in searched)
                    if (t.isMokash == (i == 1) &&
                        (flow == null || t.isIncoming == flow))
                      t,
                ],
            ];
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
                          subtitle: '${all.length} total · '
                              '${shown.fold(0, (sum, s) => sum + s.length)} shown',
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
                                counts: [for (final s in shown) s.length],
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
                          _FlowFilters(
                            selected: _flows[_tabController.index],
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
                          _list(store, shown[i], account: i),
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
    List<Transaction> items, {
    required int account,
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
      if (items.isEmpty) {
        body = _EmptyState(
          account: _accounts[account],
          hasFilters: _searchController.text.isNotEmpty ||
              _selectedDateRange != null ||
              _flows[account] != null,
          onClear: () => _clearFilters(account),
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
                labelOf: widget.labels.labelOf,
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
      builder: (_) => _DetailSheet(transaction: tx, labels: widget.labels),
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

/// All, money in or money out, as one row of buttons like the Home money
/// moves.
class _FlowFilters extends StatelessWidget {
  const _FlowFilters({required this.selected, required this.onSelect});

  /// True for money in, false for money out, null for all.
  final bool? selected;
  final ValueChanged<bool?> onSelect;

  @override
  Widget build(BuildContext context) {
    const filters = [
      (incoming: null, icon: LucideIcons.layers, label: 'All'),
      (incoming: true, icon: LucideIcons.arrowDownLeft, label: 'Money in'),
      (incoming: false, icon: LucideIcons.arrowUpRight, label: 'Money out'),
    ];
    return ActionRow(
      selected: filters.indexWhere((f) => f.incoming == selected),
      actions: [
        for (final f in filters)
          (icon: f.icon, label: f.label, onTap: () => onSelect(f.incoming)),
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
  const _DetailSheet({required this.transaction, required this.labels});

  final Transaction transaction;
  final LabelStore labels;

  @override
  Widget build(BuildContext context) {
    final tx = transaction;
    final account = tx.isMokash ? 'MoKash' : 'MoMo';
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    '$account · ${kindOf(tx)}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.inkSoft,
                    ),
                  ),
                ),
                // Labels say where money went, so only money spent from MoMo.
                if (!tx.isIncoming && !tx.isMokash)
                  Flexible(
                    child: ListenableBuilder(
                      listenable: labels,
                      builder: (context, _) {
                        final label = labels.labelOf(tx);
                        return ChipButton(
                          label: label ?? 'Add label',
                          icon: LucideIcons.tag,
                          trailingIcon: label == null
                              ? LucideIcons.plus
                              : LucideIcons.pencil,
                          active: label != null,
                          onTap: () => _pickLabel(context, label),
                        );
                      },
                    ),
                  ),
              ],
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

  Future<void> _pickLabel(BuildContext context, String? current) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => _LabelPicker(choices: labels.choices, current: current),
    );
    // Null is a dismissed sheet; an empty name takes the label off.
    if (picked != null) await labels.setLabel(transaction, picked);
  }
}

/// Where money out went: a preset or earlier label, or a new one typed in.
/// Pops the name picked, or '' to take the label off.
class _LabelPicker extends StatefulWidget {
  const _LabelPicker({required this.choices, required this.current});

  final List<String> choices;
  final String? current;

  @override
  State<_LabelPicker> createState() => _LabelPickerState();
}

class _LabelPickerState extends State<_LabelPicker> {
  final _newLabel = TextEditingController();

  @override
  void dispose() {
    _newLabel.dispose();
    super.dispose();
  }

  void _pick(String label) => Navigator.pop(context, label);

  @override
  Widget build(BuildContext context) {
    final current = widget.current;
    return SafeArea(
      top: false,
      child: Padding(
        // Keeps the new-label field above the keyboard.
        padding: EdgeInsets.fromLTRB(
          24,
          0,
          24,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Where did this money go?',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final label in widget.choices)
                  ChipButton(
                    label: label,
                    active: label == current,
                    onTap: () => _pick(label),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _newLabel,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(hintText: 'New label'),
              onSubmitted: (text) {
                if (text.trim().isNotEmpty) _pick(text.trim());
              },
            ),
            if (current != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => _pick(''),
                child: const Text('Remove label'),
              ),
            ],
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
