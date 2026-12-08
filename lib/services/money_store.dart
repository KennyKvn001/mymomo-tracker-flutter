import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/transaction.dart';
import 'sms_service.dart';

/// Reads the SMS inbox once and shares the result with every tab, so
/// switching tabs does not re-read hundreds of messages.
class MoneyStore extends ChangeNotifier {
  MoneyStore({SmsService? smsService}) : _sms = smsService ?? SmsService();

  final SmsService _sms;
  MomoSnapshot? _snapshot;
  bool _isLoading = false;
  bool _hasError = false;
  bool _smsBlocked = false;
  bool _disposed = false;

  MomoSnapshot? get snapshot => _snapshot;
  List<Transaction> get transactions => _snapshot?.all ?? const [];
  bool get isLoading => _isLoading;

  /// The last load failed. Data from an earlier load, if any, is kept.
  bool get hasError => _hasError;

  /// SMS access was refused for good; only system settings can undo it.
  bool get smsBlocked => _smsBlocked;

  Future<void> load() async {
    if (_isLoading) return;
    _isLoading = true;
    _notify();
    try {
      _snapshot = await _sms.getCategorizedTransactions();
      _hasError = false;
      _smsBlocked = false;
    } on Exception {
      _hasError = true;
      _smsBlocked = await Permission.sms.isPermanentlyDenied;
    } finally {
      _isLoading = false;
      _notify();
    }
  }

  /// Retries the load, or opens system settings when Android will no longer
  /// show the permission dialog.
  Future<void> requestAccess() async {
    if (_smsBlocked) {
      await openAppSettings();
      return;
    }
    await load();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
