import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// The device copy of a check-in in progress, per child: position,
/// answers and the answers the server hasn't confirmed yet (FT-026). The
/// server's saved answers are the record; this only fills the gap until
/// they arrive. Cleared with the rest of the user's data on sign-out or
/// account switch.
class QuestionnaireDraftStore {
  static const _prefix = 'questionnaireFlow:';
  static String _key(String childId) => '$_prefix$childId';

  static Future<Map<String, dynamic>?> read(String childId) async {
    final raw = (await SharedPreferences.getInstance()).getString(_key(childId));
    if (raw == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  static Future<void> write(String childId, Map<String, dynamic> json) async =>
      (await SharedPreferences.getInstance())
          .setString(_key(childId), jsonEncode(json));

  /// Drops one child's draft on this device.
  static Future<void> clear(String childId) async =>
      (await SharedPreferences.getInstance()).remove(_key(childId));

  /// Drops every child's draft on this device.
  static Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().where((k) => k.startsWith(_prefix))) {
      await prefs.remove(key);
    }
  }
}
