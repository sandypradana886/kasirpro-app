import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/business/business.dart';
import '../models/store_settings.dart';

class SettingsRepository {
  SettingsRepository(this.prefs);

  final SharedPreferences prefs;
  static String get _key => 'store_settings_v1_${Biz.current.type.name}';

  StoreSettings load() {
    final raw = prefs.getString(_key);
    if (raw == null) return StoreSettings.defaults();
    try {
      return StoreSettings.fromJson(jsonDecode(raw) as Map<String, Object?>);
    } catch (_) {
      return StoreSettings.defaults();
    }
  }

  Future<void> save(StoreSettings s) => prefs.setString(_key, jsonEncode(s.toJson()));
}
