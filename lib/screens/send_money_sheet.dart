import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

import '../services/payment_service.dart';
import '../services/recent_recipients.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/ledger.dart';
import 'pay_form.dart';

/// Send to a MoMo number, pay a MoMo code or open Buy. With [ekash] it sends
/// over eKash instead, to an Airtel number or a bank account. For a number:
/// pick a recent person or a contact (or type it), enter an amount and send;
/// the app dials MTN's code and MTN asks for the PIN.
Future<void> showSendMoneySheet(
  BuildContext context, {
  bool ekash = false,
  PaymentService? payments,
  RecentRecipients? recents,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (_) => _SendMoneySheet(
      to: ekash ? SendTo.ekash : SendTo.momo,
      payments: payments ?? PaymentService(),
      recents: recents ?? RecentRecipients(),
    ),
  );
}

class _SendMoneySheet extends StatefulWidget {
  const _SendMoneySheet({
    required this.to,
    required this.payments,
    required this.recents,
  });

  final SendTo to;
  final PaymentService payments;
  final RecentRecipients recents;

  @override
  State<_SendMoneySheet> createState() => _SendMoneySheetState();
}

enum _Mode { send, pay }

class _SendMoneySheetState extends State<_SendMoneySheet> {
  static const _noteStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    color: AppColors.inkSoft,
    height: 1.4,
  );

  final _number = TextEditingController();
  final _amount = TextEditingController();

  /// eKash bank account number.
  final _account = TextEditingController();
  late final SendTo _to = widget.to;
  _Mode _mode = _Mode.send;

  /// eKash only: to a bank account instead of a phone number.
  bool _toBank = false;
  List<Recipient> _recent = const [];

  /// Name of the picked person, cleared once the number is edited by hand.
  String? _contactName;

  @override
  void initState() {
    super.initState();
    _number.addListener(_refresh);
    _amount.addListener(_refresh);
    _account.addListener(_refresh);
    _loadRecent();
  }

  @override
  void dispose() {
    _number.dispose();
    _amount.dispose();
    _account.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  Future<void> _loadRecent() async {
    final recent = await widget.recents.load(_to);
    if (mounted) setState(() => _recent = recent);
  }

  String? get _validNumber => _to == SendTo.ekash
      ? normalizeAirtelNumber(_number.text)
      : normalizeMtnNumber(_number.text);

  int? get _amountValue {
    final value = int.tryParse(_amount.text);
    return value != null && value > 0 ? value : null;
  }

  void _choose(Recipient recipient) {
    HapticFeedback.selectionClick();
    _number.text = recipient.number;
    setState(() => _contactName = recipient.name);
  }

  Future<void> _pickContact() async {
    final contact = await widget.payments.pickContact();
    if (contact == null || !mounted) return;
    _number.text = contact.phone;
    setState(() => _contactName = contact.name.isEmpty ? null : contact.name);
  }

  Future<void> _send() async {
    final to = _to;
    final number = _validNumber;
    final amount = _amountValue;
    final name = _contactName;
    final payments = widget.payments;
    final recents = widget.recents;
    final messenger = ScaffoldMessenger.of(context);
    if (number == null || amount == null) return;
    Navigator.pop(context);

    final dialled = to == SendTo.ekash
        ? await payments.sendEkash(number, amount)
        : await payments.sendMoney(number, amount);
    if (!dialled) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Allow phone calls so the app can dial MoMo.'),
        ),
      );
      return;
    }
    // Saved once dialled: the app cannot see whether the PIN was entered.
    await recents.add(to, (number: number, name: name));
  }

  Future<void> _sendToBank() async {
    final account = _account.text;
    final amount = _amountValue;
    final payments = widget.payments;
    final messenger = ScaffoldMessenger.of(context);
    if (account.isEmpty || amount == null) return;
    Navigator.pop(context);

    if (!await payments.sendEkashToBank(account, amount)) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Allow phone calls so the app can dial MoMo.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ekash = _to == SendTo.ekash;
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
                ekash
                    ? 'Send with eKash'
                    : switch (_mode) {
                        _Mode.send => 'Send money',
                        _Mode.pay => 'Pay with MoMo code',
                      },
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: ekash
                    ? SegmentedChoice<bool>(
                        options: const [
                          (false, 'Phone'),
                          (true, 'Bank'),
                        ],
                        selected: _toBank,
                        onChanged: (value) => setState(() => _toBank = value),
                      )
                    : SegmentedChoice<_Mode>(
                        options: const [
                          (_Mode.send, 'Send'),
                          (_Mode.pay, 'Pay'),
                        ],
                        selected: _mode,
                        onChanged: (value) => setState(() => _mode = value),
                      ),
              ),
              const SizedBox(height: 16),
              if (ekash && _toBank)
                ..._toBankAccount()
              else if (!ekash && _mode == _Mode.pay)
                PayForm(payments: widget.payments)
              else
                ..._toNumber(),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _toBankAccount() {
    final account = _account.text;
    final amount = _amountValue;
    final ready = account.isNotEmpty && amount != null;
    return [
      FieldBox(
        child: TextField(
          controller: _account,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(kMaxBankAccountDigits),
          ],
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
            fontFeatures: kTabularFigures,
          ),
          decoration: const InputDecoration(
            border: InputBorder.none,
            hintText: 'Bank account number',
            hintStyle: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.inkFaint,
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
      AmountField(controller: _amount),
      const SizedBox(height: 12),
      const Text(
        'MTN shows who gets the money and asks for your PIN. The app never '
        'sees it.',
        style: _noteStyle,
      ),
      const SizedBox(height: 16),
      PrimaryButton(
        label: ready
            ? 'Send ${formatAmount(amount.toDouble())} RWF to $account'
            : 'Send',
        onPressed: ready ? _sendToBank : null,
      ),
    ];
  }

  List<Widget> _toNumber() {
    final ekash = _to == SendTo.ekash;
    final number = _validNumber;
    final amount = _amountValue;
    final name = _contactName;
    final showNumberError = _number.text.isNotEmpty && number == null;
    final recipient = name ?? number;
    return [
      if (_recent.isNotEmpty) ...[
        _RecentPeople(people: _recent, onChoose: _choose),
        const SizedBox(height: 12),
      ],
      FieldBox(
        child: TextField(
          controller: _number,
          keyboardType: TextInputType.phone,
          onChanged: (_) => setState(() => _contactName = null),
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
          decoration: InputDecoration(
            border: InputBorder.none,
            hintText: ekash
                ? 'Airtel number, e.g. 0738 123 456'
                : 'MTN number, e.g. 0788 123 456',
            hintStyle: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.inkFaint,
            ),
            suffixIcon: IconButton(
              tooltip: 'Choose from contacts',
              icon: const Icon(LucideIcons.bookUser, size: 20),
              color: AppColors.link,
              onPressed: _pickContact,
            ),
          ),
        ),
      ),
      if (name != null || showNumberError) ...[
        const SizedBox(height: 6),
        Text(
          showNumberError
              ? (ekash
                  ? 'Use an Airtel number (072 or 073).'
                  : 'Use an MTN number (078 or 079).')
              : '$name · ${number ?? ''}',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: showNumberError ? AppColors.danger : AppColors.inkSoft,
          ),
        ),
      ],
      const SizedBox(height: 12),
      AmountField(controller: _amount),
      const SizedBox(height: 12),
      const Text(
        'MTN will ask for your PIN to confirm. The app never sees it.',
        style: _noteStyle,
      ),
      const SizedBox(height: 16),
      PrimaryButton(
        label: number == null || amount == null || recipient == null
            ? 'Send'
            : 'Send ${formatAmount(amount.toDouble())} RWF to $recipient',
        onPressed: number == null || amount == null ? null : _send,
      ),
    ];
  }
}

/// One-tap row of the last people sent to: initials over a first name, or a
/// person icon over the number when no name was saved.
class _RecentPeople extends StatelessWidget {
  const _RecentPeople({required this.people, required this.onChoose});

  static const _size = 52.0;

  final List<Recipient> people;
  final ValueChanged<Recipient> onChoose;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.textScalerOf(context).scale(20) + _size + 8,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: people.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, i) => _person(people[i]),
      ),
    );
  }

  Widget _person(Recipient person) {
    final name = person.name;
    final words = (name ?? '')
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    final initials = words.take(2).map((w) => w[0].toUpperCase()).join();
    return Semantics(
      button: true,
      label: 'Send to ${name ?? person.number}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => onChoose(person),
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 72,
          child: Column(
            children: [
              Container(
                width: _size,
                height: _size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.line),
                ),
                child: initials.isEmpty
                    ? const Icon(LucideIcons.user,
                        size: 20, color: AppColors.ink)
                    : Text(
                        initials,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.accent,
                        ),
                      ),
              ),
              const SizedBox(height: 8),
              Text(
                words.isEmpty ? person.number : words.first,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.inkSoft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
