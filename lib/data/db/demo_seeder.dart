import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/business/business.dart';
import 'seeders/bengkel_seed.dart';
import 'seeders/cell_seed.dart';
import 'seeders/kafe_seed.dart';
import 'seeders/salon_seed.dart';
import 'seeders/warung_seed.dart';

/// Mengisi data contoh sesuai jenis usaha aktif, sekali per jenis usaha,
/// agar pengguna baru langsung bisa mencoba semua fitur. Data contoh bisa
/// dihapus dari Lainnya → Backup & data.
class DemoSeeder {
  DemoSeeder(this.db, this.prefs);

  final Database db;
  final SharedPreferences prefs;

  static String get seededKey => 'demo_seed_done_v1_${Biz.current.type.name}';
  static String get demoActiveKey => 'demo_data_active_${Biz.current.type.name}';

  bool get isDemoActive => prefs.getBool(demoActiveKey) ?? false;

  Future<void> seedIfFirstRun() async {
    if (prefs.getBool(seededKey) ?? false) return;
    final existing = await db.rawQuery('SELECT 1 FROM products LIMIT 1');
    if (existing.isEmpty) {
      await seed();
      await prefs.setBool(demoActiveKey, true);
    }
    await prefs.setBool(seededKey, true);
  }

  Future<void> seed({DateTime? now}) => switch (Biz.current.type) {
        BusinessType.warung => WarungSeed(db, prefs).seed(now: now),
        BusinessType.kafe => KafeSeed(db, prefs).seed(now: now),
        BusinessType.salon => SalonSeed(db, prefs).seed(now: now),
        BusinessType.bengkel => BengkelSeed(db, prefs).seed(now: now),
        BusinessType.cell => CellSeed(db, prefs).seed(now: now),
        BusinessType.laundry => Future<void>.value(),
      };
}
