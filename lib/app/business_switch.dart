import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/business/business.dart';
import '../features/onboarding/business_picker_screen.dart';

/// Menyimpan & mengganti jenis usaha. Mengganti usaha memicu [reload]
/// sehingga BootApp memuat ulang aplikasi dengan database, tema, dan
/// fitur jenis usaha yang baru (data usaha lain tetap tersimpan terpisah).
abstract final class BusinessSwitch {
  static const prefKey = 'business_type';

  /// Bertambah setiap kali jenis usaha diganti.
  static final reload = ValueNotifier<int>(0);

  static BusinessType? saved(SharedPreferences prefs) {
    final name = prefs.getString(prefKey);
    return BusinessType.values.where((t) => t.name == name).firstOrNull;
  }

  static Future<void> choose(BusinessType type) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefKey, type.name);
    Biz.current = Businesses.of(type);
    reload.value++;
  }

  /// Membuka layar pilih usaha dari dalam aplikasi (Lainnya → Ganti jenis usaha).
  static Future<void> open(BuildContext context) => Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => BusinessPickerScreen(current: Biz.current.type)),
      );
}
