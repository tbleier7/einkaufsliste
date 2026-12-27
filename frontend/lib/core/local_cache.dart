// <module>
// The app's last-known-data cache: JSON written to, read back from and cleared
// out of SharedPreferences under a caller-chosen key, with a decode failure
// absorbed as a miss. Knows nothing about what it stores.
// </module>

import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

// <description>
// Owns the SharedPreferences JSON cache: writes, reads back and clears
// last-known data under a caller-chosen key, absorbing decode failures as a
// cache miss. Knows nothing about what it stores — callers supply the
// mapping.
// </description>
/// Thin JSON cache backed by SharedPreferences.
/// Used to show last-known data instantly on app open before the stream connects.
class LocalCache {
  LocalCache(this._prefs);

  final SharedPreferences _prefs;

  Future<void> write(String key, Object value) async {
    await _prefs.setString(key, jsonEncode(value));
  }

  T? read<T>(String key, T Function(dynamic json) fromJson) {
    final raw = _prefs.getString(key);
    if (raw == null) return null;
    try {
      return fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<void> remove(String key) async {
    await _prefs.remove(key);
  }
}
