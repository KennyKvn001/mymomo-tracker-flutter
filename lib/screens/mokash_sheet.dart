import 'package:flutter/material.dart';

import '../services/payment_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/ledger.dart';

/// Moves money between MoMo and MoKash: [toMokash] saves into MoKash,
/// otherwise it withdraws to MoMo. The app dials MTN's MoKash code with the
/// amount and MTN asks for the PIN.
Future<void> showMokashSheet(
  BuildContext context, {
  required bool toMokash,
  PaymentService? payments,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (_) => _MokashSheet(
      toMokash: toMokash,
      payments: payments ?? PaymentService(),
    ),
  );
}

class _MokashSheet extends StatefulWidget {
  const _MokashSheet({required this.toMokash, required this.payments});

  final bool toMokash;
  final PaymentService payments;

  @override
  State<_MokashSheet> createState() => _MokashSheetState();
}

class _MokashSheetState extends State<_MokashSheet> {
  static const _noteStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: AppColors.inkSoft,
    height: 1.4,
  );

  final _amount = TextEditingController();

  @override
  void initState() {
    super.initState();
    _amount.addListener(_refresh);
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  int? get _amountValue {
    final value = int.tryParse(_amount.text);
    return value != null && value > 0 ? value : null;
  }

  Future<void> _move() async {
    final amount = _amountValue;
    final toMokash = widget.toMokash;
    final payments = widget.payments;
    final messenger = ScaffoldMessenger.of(context);
    if (amount == null) return;
    Navigator.pop(context);

    final dialled = toMokash
        ? await payments.saveToMokash(amount)
        : await payments.withdrawFromMokash(amount);
    if (!dialled) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Allow phone calls so the app can dial MoMo.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final toMokash = widget.toMokash;
    final amount = _amountValue;
    final shown =
        amount == null ? '' : ' ${formatAmount(amount.toDouble())} RWF';
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                toMokash ? 'Save to MoKash' : 'Withdraw to MoMo',
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                toMokash
                    ? 'From your MoMo wallet into MoKash savings.'
                    : 'From MoKash savings back to your MoMo wallet.',
                style: _noteStyle,
              ),
              const SizedBox(height: 14),
              AmountField(controller: _amount, autofocus: true),
              const SizedBox(height: 12),
              const Text(
                'MTN will ask for your PIN to confirm. The app never sees it.',
                style: _noteStyle,
              ),
              const SizedBox(height: 16),
              PrimaryButton(
                label: toMokash ? 'Save$shown' : 'Withdraw$shown',
                onPressed: amount == null ? null : _move,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
