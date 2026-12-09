import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

import '../models/expense_category.dart';
import '../models/statement.dart';
import '../models/transaction.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import 'pressable.dart';

/// Shared building blocks for the "brick" look: dark rounded blocks joined
/// by small bridges over a grainy purple and blue backdrop, lavender for
/// whatever is selected or primary, and uppercase labels on buttons.

const String kHiddenAmount = '••••••';

/// Space between neighbouring bricks; [BrickJoint] bridges span it.
const kBrickGap = 8.0;

/// A brick: the dark rounded block every screen is built from. Join
/// neighbouring bricks with [BrickJoint].
class LedgerCard extends StatelessWidget {
  const LedgerCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color = AppColors.surface,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsets padding;
  final Color color;

  /// Outline, e.g. lavender for a selected brick. None by default.
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final outline = borderColor;
    return Container(
      padding: padding,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: color,
        borderRadius: AppRadius.card,
        border: outline == null ? null : Border.all(color: outline, width: 1.5),
      ),
      child: child,
    );
  }
}

/// The gap between two neighbouring bricks, with the bridges that join them.
class BrickJoint extends StatelessWidget {
  /// Between a brick and the one under it: one wide bridge, leaving a short
  /// rounded slit at each side edge.
  const BrickJoint.below({super.key})
      : _between = Axis.vertical,
        _pair = false;

  /// Between a brick and the one under it: two narrow bridges near the side
  /// edges.
  const BrickJoint.belowPair({super.key})
      : _between = Axis.vertical,
        _pair = true;

  /// Between side-by-side bricks: one wide bridge, clear of the corners.
  const BrickJoint.beside({super.key})
      : _between = Axis.horizontal,
        _pair = false;

  final Axis _between;
  final bool _pair;

  @override
  Widget build(BuildContext context) {
    final painter = _JointPainter(_between, pair: _pair);
    return _between == Axis.vertical
        ? SizedBox(
            height: kBrickGap,
            width: double.infinity,
            child: CustomPaint(painter: painter),
          )
        : SizedBox(width: kBrickGap, child: CustomPaint(painter: painter));
  }
}

class _JointPainter extends CustomPainter {
  const _JointPainter(this.between, {required this.pair});

  final Axis between;
  final bool pair;

  /// How far the slits between stacked bricks reach in from the side edges.
  static const _sideSlit = 40.0;

  /// A pair of narrow bridges sits this far in from the side edges.
  static const _pairInset = 34.0;
  static const _narrowBridge = 14.0;

  /// How far the notches between side-by-side bricks reach in from the top
  /// and bottom: just past the rounded corners (radius 24), so short bricks
  /// still get a solid bridge.
  static const _cornerClearance = 24.0;

  @override
  void paint(Canvas canvas, Size size) {
    final stacked = between == Axis.vertical;
    final length = stacked ? size.width : size.height;
    final thickness = stacked ? size.height : size.width;
    final inset = stacked ? _sideSlit : _cornerClearance;
    final spans = pair
        ? [
            (_pairInset, _narrowBridge),
            (length - _pairInset - _narrowBridge, _narrowBridge),
          ]
        : [(inset, length - 2 * inset)];
    // Point at a distance along the gap and across it.
    Offset at(double along, double across) =>
        stacked ? Offset(along, across) : Offset(across, along);
    final flare = thickness / 2;
    // Reach half a pixel into each brick so no hairline seam shows.
    const top = -0.5;
    final bottom = thickness + 0.5;
    final path = Path();
    for (final (start, width) in spans) {
      if (width <= 0) continue;
      final end = start + width;
      // A neck that flares into both bricks with concave curves.
      void lineTo(Offset p) => path.lineTo(p.dx, p.dy);
      void curveTo(Offset c, Offset p) =>
          path.quadraticBezierTo(c.dx, c.dy, p.dx, p.dy);
      final first = at(start - flare, top);
      path.moveTo(first.dx, first.dy);
      curveTo(at(start, top), at(start, flare));
      curveTo(at(start, bottom), at(start - flare, bottom));
      lineTo(at(end + flare, bottom));
      curveTo(at(end, bottom), at(end, flare));
      curveTo(at(end, top), at(end + flare, top));
      path.close();
    }
    canvas.drawPath(path, Paint()..color = AppColors.surface);
  }

  @override
  bool shouldRepaint(_JointPainter oldDelegate) =>
      oldDelegate.between != between || oldDelegate.pair != pair;
}

/// Backdrop behind every screen: soft purple and blue glows on black with
/// film grain. It shows in the gaps and margins around the bricks.
class GrainBackdrop extends StatelessWidget {
  const GrainBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    // Static, so cache it: scrolling and swiping must not repaint the grain.
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: AppColors.paper),
          _glow(const Alignment(-1.1, -1.05), 1.1, AppColors.fill, 0.75),
          _glow(const Alignment(1.15, -0.6), 1.0, AppColors.blue, 0.7),
          _glow(const Alignment(-0.2, -0.35), 0.7, AppColors.fill, 0.25),
          _glow(const Alignment(1.2, 0.5), 0.9, AppColors.blue, 0.45),
          _glow(const Alignment(-1.2, 1.1), 1.0, AppColors.fill, 0.5),
          const CustomPaint(painter: _GrainPainter()),
        ],
      ),
    );
  }

  static Widget _glow(
    Alignment center,
    double radius,
    Color color,
    double strength,
  ) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: center,
          radius: radius,
          colors: [
            color.withValues(alpha: strength),
            color.withValues(alpha: 0),
          ],
        ),
      ),
    );
  }
}

/// Fixed-seed specks, light and dark. A fixed seed keeps the grain still
/// between frames.
class _GrainPainter extends CustomPainter {
  const _GrainPainter();

  static const _seed = 7;
  static const _specksPerUnitArea = 1 / 7;

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(_seed);
    final height = size.height;
    // x,y pairs, so the length must be even.
    final count = (size.width * height * _specksPerUnitArea) ~/ 2 * 2;
    final light = Float32List(count);
    final dark = Float32List(count);
    for (var i = 0; i < count; i += 2) {
      light[i] = random.nextDouble() * size.width;
      light[i + 1] = random.nextDouble() * height;
      dark[i] = random.nextDouble() * size.width;
      dark[i + 1] = random.nextDouble() * height;
    }
    final paint = Paint()
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.square;
    canvas
      ..drawRawPoints(
        PointMode.points,
        light,
        paint..color = Colors.white.withValues(alpha: 0.07),
      )
      ..drawRawPoints(
        PointMode.points,
        dark,
        paint..color = Colors.black.withValues(alpha: 0.18),
      );
  }

  @override
  bool shouldRepaint(_GrainPainter oldDelegate) => false;
}

/// Dark pill that holds segment buttons, e.g. the MoMo/MoKash switch.
const kSegmentTrack = BoxDecoration(
  color: AppColors.paper,
  borderRadius: AppRadius.pill,
  border: Border.fromBorderSide(BorderSide(color: AppColors.line)),
);

/// Uppercase label on segments, buttons and chips.
const kCapsLabel = TextStyle(
  fontFamily: AppFonts.body,
  fontSize: 12,
  fontWeight: FontWeight.w800,
  letterSpacing: 0.8,
);

/// Header brick: screen title with optional back button and actions.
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
    return LedgerCard(
      padding: const EdgeInsets.fromLTRB(20, 14, 14, 14),
      child: _row(back, caption),
    );
  }

  Widget _row(VoidCallback? back, String? caption) {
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
      crossAxisAlignment: CrossAxisAlignment.center,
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

/// MoMo / MoKash segmented switch; the selected segment is lavender.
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
    return SegmentedChoice<bool>(
      options: const [(false, 'MoMo'), (true, 'MoKash')],
      selected: isMokash,
      onChanged: onChanged,
    );
  }
}

/// Pill track of options; the selected one is lavender.
class SegmentedChoice<T> extends StatelessWidget {
  const SegmentedChoice({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  /// Each option's value and label.
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: kSegmentTrack,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (value, label) in options)
            _segment(label, value: value, selected: value == selected),
        ],
      ),
    );
  }

  Widget _segment(String label, {required T value, required bool selected}) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (selected) return;
          HapticFeedback.selectionClick();
          onChanged(value);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? AppColors.accent : Colors.transparent,
            borderRadius: AppRadius.pill,
          ),
          child: Text(
            label.toUpperCase(),
            style: kCapsLabel.copyWith(
              color: selected ? AppColors.paper : AppColors.inkSoft,
            ),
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
    this.unitColor = AppColors.inkSoft,
    this.size = 44,
  });

  final String text;
  final Color color;
  final Color unitColor;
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
            child: Text(
              'RWF',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: unitColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One button of an [ActionRow]: an icon over a caps label.
typedef RowAction = ({IconData icon, String label, VoidCallback onTap});

/// Joined bricks in one row, each an icon over a caps label: the Home money
/// moves, and filters when [selected] names the active one.
class ActionRow extends StatelessWidget {
  const ActionRow({super.key, required this.actions, this.selected});

  final List<RowAction> actions;

  /// Index of the action outlined as on; null when none is a toggle.
  final int? selected;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, action) in actions.indexed) ...[
            if (i > 0) const BrickJoint.beside(),
            Expanded(
              child: LedgerCard(
                padding: EdgeInsets.zero,
                color: i == selected ? AppColors.accentTint : AppColors.surface,
                borderColor: i == selected ? AppColors.accent : null,
                child: Semantics(
                  button: true,
                  selected: selected == null ? null : i == selected,
                  label: action.label,
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: action.onTap,
                    borderRadius: AppRadius.card,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(6, 18, 6, 18),
                      child: Column(
                        children: [
                          Icon(action.icon, size: 20, color: AppColors.accent),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              action.label.toUpperCase(),
                              maxLines: 1,
                              style: kCapsLabel.copyWith(
                                fontSize: 10.5,
                                letterSpacing: 0.6,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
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
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  /// Lavender fill, for an active filter.
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final iconColor = highlighted ? AppColors.paper : AppColors.ink;
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: highlighted ? AppColors.accent : AppColors.paper,
          shape: BoxShape.circle,
          border: Border.all(
            color: highlighted ? AppColors.accent : AppColors.line,
          ),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 18, color: iconColor),
      ),
    );
  }
}

/// Lavender button with an uppercase label: the main action on a screen.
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
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: const BoxDecoration(
            color: AppColors.accent,
            borderRadius: AppRadius.field,
          ),
          child: Text(
            label.toUpperCase(),
            textAlign: TextAlign.center,
            style: kCapsLabel.copyWith(fontSize: 13, color: AppColors.paper),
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
    final color = active ? AppColors.paper : AppColors.ink;
    final lead = icon;
    final trail = trailingIcon;
    return Pressable(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: active ? AppColors.accent : Colors.transparent,
          borderRadius: AppRadius.field,
          border: Border.all(
            color: active ? AppColors.accent : AppColors.inkFaint,
          ),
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
                label.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: kCapsLabel.copyWith(fontSize: 11.5, color: color),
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

/// Segmented progress bar: a row of ticks, the first [value] share of them
/// lit. [value] runs from 0 to 1.
class ProgressLine extends StatelessWidget {
  const ProgressLine({
    super.key,
    required this.value,
    this.color = AppColors.accent,
    this.height = 10,
  });

  final double value;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final fraction = value.isFinite ? value.clamp(0.0, 1.0) : 0.0;
    return Semantics(
      value: '${(fraction * 100).round()}%',
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _TicksPainter(fraction, color)),
      ),
    );
  }
}

class _TicksPainter extends CustomPainter {
  const _TicksPainter(this.fraction, this.color);

  final double fraction;
  final Color color;

  static const _gap = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    // Taller bars get wider ticks so they keep the same rhythm.
    final tick = size.height >= 16 ? 5.0 : 3.5;
    final count = ((size.width + _gap) / (tick + _gap)).floor();
    if (count <= 0) return;
    // Spread the leftover so the ticks fill the width exactly.
    final step = (size.width - tick) / math.max(1, count - 1);
    final lit = (fraction * count).round();
    final radius = Radius.circular(tick / 2);
    final paint = Paint();
    for (var i = 0; i < count; i++) {
      paint.color = i < lit ? color : AppColors.line;
      canvas.drawRRect(
        RRect.fromLTRBR(i * step, 0, i * step + tick, size.height, radius),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_TicksPainter oldDelegate) =>
      oldDelegate.fraction != fraction || oldDelegate.color != color;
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

IconData _rowIcon(Transaction t) {
  if (t.isIncoming) return LucideIcons.arrowDownLeft;
  if (t.isMokash) return LucideIcons.arrowUpRight;
  return categoryIcon(ExpenseCategory.of(t));
}

class CircleIcon extends StatelessWidget {
  const CircleIcon(this.icon, {super.key, this.size = 38, this.filled = false});

  final IconData icon;
  final double size;

  /// Lavender circle with a dark icon instead of a dark circle.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: filled ? AppColors.accent : AppColors.paper,
        shape: BoxShape.circle,
      ),
      child: Icon(
        icon,
        size: size * 0.45,
        color: filled ? AppColors.paper : AppColors.ink,
      ),
    );
  }
}

class TransactionRow extends StatelessWidget {
  const TransactionRow({
    super.key,
    required this.transaction,
    this.hidden = false,
    this.label,
    this.onTap,
  });

  final Transaction transaction;
  final bool hidden;

  /// The user's label for where the money went, shown before the kind.
  final String? label;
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
                Text.rich(
                  TextSpan(
                    children: [
                      if (label != null) ...[
                        const WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: Icon(
                            LucideIcons.tag,
                            size: 12,
                            color: AppColors.accent,
                          ),
                        ),
                        TextSpan(
                          text: ' $label · ',
                          style: const TextStyle(color: AppColors.accent),
                        ),
                      ],
                      TextSpan(text: '${kindOf(t)} · ${timeLabel(t.date)}'),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
    this.labelOf,
    this.onTap,
  });

  final DateTime day;
  final List<Transaction> transactions;
  final bool hidden;

  /// Each row's label, if the list shows labels.
  final String? Function(Transaction)? labelOf;
  final ValueChanged<Transaction>? onTap;

  @override
  Widget build(BuildContext context) {
    final tap = onTap;
    // The day label sits inside the brick so stacked days join up.
    return Material(
      color: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.card),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              dayLabel(day).toUpperCase(),
              style: kCapsLabel.copyWith(
                fontSize: 11,
                color: AppColors.inkSoft,
              ),
            ),
            for (var i = 0; i < transactions.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              TransactionRow(
                transaction: transactions[i],
                hidden: hidden,
                label: labelOf?.call(transactions[i]),
                onTap: tap == null ? null : () => tap(transactions[i]),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A titled message in a card, for loading, empty and no-access states.
class NoticeCard extends StatelessWidget {
  const NoticeCard({
    super.key,
    required this.title,
    required this.message,
    this.action,
  });

  final String title;
  final String message;

  /// A button shown under the message, inside the card.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final button = action;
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
          if (button != null) ...[
            const SizedBox(height: 16),
            button,
          ],
        ],
      ),
    );
  }
}

/// Outlined box around a text field on a dark brick or sheet.
class FieldBox extends StatelessWidget {
  const FieldBox({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.field,
        border: Border.all(color: AppColors.line),
      ),
      child: child,
    );
  }
}

/// Nine digits is up to 999,999,999 RWF, far above any MoMo limit.
const kMaxAmountDigits = 9;

/// Big whole-RWF amount box used by the money sheets.
class AmountField extends StatelessWidget {
  const AmountField({
    super.key,
    required this.controller,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final bool autofocus;

  static const _style = TextStyle(
    fontSize: 30,
    fontWeight: FontWeight.w800,
    color: AppColors.ink,
    letterSpacing: -0.6,
    fontFeatures: kTabularFigures,
  );

  @override
  Widget build(BuildContext context) {
    return FieldBox(
      child: TextField(
        controller: controller,
        autofocus: autofocus,
        keyboardType: TextInputType.number,
        // Digits only: the amount is put inside a dialled USSD code.
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(kMaxAmountDigits),
        ],
        style: _style,
        decoration: InputDecoration(
          border: InputBorder.none,
          hintText: '0',
          hintStyle: _style.copyWith(color: AppColors.inkFaint),
          suffixText: 'RWF',
          suffixStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.inkSoft,
          ),
        ),
      ),
    );
  }
}

/// A screen pushed over the tabs, on the same grain backdrop.
class BackdropPage extends StatelessWidget {
  const BackdropPage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: Stack(
        fit: StackFit.expand,
        children: [const GrainBackdrop(), child],
      ),
    );
  }
}
