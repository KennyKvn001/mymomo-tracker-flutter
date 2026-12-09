import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/payment_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/ledger.dart';

/// MoMo Pay inside the Send sheet: type a shop's or a person's MoMo code and
/// an amount; the sheet closes and MTN shows who is paid and asks for the
/// PIN.
class PayForm extends StatefulWidget {
  const PayForm({super.key, required this.payments});

  final PaymentService payments;

  @override
  State<PayForm> createState() => _PayFormState();
}

class _PayFormState extends State<PayForm> {
  static const _codeStyle = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w800,
    color: AppColors.ink,
    letterSpacing: 2,
    fontFeatures: kTabularFigures,
  );
  static const _noteStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: AppColors.inkSoft,
    height: 1.4,
  );

  final _code = TextEditingController();
  final _amount = TextEditingController();

  @override
  void initState() {
    super.initState();
    _code.addListener(_refresh);
    _amount.addListener(_refresh);
  }

  @override
  void dispose() {
    _code.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  String? get _codeValue => isMomoCode(_code.text) ? _code.text : null;

  int? get _amountValue {
    final value = int.tryParse(_amount.text);
    return value != null && value > 0 ? value : null;
  }

  Future<void> _pay() async {
    final code = _codeValue;
    final amount = _amountValue;
    final payments = widget.payments;
    final messenger = ScaffoldMessenger.of(context);
    if (code == null || amount == null) return;
    Navigator.pop(context);

    if (!await payments.payCode(code, amount)) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Allow phone calls so the app can dial MoMo.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final code = _codeValue;
    final amount = _amountValue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldBox(
          child: TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            // Digits only: the code is put inside a dialled USSD code.
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(kMaxMomoCodeDigits),
            ],
            style: _codeStyle,
            decoration: InputDecoration(
              border: InputBorder.none,
              hintText: 'MoMo code',
              hintStyle: _codeStyle.copyWith(
                color: AppColors.inkFaint,
                letterSpacing: 0,
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          "A shop's MoMo Pay code or a person's MoMo code.",
          style: _noteStyle,
        ),
        const SizedBox(height: 12),
        AmountField(controller: _amount),
        const SizedBox(height: 12),
        const Text(
          'MTN shows who you are paying and asks for your PIN. '
          'The app never sees it.',
          style: _noteStyle,
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: code == null || amount == null
              ? 'Pay'
              : 'Pay ${formatAmount(amount.toDouble())} RWF to $code',
          onPressed: code == null || amount == null ? null : _pay,
        ),
      ],
    );
  }
}
