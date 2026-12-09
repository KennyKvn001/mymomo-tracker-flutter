import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

import '../models/spending_summary.dart';
import '../models/statement.dart';
import '../models/transaction.dart';
import '../services/budget_store.dart';
import '../services/money_store.dart';
import '../services/notice_store.dart';
import '../services/payment_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/grouping.dart';
import '../widgets/ledger.dart';
import 'mokash_sheet.dart';
import 'report_view.dart';
import 'send_money_sheet.dart';

const _recentLimit = 5;

/// Wallet home as joined bricks: header, swipeable MoMo/MoKash balance,
/// this month's flow and recent activity.
class HomeView extends StatefulWidget {
  const HomeView({
    super.key,
    required this.store,
    required this.budget,
    required this.notices,
    required this.onOpenTransactions,
    this.payments,
  });

  final MoneyStore store;
  final BudgetStore budget;
  final NoticeStore notices;

  /// Defaults to the real dialler; tests pass a fake.
  final PaymentService? payments;
  final VoidCallback onOpenTransactions;

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  final _accounts = PageController();
  bool _isMokash = false;

  // Starts hidden so the balance is not on show when the app opens in public.
  bool _hidden = true;

  @override
  void dispose() {
    _accounts.dispose();
    super.dispose();
  }

  late final PaymentService _payments = widget.payments ?? PaymentService();

  void _toggleHidden() => setState(() => _hidden = !_hidden);

  /// Opens an MTN menu; [hint] says what to pick there.
  Future<void> _openMenu(String menuCode, String hint) async {
    final messenger = ScaffoldMessenger.of(context);
    final dialled = await _payments.openMenu(menuCode);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          dialled ? hint : 'Allow phone calls so the app can dial MoMo.',
        ),
      ),
    );
  }

  /// Shows what is unread. Money received and used-up limits count as read
  /// once shown; a wrap stays until it is opened.
  void _openNotifications(Notices unread) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      builder: (sheetContext) => _NotificationsSheet(
        unread: unread,
        hidden: _hidden,
        onOpenWrap: (period) {
          Navigator.pop(sheetContext);
          openWrap(
            context,
            store: widget.store,
            notices: widget.notices,
            period: period,
          );
        },
      ),
    );
    widget.notices.markLimitsRead(unread.limitsPassed, DateTime.now());
    if (unread.received.isNotEmpty) {
      widget.notices.markReceivedRead(
        unread.received
            .map((t) => t.date)
            .reduce((a, b) => a.isAfter(b) ? a : b),
      );
    }
  }

  void _onAccountChanged(int page) {
    HapticFeedback.selectionClick();
    setState(() => _isMokash = page == 1);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable:
          Listenable.merge([widget.store, widget.budget, widget.notices]),
      builder: (context, _) {
        final store = widget.store;
        final snapshot = store.snapshot;
        final momo = snapshot?.momo ?? const <Transaction>[];
        final mokash = snapshot?.mokash ?? const <Transaction>[];
        final now = DateTime.now();
        final unread = widget.notices.unread(
          store.transactions,
          now,
          warnings: widget.budget.warningsFor(
            SpendingSummary.forMonth(store.transactions, now),
          ),
        );
        final unreadCount = unread.received.length +
            unread.wraps.length +
            unread.limitsPassed.length;
        // Header and balances stay put; only the flow and recent list scroll.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                12,
                MediaQuery.paddingOf(context).top + 8,
                12,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ScreenTitle(
                    title: 'My wallet',
                    subtitle: _greeting(DateTime.now()),
                    trailing: [
                      Badge.count(
                        count: unreadCount,
                        isLabelVisible: unreadCount > 0,
                        backgroundColor: AppColors.fill,
                        textColor: AppColors.onFill,
                        child: RoundIconButton(
                          icon: LucideIcons.bell,
                          label: unreadCount > 0
                              ? 'Notifications, $unreadCount unread'
                              : 'Notifications',
                          onTap: () => _openNotifications(unread),
                        ),
                      ),
                    ],
                  ),
                  const BrickJoint.below(),
                  LedgerCard(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Stack(
                      children: [
                        SizedBox(
                          height: MediaQuery.textScalerOf(context)
                              .scale(_balanceHeight),
                          child: PageView(
                            controller: _accounts,
                            onPageChanged: _onAccountChanged,
                            children: [
                              _AccountBalance(
                                account: 'MoMo',
                                balance: snapshot?.momoBalance,
                                lastActivity: momo.firstOrNull?.date,
                                hidden: _hidden,
                              ),
                              _AccountBalance(
                                account: 'MoKash',
                                balance: snapshot?.mokashBalance,
                                lastActivity: mokash.firstOrNull?.date,
                                hidden: _hidden,
                              ),
                            ],
                          ),
                        ),
                        // Stays put while the accounts swipe under it.
                        Positioned(
                          top: 0,
                          right: 20,
                          child: Row(
                            children: [
                              _PageDots(
                                selected: _isMokash ? 1 : 0,
                                count: 2,
                              ),
                              const SizedBox(width: 12),
                              RoundIconButton(
                                icon: _hidden
                                    ? LucideIcons.eyeOff
                                    : LucideIcons.eye,
                                label:
                                    _hidden ? 'Show amounts' : 'Hide amounts',
                                onTap: _toggleHidden,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: kBrickGap),
                  // Fades to the other account's moves on a swipe.
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: ActionRow(
                      key: ValueKey(_isMokash),
                      actions: _isMokash
                          ? [
                              (
                                icon: LucideIcons.wallet,
                                label: 'To MoMo',
                                onTap: () => showMokashSheet(
                                      context,
                                      toMokash: false,
                                      payments: _payments,
                                    ),
                              ),
                              (
                                icon: LucideIcons.ellipsis,
                                label: 'MoKash options',
                                onTap: () => _openMenu(
                                      kMokashMenuUssd,
                                      'Savings, loans and more are in the '
                                      'MoKash menu.',
                                    ),
                              ),
                            ]
                          : [
                              (
                                icon: LucideIcons.zap,
                                label: 'eKash',
                                onTap: () => showSendMoneySheet(
                                      context,
                                      ekash: true,
                                      payments: _payments,
                                    ),
                              ),
                              (
                                icon: LucideIcons.piggyBank,
                                label: 'To MoKash',
                                onTap: () => showMokashSheet(
                                      context,
                                      toMokash: true,
                                      payments: _payments,
                                    ),
                              ),
                              (
                                icon: LucideIcons.banknote,
                                label: 'Withdraw',
                                onTap: () => _openMenu(
                                      kWithdrawMenuUssd,
                                      'Approve the cash withdrawal with your '
                                      'agent here.',
                                    ),
                              ),
                              (
                                icon: LucideIcons.shoppingCart,
                                label: 'Buy',
                                onTap: () => _openMenu(
                                      kBuyMenuUssd,
                                      'Pick airtime, bundles or electricity.',
                                    ),
                              ),
                            ],
                    ),
                  ),
                  const SizedBox(height: kBrickGap),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: store.load,
                color: AppColors.ink,
                backgroundColor: AppColors.surface,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 120),
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [_buildBody(store, _isMokash ? mokash : momo)],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildBody(MoneyStore store, List<Transaction> account) {
    if (store.snapshot == null) {
      return store.hasError
          ? _AccessCard(
              blocked: store.smsBlocked,
              onAllow: store.requestAccess,
            )
          : const _LoadingList();
    }

    final now = DateTime.now();
    final flow = _monthFlow(account, now);
    final groups = groupByDay(account.take(_recentLimit));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (store.hasError) ...[
          const LedgerCard(
            child:
                EmptyNote('Could not refresh. Showing the last messages read.'),
          ),
          const SizedBox(height: kBrickGap),
        ],
        LedgerCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${monthNameLabel(now)} so far',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 16),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _Figure(
                        label: 'Money in',
                        value: _hidden
                            ? kHiddenAmount
                            : signedAmount(flow.incoming, isIncoming: true),
                        color: AppColors.income,
                      ),
                    ),
                    const VerticalDivider(width: 32),
                    Expanded(
                      child: _Figure(
                        label: 'Money out',
                        value: _hidden
                            ? kHiddenAmount
                            : signedAmount(flow.outgoing, isIncoming: false),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const BrickJoint.belowPair(),
        LedgerCard(
          padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionTitle(
                'Recent',
                trailing: TextButton(
                  onPressed: widget.onOpenTransactions,
                  child: const Text('See all'),
                ),
              ),
              if (account.isEmpty)
                EmptyNote(
                  'No ${_isMokash ? 'MoKash' : 'MoMo'} messages found yet.',
                ),
              for (final (day, transactions) in groups) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 10, right: 12),
                  child: Text(
                    dayLabel(day).toUpperCase(),
                    style: kCapsLabel.copyWith(
                      fontSize: 11,
                      color: AppColors.inkSoft,
                    ),
                  ),
                ),
                for (var i = 0; i < transactions.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: TransactionRow(
                      transaction: transactions[i],
                      hidden: _hidden,
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

({double incoming, double outgoing}) _monthFlow(
  List<Transaction> transactions,
  DateTime now,
) {
  final start = monthStart(now);
  var incoming = 0.0;
  var outgoing = 0.0;
  for (final t in transactions.where((t) => !t.date.isBefore(start))) {
    if (t.isIncoming) {
      incoming += t.amount;
    } else {
      outgoing += t.amount;
    }
  }
  return (incoming: incoming, outgoing: outgoing);
}

String _greeting(DateTime now) {
  if (now.hour < 12) return 'Good morning';
  if (now.hour < 17) return 'Good afternoon';
  return 'Good evening';
}

/// Title, amount and caption at text scale 1; scaled with the text.
const _balanceHeight = 128.0;

/// One account's balance; the page view swipes between accounts.
class _AccountBalance extends StatelessWidget {
  const _AccountBalance({
    required this.account,
    required this.balance,
    required this.lastActivity,
    required this.hidden,
  });

  final String account;
  final double? balance;
  final DateTime? lastActivity;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final value = balance;
    final lastSeen = lastActivity;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            account,
            maxLines: 1,
            style: const TextStyle(
              fontSize: 36,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
              letterSpacing: -0.4,
              height: 1.15,
            ),
          ),
          BigAmount(
            value == null
                ? '---'
                : (hidden ? kHiddenAmount : formatAmount(value)),
            size: 54,
          ),
          const SizedBox(height: 2),
          Text(
            lastSeen == null ? ' ' : 'Last message ${timeAgo(lastSeen)}',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.inkSoft,
            ),
          ),
        ],
      ),
    );
  }
}

/// A label over an amount, e.g. Money in inside the month's flow brick.
class _Figure extends StatelessWidget {
  const _Figure({
    required this.label,
    required this.value,
    this.color = AppColors.ink,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: AppColors.inkSoft,
          ),
        ),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              color: color,
              fontFeatures: kTabularFigures,
            ),
          ),
        ),
      ],
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({required this.selected, required this.count});

  final int selected;
  final int count;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == selected ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: i == selected ? AppColors.ink : AppColors.inkFaint,
                borderRadius: AppRadius.pill,
              ),
            ),
        ],
      ),
    );
  }
}

/// Unread notices: limits used up and money received since the bell was
/// last opened, and wraps not opened yet. Read ones are not shown.
class _NotificationsSheet extends StatelessWidget {
  const _NotificationsSheet({
    required this.unread,
    required this.hidden,
    required this.onOpenWrap,
  });

  final Notices unread;
  final bool hidden;
  final ValueChanged<WrapPeriod> onOpenWrap;

  @override
  Widget build(BuildContext context) {
    final groups = [
      if (unread.limitsPassed.isNotEmpty)
        _NoticeGroup(
          label: 'Budget',
          children: [
            for (final w in unread.limitsPassed) _LimitPassedRow(w),
          ],
        ),
      if (unread.wraps.isNotEmpty)
        _NoticeGroup(
          label: 'Wraps',
          children: [
            for (final wrap in unread.wraps)
              _WrapReadyRow(
                wrap: wrap,
                onTap: () => onOpenWrap(wrap.period),
              ),
          ],
        ),
      if (unread.received.isNotEmpty)
        _NoticeGroup(
          label: 'Money received',
          children: [
            for (final t in unread.received)
              _ReceivedRow(transaction: t, hidden: hidden),
          ],
        ),
    ];
    return SafeArea(
      top: false,
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        children: [
          const Text(
            'Notifications',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 14),
          if (groups.isEmpty) const _CaughtUp(),
          for (var i = 0; i < groups.length; i++) ...[
            if (i > 0) const SizedBox(height: kBrickGap),
            groups[i],
          ],
        ],
      ),
    );
  }
}

/// A brick with a caps label over rows split by dividers.
class _NoticeGroup extends StatelessWidget {
  const _NoticeGroup({required this.label, required this.children});

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LedgerCard(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label.toUpperCase(),
            style: kCapsLabel.copyWith(fontSize: 11, color: AppColors.inkSoft),
          ),
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _LimitPassedRow extends StatelessWidget {
  const _LimitPassedRow(this.warning);

  final BudgetWarning warning;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          const Icon(
            LucideIcons.triangleAlert,
            size: 22,
            color: AppColors.danger,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${warning.name} is used up',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${(warning.usedShare * 100).floor()}% used this month',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.inkSoft,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Who sent money, which account it went to, when, and how much.
class _ReceivedRow extends StatelessWidget {
  const _ReceivedRow({required this.transaction, required this.hidden});

  final Transaction transaction;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          const CircleIcon(LucideIcons.arrowDownLeft),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  counterpartyOf(t),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Into ${t.isMokash ? 'MoKash' : 'MoMo'} · '
                  '${dayLabel(t.date)}, ${timeLabel(t.date)}',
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
            hidden ? '•••' : signedAmount(t.amount, isIncoming: true),
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: AppColors.income,
              fontFeatures: kTabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

class _WrapReadyRow extends StatelessWidget {
  const _WrapReadyRow({required this.wrap, required this.onTap});

  final UnreadWrap wrap;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final report = wrap.statement;
    final count = report.items.length;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            const CircleIcon(LucideIcons.fileText, filled: true),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${wrap.period == WrapPeriod.week ? 'Weekly' : 'Monthly'}'
                    ' wrap is ready',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${rangeLabel(report.start, report.lastDay)} · $count '
                    '${count == 1 ? 'transaction' : 'transactions'}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.inkSoft,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              LucideIcons.chevronRight,
              size: 20,
              color: AppColors.inkSoft,
            ),
          ],
        ),
      ),
    );
  }
}

class _CaughtUp extends StatelessWidget {
  const _CaughtUp();

  @override
  Widget build(BuildContext context) {
    return const LedgerCard(
      child: Row(
        children: [
          CircleIcon(LucideIcons.bellOff, size: 40, filled: true),
          SizedBox(width: 14),
          Expanded(
            child: Text(
              "You're all caught up. Nothing new right now.",
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccessCard extends StatelessWidget {
  const _AccessCard({required this.blocked, required this.onAllow});

  final bool blocked;
  final VoidCallback onAllow;

  @override
  Widget build(BuildContext context) {
    return LedgerCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CircleIcon(LucideIcons.messageSquareText,
              size: 46, filled: true),
          const SizedBox(height: 14),
          const Text(
            'Let the app read your MoMo SMS',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            blocked
                ? 'SMS access is turned off for this app. Turn it on in '
                    'Settings > Permissions > SMS, then come back.'
                : 'Balances and spending come from the M-Money messages on '
                    'this phone. They are read here and never sent anywhere.',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.inkSoft,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
          PrimaryButton(
            label: blocked ? 'Open settings' : 'Allow access',
            onPressed: onAllow,
          ),
        ],
      ),
    );
  }
}

class _LoadingList extends StatelessWidget {
  const _LoadingList();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final (i, height) in const [84.0, 180.0, 120.0].indexed) ...[
          if (i > 0) const SizedBox(height: kBrickGap),
          SizedBox(
            height: height,
            child: const LedgerCard(child: SizedBox.expand()),
          ),
        ],
      ],
    );
  }
}
