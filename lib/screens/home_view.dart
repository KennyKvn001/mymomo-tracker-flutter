import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

import '../models/transaction.dart';
import '../services/money_store.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/grouping.dart';
import '../widgets/ledger.dart';
import 'transactions.dart';

const _recentLimit = 20;

/// Calm ledger: one big balance, a MoMo/MoKash text switch, this month's
/// flow in two tiles and recent activity grouped by day.
class HomeView extends StatefulWidget {
  const HomeView({
    super.key,
    required this.store,
    required this.onOpenInsights,
  });

  final MoneyStore store;
  final VoidCallback onOpenInsights;

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  bool _isMokash = false;

  // Starts hidden so the balance is not on show when the app opens in public.
  bool _hidden = true;

  void _openTransactions() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => Transactions(store: widget.store)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final snapshot = store.snapshot;
        final account = snapshot == null
            ? const <Transaction>[]
            : (_isMokash ? snapshot.mokash : snapshot.momo);
        final balance =
            _isMokash ? snapshot?.mokashBalance : snapshot?.momoBalance;
        return RefreshIndicator(
          onRefresh: store.load,
          color: AppColors.ink,
          backgroundColor: AppColors.surface,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              20,
              MediaQuery.paddingOf(context).top + 16,
              20,
              120,
            ),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              ScreenTitle(
                title: 'My money',
                subtitle: _greeting(DateTime.now()),
                trailing: [
                  RoundIconButton(
                    icon: _hidden ? LucideIcons.eyeOff : LucideIcons.eye,
                    label: _hidden ? 'Show amounts' : 'Hide amounts',
                    onTap: () => setState(() => _hidden = !_hidden),
                  ),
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
              const SizedBox(height: 18),
              _Balance(
                label: _isMokash ? 'MoKash balance' : 'MoMo balance',
                balance: balance,
                hidden: _hidden,
                lastActivity: account.isEmpty ? null : account.first.date,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChipButton(
                    label: 'Transactions',
                    icon: LucideIcons.arrowRightLeft,
                    onTap: _openTransactions,
                  ),
                  ChipButton(
                    label: 'Insights',
                    icon: LucideIcons.chartColumn,
                    onTap: widget.onOpenInsights,
                  ),
                ],
              ),
              const SizedBox(height: 24),
              _buildBody(store, account),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBody(MoneyStore store, List<Transaction> account) {
    if (store.snapshot == null) {
      if (store.hasError) {
        return _AccessCard(
          blocked: store.smsBlocked,
          onAllow: store.requestAccess,
        );
      }
      return const _LoadingList();
    }

    final now = DateTime.now();
    final flow = _monthFlow(account, now);
    final soFar = '${shortMonthLabel(now)} so far';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (store.hasError) ...[
          const LedgerCard(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child:
                EmptyNote('Could not refresh. Showing the last messages read.'),
          ),
          const SizedBox(height: 14),
        ],
        Row(
          children: [
            Expanded(
              child: StatTile(
                label: 'Money in',
                value: _hidden
                    ? kHiddenAmount
                    : signedAmount(flow.incoming, isIncoming: true),
                valueColor: AppColors.income,
                caption: soFar,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: StatTile(
                label: 'Money out',
                value: _hidden
                    ? kHiddenAmount
                    : signedAmount(flow.outgoing, isIncoming: false),
                caption: soFar,
              ),
            ),
          ],
        ),
        const SizedBox(height: 28),
        SectionTitle(
          'Recent',
          trailing: TextButton(
            onPressed: _openTransactions,
            child: const Text('See all'),
          ),
        ),
        const SizedBox(height: 8),
        if (account.isEmpty)
          EmptyNote('No ${_isMokash ? 'MoKash' : 'MoMo'} messages found yet.')
        else
          for (final group in groupByDay(account.take(_recentLimit)))
            DayGroup(day: group.$1, transactions: group.$2, hidden: _hidden),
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

class _Balance extends StatelessWidget {
  const _Balance({
    required this.label,
    required this.balance,
    required this.hidden,
    required this.lastActivity,
  });

  final String label;
  final double? balance;
  final bool hidden;
  final DateTime? lastActivity;

  @override
  Widget build(BuildContext context) {
    final value = balance;
    final lastSeen = lastActivity;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.inkSoft,
          ),
        ),
        const SizedBox(height: 2),
        BigAmount(
          value == null
              ? '---'
              : (hidden ? kHiddenAmount : formatAmount(value)),
          size: 46,
        ),
        const SizedBox(height: 2),
        Text(
          lastSeen == null ? ' ' : 'Last message ${timeAgo(lastSeen)}',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.inkFaint,
          ),
        ),
      ],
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
        for (final height in const [84.0, 180.0, 120.0])
          Container(
            height: height,
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: AppColors.surface.withValues(alpha: 0.6),
              borderRadius: AppRadius.card,
              border: Border.all(color: AppColors.line),
            ),
          ),
      ],
    );
  }
}
