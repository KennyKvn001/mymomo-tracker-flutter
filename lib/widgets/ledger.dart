import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

import '../models/expense_category.dart';
import '../models/transaction.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import 'pressable.dart';

/// Shared building blocks for the calm-ledger look: white cards with a
/// hairline, one big number per screen, quiet text switches.

const String kHiddenAmount = '••••••';

class LedgerCard extends StatelessWidget {
  const LedgerCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color = AppColors.surface,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: AppRadius.card,
        border: Border.all(color: AppColors.line),
      ),
      child: child,
    );
  }
}

/// Screen title with optional back button and trailing actions.
class ScreenTitle extends StatelessWidget {
  const ScreenTitle({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.trailing = const [],
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final back = onBack;
    final caption = subtitle;
    return Row(
      children: [
        if (back != null) ...[
          RoundIconButton(
            icon: LucideIcons.arrowLeft,
            label: 'Back',
            onTap: back,
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                  letterSpacing: -0.6,
                ),
              ),
              if (caption != null)
                Text(
                  caption,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.inkSoft,
                  ),
                ),
            ],
          ),
        ),
        for (final action in trailing) ...[const SizedBox(width: 8), action],
      ],
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final caption = subtitle;
    final end = trailing;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                  letterSpacing: -0.2,
                ),
              ),
              if (caption != null)
                Text(
                  caption,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.inkSoft,
                  ),
                ),
            ],
          ),
        ),
        if (end != null) end,
      ],
    );
  }
}

/// "MoMo   MoKash" as plain words; the selected one is ink and underlined.
class AccountSwitch extends StatelessWidget {
  const AccountSwitch({
    super.key,
    required this.isMokash,
    required this.onChanged,
  });

  final bool isMokash;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _word('MoMo', selected: !isMokash, value: false),
        const SizedBox(width: 22),
        _word('MoKash', selected: isMokash, value: true),
      ],
    );
  }

  Widget _word(String label, {required bool selected, required bool value}) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (selected) return;
          HapticFeedback.selectionClick();
          onChanged(value);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                style: TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: selected ? AppColors.ink : AppColors.inkFaint,
                ),
                child: Text(label),
              ),
              const SizedBox(height: 4),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                height: 2.5,
                width: selected ? 22 : 0,
                decoration: const BoxDecoration(
                  color: AppColors.ink,
                  borderRadius: AppRadius.pill,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A screen's one big number, with the currency beside it.
class BigAmount extends StatelessWidget {
  const BigAmount(
    this.text, {
    super.key,
    this.color = AppColors.ink,
    this.size = 44,
  });

  final String text;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            text,
            style: TextStyle(
              fontSize: size,
              fontWeight: FontWeight.w800,
              color: color,
              letterSpacing: -size * 0.03,
              height: 1.1,
              fontFeatures: kTabularFigures,
            ),
          ),
          const SizedBox(width: 6),
          Padding(
            padding: EdgeInsets.only(bottom: size * 0.16),
            child: const Text(
              'RWF',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.inkSoft,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    this.valueColor = AppColors.ink,
    this.caption,
  });

  final String label;
  final String value;
  final Color valueColor;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final note = caption;
    return LedgerCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.inkSoft,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: valueColor,
                letterSpacing: -0.3,
                fontFeatures: kTabularFigures,
              ),
            ),
          ),
          if (note != null)
            Text(
              note,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.inkFaint,
              ),
            ),
        ],
      ),
    );
  }
}

class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.highlighted = false,
    this.busy = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  /// Ink fill with a yellow icon, for an active filter.
  final bool highlighted;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final iconColor = highlighted ? AppColors.accent : AppColors.ink;
    return Pressable(
      onTap: busy ? null : onTap,
      semanticLabel: label,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: highlighted ? AppColors.ink : AppColors.surface,
          shape: BoxShape.circle,
          border: Border.all(
            color: highlighted ? AppColors.ink : AppColors.line,
          ),
        ),
        alignment: Alignment.center,
        child: busy
            ? const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(icon, size: 18, color: iconColor),
      ),
    );
  }
}

/// Ink button with yellow text: the accent's main home.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton(
      {super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Pressable(
      onTap: onPressed,
      semanticLabel: label,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: enabled ? 1 : 0.35,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          decoration: const BoxDecoration(
            color: AppColors.ink,
            borderRadius: AppRadius.pill,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppColors.accent,
            ),
          ),
        ),
      ),
    );
  }
}

/// Small text pill, e.g. the active date range or period; tap to act.
class ChipButton extends StatelessWidget {
  const ChipButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.trailingIcon,
    this.active = false,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final IconData? trailingIcon;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.accent : AppColors.ink;
    final lead = icon;
    final trail = trailingIcon;
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppColors.ink : AppColors.surface,
          borderRadius: AppRadius.pill,
          border: Border.all(color: active ? AppColors.ink : AppColors.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (lead != null) ...[
              Icon(lead, size: 14, color: color),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ),
            if (trail != null) ...[
              const SizedBox(width: 6),
              Icon(trail, size: 14, color: color),
            ],
          ],
        ),
      ),
    );
  }
}

/// Thin rounded progress bar. [value] runs from 0 to 1.
class ProgressLine extends StatelessWidget {
  const ProgressLine({
    super.key,
    required this.value,
    this.color = AppColors.ink,
    this.height = 6,
  });

  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final fraction = value.isFinite ? value.clamp(0.0, 1.0) : 0.0;
    return Semantics(
      value: '${(fraction * 100).round()}%',
      child: ClipRRect(
        borderRadius: AppRadius.pill,
        child: SizedBox(
          height: height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: AppColors.line),
              FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: fraction,
                child: ColoredBox(color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: AppColors.inkSoft,
          height: 1.4,
        ),
      ),
    );
  }
}

IconData categoryIcon(ExpenseCategory category) => switch (category) {
      ExpenseCategory.airtime => LucideIcons.smartphone,
      ExpenseCategory.electricity => LucideIcons.zap,
      ExpenseCategory.transfer => LucideIcons.send,
      ExpenseCategory.payment => LucideIcons.shoppingBag,
      ExpenseCategory.savings => LucideIcons.piggyBank,
      ExpenseCategory.other => LucideIcons.ellipsis,
    };

/// Short kind for a row's subtitle: "Received", "Airtime", "Deposit"...
String kindLabel(Transaction t) {
  if (t.isMokash) return t.isIncoming ? 'Deposit' : 'Withdrawal';
  return t.isIncoming ? 'Received' : ExpenseCategory.of(t).label;
}

IconData _rowIcon(Transaction t) {
  if (t.isIncoming) return LucideIcons.arrowDownLeft;
  if (t.isMokash) return LucideIcons.arrowUpRight;
  return categoryIcon(ExpenseCategory.of(t));
}

class CircleIcon extends StatelessWidget {
  const CircleIcon(this.icon, {super.key, this.size = 38, this.filled = false});

  final IconData icon;
  final double size;

  /// Ink circle with a yellow icon instead of a paper circle.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: filled ? AppColors.ink : AppColors.paper,
        shape: BoxShape.circle,
      ),
      child: Icon(
        icon,
        size: size * 0.45,
        color: filled ? AppColors.accent : AppColors.ink,
      ),
    );
  }
}

class TransactionRow extends StatelessWidget {
  const TransactionRow({
    super.key,
    required this.transaction,
    this.hidden = false,
    this.onTap,
  });

  final Transaction transaction;
  final bool hidden;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          CircleIcon(_rowIcon(t)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayDescription(t.description),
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
                  '${kindLabel(t)} · ${timeLabel(t.date)}',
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
            hidden ? '•••' : signedAmount(t.amount, isIncoming: t.isIncoming),
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w800,
              color: t.isIncoming ? AppColors.income : AppColors.ink,
              fontFeatures: kTabularFigures,
            ),
          ),
        ],
      ),
    );
    final tap = onTap;
    if (tap == null) return row;
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        tap();
      },
      child: row,
    );
  }
}

/// A day label over a card of that day's rows.
class DayGroup extends StatelessWidget {
  const DayGroup({
    super.key,
    required this.day,
    required this.transactions,
    this.hidden = false,
    this.onTap,
  });

  final DateTime day;
  final List<Transaction> transactions;
  final bool hidden;
  final ValueChanged<Transaction>? onTap;

  @override
  Widget build(BuildContext context) {
    final tap = onTap;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 8),
            child: Text(
              dayLabel(day),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppColors.inkSoft,
              ),
            ),
          ),
          Material(
            color: AppColors.surface,
            shape: const RoundedRectangleBorder(
              borderRadius: AppRadius.card,
              side: BorderSide(color: AppColors.line),
            ),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Column(
                children: [
                  for (var i = 0; i < transactions.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    TransactionRow(
                      transaction: transactions[i],
                      hidden: hidden,
                      onTap: tap == null ? null : () => tap(transactions[i]),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A titled message in a card, for loading, empty and no-access states.
class NoticeCard extends StatelessWidget {
  const NoticeCard({super.key, required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return LedgerCard(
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
          const SizedBox(height: 4),
          Text(
            message,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppColors.inkSoft,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

/// One rounded bar per day of the month; [today] (0-based) is yellow.
class DayBars extends StatelessWidget {
  const DayBars({
    super.key,
    required this.values,
    required this.semanticLabel,
    this.today,
    this.height = 96,
  });

  final List<double> values;
  final String semanticLabel;
  final int? today;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _DayBarsPainter(values, today)),
      ),
    );
  }
}

class _DayBarsPainter extends CustomPainter {
  _DayBarsPainter(this.values, this.today);

  final List<double> values;
  final int? today;

  static const _gapRatio = 0.35;
  static const _stub = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final peak = values.fold<double>(0, (a, b) => a > b ? a : b);
    final slot = size.width / values.length;
    final barWidth = slot * (1 - _gapRatio);
    final radius = Radius.circular(barWidth / 2);
    final ink = Paint()..color = AppColors.ink;
    final stub = Paint()..color = AppColors.line;
    final accent = Paint()..color = AppColors.accent;
    final outline = Paint()
      ..color = AppColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    for (var i = 0; i < values.length; i++) {
      final isToday = i == today;
      final value = values[i];
      final barHeight = peak <= 0 || value <= 0
          ? _stub
          : (value / peak * size.height).clamp(_stub, size.height);
      final left = i * slot + (slot - barWidth) / 2;
      final rect = RRect.fromLTRBR(
        left,
        size.height - barHeight,
        left + barWidth,
        size.height,
        radius,
      );
      if (isToday) {
        canvas.drawRRect(rect, accent);
        canvas.drawRRect(rect.deflate(0.75), outline);
      } else {
        canvas.drawRRect(rect, value > 0 ? ink : stub);
      }
    }
  }

  @override
  bool shouldRepaint(_DayBarsPainter old) =>
      old.today != today || !listEquals(old.values, values);
}
