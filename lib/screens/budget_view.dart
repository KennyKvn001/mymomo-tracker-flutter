import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

import '../models/expense_category.dart';
import '../models/spending_summary.dart';
import '../services/budget_store.dart';
import '../services/money_store.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/ledger.dart';

/// This month's limit, what is left of it, and optional category limits.
class BudgetView extends StatelessWidget {
  const BudgetView({
    super.key,
    required this.store,
    required this.budget,
    this.showBackButton = false,
  });

  final MoneyStore store;
  final BudgetStore budget;

  /// For callers that push this view instead of showing it as a tab.
  final bool showBackButton;

  @override
  Widget build(BuildContext context) {
    final content = ListenableBuilder(
      listenable: Listenable.merge([store, budget]),
      builder: (context, _) {
        final now = DateTime.now();
        final summary = SpendingSummary.forMonth(store.transactions, now);
        return ListView(
          padding: EdgeInsets.fromLTRB(
            12,
            MediaQuery.paddingOf(context).top + 8,
            12,
            120,
          ),
          children: [
            ScreenTitle(
              title: 'Budget',
              subtitle: monthLabel(now),
              onBack: showBackButton ? () => Navigator.pop(context) : null,
            ),
            // The header joins whichever brick comes first below it.
            const BrickJoint.below(),
            if (store.snapshot == null && store.hasError) ...[
              const NoticeCard(
                title: 'No SMS access',
                message: 'Spending stays at zero until Home can read your '
                    'MoMo messages.',
              ),
              const SizedBox(height: kBrickGap),
            ],
            ..._monthly(context, summary, now),
            const LedgerCard(
              padding: EdgeInsets.fromLTRB(20, 14, 20, 14),
              child: SectionTitle(
                'Category limits',
                subtitle: 'Optional. Tap one to set it.',
              ),
            ),
            const BrickJoint.below(),
            _CategoryLimits(
              summary: summary,
              budget: budget,
              onEdit: (category) => _editLimit(
                context,
                title: '${category.label} limit',
                current: budget.limitFor(category),
                onSave: (limit) => budget.setCategoryLimit(category, limit),
              ),
            ),
          ],
        );
      },
    );
    return showBackButton ? BackdropPage(child: content) : content;
  }

  List<Widget> _monthly(
      BuildContext context, SpendingSummary summary, DateTime now) {
    if (!budget.isLoaded) return const [];
    final limit = budget.monthlyLimit;
    void edit() => _editLimit(
          context,
          title: 'Monthly budget',
          current: limit,
          onSave: budget.setMonthlyLimit,
        );

    if (limit == null) {
      return [_NoBudgetCard(onSet: edit), const SizedBox(height: kBrickGap)];
    }

    final status = BudgetStatus(limit: limit, spent: summary.total, today: now);
    return [
      _Health(status: status, onEdit: edit),
      const BrickJoint.below(),
      _Tip(text: _tip(status)),
      const SizedBox(height: kBrickGap),
    ];
  }
}

String _tip(BudgetStatus status) {
  final perDay = status.perDay;
  if (perDay == null) {
    final over = formatAmount(-status.remaining);
    return status.daysLeft > 1
        ? 'Over by $over RWF. Go easy for the next ${status.daysLeft} days.'
        : 'Over by $over RWF. A fresh month starts tomorrow.';
  }
  if (status.daysLeft == 1) {
    return 'Last day! ${formatAmount(status.remaining)} RWF left for today.';
  }
  return 'You can spend ${formatAmount(perDay)} RWF a day for the next '
      '${status.daysLeft} days.';
}

Color _usedColor(double usedShare) {
  if (usedShare >= 1) return AppColors.danger;
  if (usedShare >= kBudgetWarnShare) return AppColors.warning;
  return AppColors.income;
}

Future<void> _editLimit(
  BuildContext context, {
  required String title,
  required double? current,
  required Future<void> Function(double?) onSave,
}) {
  return showModalBottomSheet<void>(
    useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    builder: (_) =>
        _LimitEditor(title: title, current: current, onSave: onSave),
  );
}

class _NoBudgetCard extends StatelessWidget {
  const _NoBudgetCard({required this.onSet});

  final VoidCallback onSet;

  @override
  Widget build(BuildContext context) {
    return LedgerCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CircleIcon(LucideIcons.target, size: 46, filled: true),
          const SizedBox(height: 14),
          const Text(
            'No budget yet',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Set a monthly limit to see what is left and how much you can '
            'spend each day.',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.inkSoft,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
          PrimaryButton(label: 'Set budget', onPressed: onSet),
        ],
      ),
    );
  }
}

class _Health extends StatelessWidget {
  const _Health({required this.status, required this.onEdit});

  final BudgetStatus status;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final left = status.remainingRatio;
    final barColor = left > 0.5
        ? AppColors.income
        : (left > 0.2 ? AppColors.warning : AppColors.danger);
    return LedgerCard(
      padding: const EdgeInsets.fromLTRB(20, 18, 8, 6),
      child: _content(left, barColor),
    );
  }

  Widget _content(double left, Color barColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          status.isOver ? 'Over budget by' : 'Left to spend',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.inkSoft,
          ),
        ),
        const SizedBox(height: 2),
        BigAmount(
          formatAmount(status.remaining.abs()),
          color: status.isOver ? AppColors.danger : AppColors.ink,
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: ProgressLine(value: left, color: barColor, height: 22),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: Text(
                'Spent ${formatAmount(status.spent)} of '
                '${formatAmount(status.limit)}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.inkSoft,
                  fontFeatures: kTabularFigures,
                ),
              ),
            ),
            Semantics(
              label: 'Edit monthly budget',
              excludeSemantics: true,
              button: true,
              child: TextButton(onPressed: onEdit, child: const Text('Edit')),
            ),
          ],
        ),
      ],
    );
  }
}

class _Tip extends StatelessWidget {
  const _Tip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return LedgerCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 20, 16),
      child: Row(
        children: [
          const CircleIcon(LucideIcons.lightbulb, size: 40, filled: true),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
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

class _CategoryLimits extends StatelessWidget {
  const _CategoryLimits({
    required this.summary,
    required this.budget,
    required this.onEdit,
  });

  final SpendingSummary summary;
  final BudgetStore budget;
  final ValueChanged<ExpenseCategory> onEdit;

  @override
  Widget build(BuildContext context) {
    const categories = ExpenseCategory.spending;
    return Column(
      children: [
        for (var i = 0; i < categories.length; i++) ...[
          if (i > 0) const SizedBox(height: kBrickGap),
          Material(
            color: AppColors.surface,
            shape: const RoundedRectangleBorder(borderRadius: AppRadius.card),
            clipBehavior: Clip.antiAlias,
            child: _CategoryLimitRow(
              category: categories[i],
              spent: summary.spentOn(categories[i]),
              limit: budget.limitFor(categories[i]),
              onTap: () => onEdit(categories[i]),
            ),
          ),
        ],
      ],
    );
  }
}

class _CategoryLimitRow extends StatelessWidget {
  const _CategoryLimitRow({
    required this.category,
    required this.spent,
    required this.limit,
    required this.onTap,
  });

  final ExpenseCategory category;
  final double spent;
  final double? limit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cap = limit;
    final usedShare = cap == null || cap <= 0 ? 0.0 : spent / cap;
    return Semantics(
      button: true,
      label: '${category.label} limit',
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 20, 16),
          child: Column(
            children: [
              Row(
                children: [
                  CircleIcon(categoryIcon(category), size: 38),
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
                          cap == null
                              ? 'No limit · ${formatAmount(spent)} spent'
                              : '${formatAmount(spent)} of ${formatAmount(cap)}',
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
                  const SizedBox(width: 10),
                  if (cap == null)
                    const Icon(
                      LucideIcons.chevronRight,
                      size: 18,
                      color: AppColors.inkSoft,
                    )
                  else
                    Text(
                      '${(usedShare * 100).round()}%',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: usedShare >= 1
                            ? AppColors.danger
                            : AppColors.accent,
                        fontFeatures: kTabularFigures,
                      ),
                    ),
                ],
              ),
              if (cap != null) ...[
                const SizedBox(height: 12),
                ProgressLine(value: usedShare, color: _usedColor(usedShare)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LimitEditor extends StatefulWidget {
  const _LimitEditor({
    required this.title,
    required this.current,
    required this.onSave,
  });

  final String title;
  final double? current;
  final Future<void> Function(double?) onSave;

  @override
  State<_LimitEditor> createState() => _LimitEditorState();
}

class _LimitEditorState extends State<_LimitEditor> {
  /// Nine digits is up to 999,999,999 RWF, far above any MoMo limit.
  static const _maxDigits = 9;

  static const _amountStyle = TextStyle(
    fontSize: 30,
    fontWeight: FontWeight.w800,
    color: AppColors.ink,
    letterSpacing: -0.6,
    fontFeatures: kTabularFigures,
  );

  late final TextEditingController _controller = TextEditingController(
    text: widget.current == null ? '' : widget.current?.round().toString(),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double? get _value {
    final value = double.tryParse(_controller.text);
    return value != null && value > 0 ? value : null;
  }

  void _finish(double? limit) {
    Navigator.pop(context);
    widget.onSave(limit);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.title,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: AppRadius.field,
                  border: Border.all(color: AppColors.line),
                ),
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(_maxDigits),
                  ],
                  style: _amountStyle,
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    hintText: '0',
                    hintStyle: _amountStyle.copyWith(color: AppColors.inkFaint),
                    suffixText: 'RWF',
                    suffixStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.inkSoft,
                    ),
                  ),
                  onSubmitted: (_) {
                    final value = _value;
                    if (value != null) _finish(value);
                  },
                ),
              ),
              const SizedBox(height: 18),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _controller,
                builder: (context, _, __) {
                  final value = _value;
                  return Row(
                    children: [
                      if (widget.current != null)
                        TextButton(
                          onPressed: () => _finish(null),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.danger,
                          ),
                          child: const Text('Remove'),
                        ),
                      const Spacer(),
                      PrimaryButton(
                        label: 'Save',
                        onPressed: value == null ? null : () => _finish(value),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
