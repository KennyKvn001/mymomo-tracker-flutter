import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/transaction.dart';
import 'dart:developer' as developer;

/// Categorized result returned by [SmsService.getCategorizedTransactions].
///
/// [all] is the full, date-sorted (newest first) list. [momo] / [mokash] are
/// disjoint subsets, split by [Transaction.isMokash] (which the parser sets
/// from SMS body content — there is no separate MoKash sender on this
/// network; MoKash deposit notifications are wrapped inside M-Money payment
/// SMS).
///
/// [momoBalance] / [mokashBalance] are the latest non-null balances seen for
/// each account across the whole list.
typedef MomoSnapshot = ({
  List<Transaction> all,
  List<Transaction> momo,
  List<Transaction> mokash,
  double? momoBalance,
  double? mokashBalance,
});

class SmsService {
  static const _platform = MethodChannel('com.example.momoapp/sms');

  static const _transactionPhrases = [
    'payment of', // "Your payment of 5,000 RWF to …"
    'transferred', // P2P transfers, MoKash deposits and withdrawals
    'received', // money in, MoKash interest
    'a transaction of', // merchant debits: airtime, Irembo, …
    'bank deposit of', // bank to wallet
    'withdrawn', // cash out at an agent
  ];

  /// Backwards-compatible flat list (newest first). Prefer
  /// [getCategorizedTransactions] when the screen also needs balances.
  Future<List<Transaction>> getTransactions() async {
    final snapshot = await getCategorizedTransactions();
    return snapshot.all;
  }

  Future<MomoSnapshot> getCategorizedTransactions() async {
    final status = await Permission.sms.request();
    if (!status.isGranted) {
      throw Exception('SMS permission denied');
    }

    try {
      final messages = await inboxMessages();
      developer.log('Received ${messages.length} messages');
      return snapshotFrom(messages);
    } catch (e) {
      developer.log('Error reading SMS: $e', error: e);
      throw Exception('Failed to read SMS: $e');
    }
  }

  /// Raw MoMo inbox rows. The caller must already hold SMS permission, as the
  /// SMS listener does.
  Future<List<dynamic>> inboxMessages() async =>
      await _platform.invokeMethod<List<dynamic>>('getSmsMessages') ?? const [];

  /// Tells the SMS listener its background work is done.
  static Future<void> finishBackgroundWork() =>
      _platform.invokeMethod<void>('done');

  /// Turns raw inbox rows (`address`, `body`, `date` in epoch ms) into the
  /// categorized snapshot. Pure, so the SMS listener and tests can feed it
  /// SMS text directly.
  static MomoSnapshot snapshotFrom(List<dynamic> messages) {
    final accepted = messages.where((message) {
      if (message['body'] == null) return false;
      final address = message['address']?.toString().toLowerCase() ?? '';
      // M-Money: wallet SMS, including combined MoKash deposits.
      // MoMoApp: payments made in the MoMo app.
      // *mokash*: standalone MoKash SMS.
      final senderOk = address == 'm-money' ||
          address == 'momoapp' ||
          address.contains('mokash');
      if (!senderOk) return false;
      final body = message['body'].toString().toLowerCase();
      // Every money-moving SMS uses one of these phrases. OTPs, promos
      // and failed-transaction notices ("the transaction with amount …
      // failed") do not.
      return _transactionPhrases.any(body.contains);
    }).toList();

    developer.log('Accepted ${accepted.length} M-Money messages');

    final parsed = accepted.expand<Transaction>((message) {
      try {
        return Transaction.fromSms(
          message['body'] as String,
          sender: message['address']?.toString() ?? '',
          messageDate:
              DateTime.fromMillisecondsSinceEpoch(message['date'] as int),
        );
      } catch (e) {
        developer.log('Error processing message: $e');
        return const <Transaction>[];
      }
    }).toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    // Deduplicate MoKash rows. MTN sends BOTH a combined "M-Money payment
    // to Mokash Savings ... Y'ello ..." SMS *and* a standalone "[Mokash]
    // Y'ello ..." SMS for the same deposit, sharing the same Ref. Both
    // produce a MoKash incoming row (the combined one as the embedded
    // forward, the standalone one on its own), so without this we'd
    // double-count every deposit.
    //
    // MoMo rows are never deduped — each M-Money SMS represents a real
    // distinct wallet event.
    final seenMokashKeys = <String>{};
    final dropped = <Transaction>[];
    final all = <Transaction>[];
    for (final t in parsed) {
      if (t.isMokash) {
        // Balance is in the key so two interest credits of the same
        // amount (no Ref) are not merged; true twins share it.
        final key = '${t.reference ?? ""}|${t.amount}|${t.isIncoming}'
            '|${t.mokashBalance}';
        if (!seenMokashKeys.add(key)) {
          dropped.add(t);
          continue;
        }
      }
      all.add(t);
    }
    if (dropped.isNotEmpty) {
      developer.log(
          'Deduped ${dropped.length} duplicate MoKash row(s) (same Ref + amount + direction)');
    }

    all
      ..addAll(_inferMissingMokashWithdrawals(all))
      ..sort((a, b) => b.date.compareTo(a.date));

    final momo = all.where((t) => !t.isMokash).toList();
    final mokash = all.where((t) => t.isMokash).toList();
    final latestMomoBalance = _currentBalance(momo, (t) => t.momoBalance);
    final latestMokashBalance = _currentBalance(mokash, (t) => t.mokashBalance);

    developer.log(
        'Parsed ${all.length} tx (MoMo: ${momo.length}, MoKash: ${mokash.length}) '
        '· balances MoMo=$latestMomoBalance MoKash=$latestMokashBalance');

    return (
      all: all,
      momo: momo,
      mokash: mokash,
      momoBalance: latestMomoBalance,
      mokashBalance: latestMokashBalance,
    );
  }

  static final _receivedFromMasked =
      RegExp(r'^You have received .*?\((\*+\d+)\)');

  /// MTN skips the MoKash SMS for some withdrawals, but always sends the
  /// M-Money side: "You have received … from <you> (*********123)". The
  /// masked number is the user's own. It is learnt from withdrawals that
  /// have both SMS (same Ref). Any other "received" from that number is a
  /// MoKash withdrawal whose MoKash SMS never came.
  static List<Transaction> _inferMissingMokashWithdrawals(
    List<Transaction> all,
  ) {
    final withdrawalRefs = {
      for (final t in all)
        if (t.isMokash && !t.isIncoming && t.reference != null) t.reference,
    };
    String? maskOf(Transaction t) => t.isMokash || !t.isIncoming
        ? null
        : _receivedFromMasked.firstMatch(t.description)?.group(1);
    final ownMasks = {
      for (final t in all)
        if (withdrawalRefs.contains(t.reference))
          if (maskOf(t) case final mask?) mask,
    };
    return [
      for (final t in all)
        if (!withdrawalRefs.contains(t.reference) &&
            ownMasks.contains(maskOf(t)))
          Transaction(
            amount: t.amount,
            description: 'Transferred from your MoKash account to MoMo',
            date: t.date,
            reference: t.reference,
            isIncoming: false,
            isMokash: true,
          ),
    ];
  }

  /// Newest SMS-reported balance, moved by any newer rows that report none
  /// (inferred MoKash withdrawals).
  static double? _currentBalance(
    List<Transaction> newestFirst,
    double? Function(Transaction) balanceOf,
  ) {
    var unreported = 0.0;
    for (final t in newestFirst) {
      final balance = balanceOf(t);
      if (balance != null) return balance + unreported;
      unreported += t.isIncoming ? t.amount : -t.amount;
    }
    return null;
  }
}
