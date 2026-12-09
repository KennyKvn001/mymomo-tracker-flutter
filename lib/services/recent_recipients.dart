import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'payment_service.dart';

/// Someone money was sent to; [name] is null for a typed number.
typedef Recipient = ({String number, String? name});

/// The last people money was sent to, per network, newest first, kept on the
/// phone so sending to them again is one tap.
class RecentRecipients {
  RecentRecipients({SharedPreferencesAsync? preferences})
      : _preferences = preferences ?? SharedPreferencesAsync();

  static const _limit = 8;
  static String _key(SendTo to) => 'send.recent.${to.name}';

  final SharedPreferencesAsync _preferences;

  Future<List<Recipient>> load(SendTo to) async {
    final saved = await _preferences.getStringList(_key(to)) ?? const [];
    return [
      for (final entry in saved)
        if (jsonDecode(entry) case {'number': final String number} && final map)
          (number: number, name: map['name'] as String?),
    ];
  }

  /// Puts [recipient] first. A repeat of a number replaces its older entry,
  /// keeping the saved name when this send had none.
  Future<void> add(SendTo to, Recipient recipient) async {
    final saved = await load(to);
    final previous =
        saved.where((r) => r.number == recipient.number).firstOrNull;
    final updated = [
      (number: recipient.number, name: recipient.name ?? previous?.name),
      ...saved.where((r) => r.number != recipient.number),
    ].take(_limit);
    await _preferences.setStringList(_key(to), [
      for (final r in updated) jsonEncode({'number': r.number, 'name': r.name}),
    ]);
  }
}
