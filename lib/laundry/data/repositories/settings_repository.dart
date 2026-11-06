import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/store_settings.dart';

class SettingsRepository {
  SettingsRepository(this.prefs);

  final SharedPreferences prefs;
  static const _key = 'laundry_settings_v1';

  StoreSettings load() {
    final raw = prefs.getString(_key);
    if (raw == null) return const StoreSettings();
    try {
      return StoreSettings.fromJson(jsonDecode(raw) as Map<String, Object?>);
    } catch (_) {
      return const StoreSettings();
    }
  }

  Future<void> save(StoreSettings s) => prefs.setString(_key, jsonEncode(s.toJson()));
}
