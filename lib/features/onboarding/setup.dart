import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/business/business.dart';
import '../../data/db/demo_seeder.dart';
import '../../data/models/staff.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/repositories/staff_repository.dart';
import '../../laundry/data/db/demo_seeder.dart' as laundry;
import '../../laundry/data/repositories/settings_repository.dart' as laundry;

/// Hasil wizard penyiapan usaha.
class SetupResult {
  const SetupResult({
    required this.storeName,
    this.phone = '',
    this.address = '',
    required this.useDemo,
    this.taxPercent = 0,
    this.servicePercent = 0,
    this.staff = const [],
  });

  final String storeName;
  final String phone;
  final String address;

  /// true = isi data contoh; false = mulai dari kosong.
  final bool useDemo;
  final double taxPercent;
  final double servicePercent;

  /// (nama, persen komisi) — hanya untuk usaha dengan fitur karyawan.
  final List<(String, double)> staff;
}

/// Status & penerapan onboarding, sekali per jenis usaha.
abstract final class Setup {
  static String _doneKey(BusinessType t) => 'setup_done_v1_${t.name}';

  /// Laundry: lewati data contoh (daftar layanan bawaan tetap diisi).
  static const laundrySkipDemoKey = 'laundry_skip_demo';

  /// Perlu menampilkan wizard? Tidak, bila sudah pernah atau usaha ini sudah
  /// punya data (pengguna versi sebelumnya).
  static bool needed(SharedPreferences prefs, BusinessType t) {
    if (prefs.getBool(_doneKey(t)) ?? false) return false;
    final seeded = t == BusinessType.laundry
        ? prefs.getBool('laundry_seeded_v1') ?? false
        : prefs.getBool(DemoSeeder.seededKey) ?? false;
    return !seeded;
  }

  static Future<void> markDone(SharedPreferences prefs, BusinessType t) => prefs.setBool(_doneKey(t), true);

  /// Simpan profil & pilihan sebelum data disiapkan (dipanggil sebelum database dibuka).
  static Future<void> applyPrefs(SharedPreferences prefs, SetupResult r) async {
    if (Biz.current.isLaundry) {
      final repo = laundry.SettingsRepository(prefs);
      await repo.save(repo.load().copyWith(storeName: r.storeName, phone: r.phone, address: r.address));
      await prefs.setBool(laundrySkipDemoKey, !r.useDemo);
      if (!r.useDemo) await prefs.setBool(laundry.DemoSeeder.demoActiveKey, false);
      return;
    }
    final repo = SettingsRepository(prefs);
    await repo.save(repo.load().copyWith(
          storeName: r.storeName,
          phone: r.phone,
          address: r.address,
          taxPercent: r.taxPercent,
          servicePercent: r.servicePercent,
        ));
    if (!r.useDemo) {
      // Tandai sudah diisi supaya data contoh tidak dibuat.
      await prefs.setBool(DemoSeeder.seededKey, true);
      await prefs.setBool(DemoSeeder.demoActiveKey, false);
    }
  }

  /// Simpan karyawan setelah database dibuka.
  static Future<void> applyDb(Database db, SetupResult r) async {
    if (!Biz.current.hasStaff || r.staff.isEmpty) return;
    final repo = StaffRepository(db);
    for (final (name, pct) in r.staff) {
      await repo.create(Staff(name: name, commissionPercent: pct, createdAt: DateTime.now()));
    }
  }
}
