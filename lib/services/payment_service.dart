import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// A person picked from the phone's contacts.
typedef PickedContact = ({String name, String phone});

/// MTN Rwanda "send money to a MoMo number". After dialling it MTN asks for
/// the PIN in its own prompt, so the app never sees or stores the PIN.
const _sendMoneyUssd = '*182*1*1*{phone}*{amount}#';

/// eKash: MoMo to an Airtel Money number or a bank account (menu
/// *182*1*2#, then the number and the amount).
/// shortcut: a bank account goes in the phone number's place, as the user's
/// line takes it; if MTN starts asking for the bank, add that option here.
const _ekashUssd = '*182*1*2*{phone}*{amount}#';

/// Room for any bank's account number format.
const kMaxBankAccountDigits = 20;
final _bankAccount = RegExp('^\\d{1,$kMaxBankAccountDigits}\$');

/// MoMo's Buy menu (*182# option 2): airtime, bundles, electricity.
const kBuyMenuUssd = '*182*2#';

/// Where a cash withdrawal with an agent is approved.
/// shortcut: from MTN Rwanda's 2020 withdrawal-approval notice, not checked
/// on a live line; replace once the user's own withdraw code is known.
const kWithdrawMenuUssd = '*182*7#';

/// MoKash menu, as the user's line opens it: 1 saves from MoMo, 2 withdraws
/// to MoMo, each followed by the amount.
const kMokashMenuUssd = '*182*5*1*1#';
const _mokashSaveUssd = '*182*5*1*1*1*{amount}#';
const _mokashWithdrawUssd = '*182*5*1*1*2*{amount}#';

/// Where the Send sheet sends money.
enum SendTo { momo, ekash }

/// MTN Rwanda MoMo Pay: pay a merchant's or a person's MoMo code.
/// shortcut: format from public guides, not confirmed on a live line; check
/// it against *182# if MTN shows the wrong menu.
const _payCodeUssd = '*182*8*1*{code}*{amount}#';

/// MoMo codes are short digit strings; anything else could change the
/// dialled code.
const kMaxMomoCodeDigits = 12;
final _momoCode = RegExp('^\\d{3,$kMaxMomoCodeDigits}\$');

final _mtnNumber = RegExp(r'^07[89]\d{7}$');
final _airtelNumber = RegExp(r'^07[23]\d{7}$');

bool isMomoCode(String code) => _momoCode.hasMatch(code);

/// "0788123456" for an MTN Rwanda number written in any common form
/// ("+250 788 123 456", "250788123456", "0788-123-456", "788123456"), or
/// null when it is not an MTN (078 / 079) number.
String? normalizeMtnNumber(String raw) => _normalize(raw, _mtnNumber);

/// Same as [normalizeMtnNumber], for Airtel (072 / 073) numbers.
String? normalizeAirtelNumber(String raw) => _normalize(raw, _airtelNumber);

String? _normalize(String raw, RegExp network) {
  var digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.startsWith('250')) digits = '0${digits.substring(3)}';
  if (digits.length == 9 && digits.startsWith('7')) digits = '0$digits';
  return network.hasMatch(digits) ? digits : null;
}

/// The USSD code that sends [amount] RWF to [mtnNumber].
///
/// Both values end up inside a dialled code, so anything that is not a
/// normalized MTN number or a positive whole amount is refused.
String sendMoneyCode(String mtnNumber, int amount) =>
    _transferCode(_sendMoneyUssd, mtnNumber, _mtnNumber, amount);

/// The USSD code that sends [amount] RWF to [airtelNumber] over eKash.
String ekashCode(String airtelNumber, int amount) =>
    _transferCode(_ekashUssd, airtelNumber, _airtelNumber, amount);

/// The USSD code that sends [amount] RWF to the bank account [account]
/// over eKash. Digits only, so the account cannot change the dialled code.
String ekashBankCode(String account, int amount) =>
    _transferCode(_ekashUssd, account, _bankAccount, amount);

String _transferCode(
  String template,
  String number,
  RegExp network,
  int amount,
) {
  if (!network.hasMatch(number)) {
    throw ArgumentError.value(number, 'number', 'not a number on this network');
  }
  if (amount <= 0) {
    throw ArgumentError.value(amount, 'amount', 'must be positive');
  }
  return template
      .replaceFirst('{phone}', number)
      .replaceFirst('{amount}', '$amount');
}

/// The USSD code that saves [amount] RWF from MoMo into MoKash.
String mokashSaveCode(int amount) => _mokashCode(_mokashSaveUssd, amount);

/// The USSD code that withdraws [amount] RWF from MoKash to MoMo.
String mokashWithdrawCode(int amount) =>
    _mokashCode(_mokashWithdrawUssd, amount);

String _mokashCode(String template, int amount) {
  if (amount <= 0) {
    throw ArgumentError.value(amount, 'amount', 'must be positive');
  }
  return template.replaceFirst('{amount}', '$amount');
}

/// The USSD code that pays [amount] RWF to the MoMo code [momoCode].
String payCodeUssd(String momoCode, int amount) {
  if (!isMomoCode(momoCode)) {
    throw ArgumentError.value(momoCode, 'momoCode', 'not a MoMo code');
  }
  if (amount <= 0) {
    throw ArgumentError.value(amount, 'amount', 'must be positive');
  }
  return _payCodeUssd
      .replaceFirst('{code}', momoCode)
      .replaceFirst('{amount}', '$amount');
}

class PaymentService {
  static const _channel = MethodChannel('com.example.momoapp/pay');

  /// Opens the system contact picker. Null when the user backs out.
  Future<PickedContact?> pickContact() async {
    final picked =
        await _channel.invokeMapMethod<String, String?>('pickContact');
    if (picked == null) return null;
    return (name: picked['name'] ?? '', phone: picked['phone'] ?? '');
  }

  /// Dials the send-money code. False when call permission is refused.
  Future<bool> sendMoney(String mtnNumber, int amount) =>
      _dial(sendMoneyCode(mtnNumber, amount));

  /// Dials the eKash code. False when call permission is refused.
  Future<bool> sendEkash(String airtelNumber, int amount) =>
      _dial(ekashCode(airtelNumber, amount));

  /// Dials eKash to a bank account. False when call permission is refused.
  Future<bool> sendEkashToBank(String account, int amount) =>
      _dial(ekashBankCode(account, amount));

  /// Opens one of the menus above, e.g. [kBuyMenuUssd]. False when call
  /// permission is refused.
  Future<bool> openMenu(String menuCode) => _dial(menuCode);

  /// Dials MoKash save. False when call permission is refused.
  Future<bool> saveToMokash(int amount) => _dial(mokashSaveCode(amount));

  /// Dials MoKash withdraw. False when call permission is refused.
  Future<bool> withdrawFromMokash(int amount) =>
      _dial(mokashWithdrawCode(amount));

  /// Dials the MoMo Pay code. False when call permission is refused.
  Future<bool> payCode(String momoCode, int amount) =>
      _dial(payCodeUssd(momoCode, amount));

  Future<bool> _dial(String code) async {
    if (!(await Permission.phone.request()).isGranted) return false;
    await _channel.invokeMethod<void>('dialUssd', {'code': code});
    return true;
  }
}
