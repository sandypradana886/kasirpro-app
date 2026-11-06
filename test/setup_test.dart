import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:kasirpro/core/business/business.dart';
import 'package:kasirpro/data/db/app_database.dart';
import 'package:kasirpro/data/db/demo_seeder.dart';
import 'package:kasirpro/data/repositories/settings_repository.dart';
import 'package:kasirpro/data/repositories/staff_repository.dart';
import 'package:kasirpro/features/onboarding/setup.dart';
import 'package:kasirpro/laundry/data/repositories/settings_repository.dart' as laundry;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Alur onboarding: hasil wizard diterapkan ke pengaturan, data contoh, dan karyawan.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    Intl.defaultLocale = 'id_ID';
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  tearDown(() => Biz.current = Businesses.warung);

  test('salon mulai dari kosong: profil, pajak, karyawan tersimpan; tanpa data contoh', () async {
    Biz.current = Businesses.salon;
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    expect(Setup.needed(prefs, BusinessType.salon), isTrue);

    const r = SetupResult(
      storeName: 'Salon Ayu',
      phone: '0812',
      useDemo: false,
      taxPercent: 10,
      staff: [('Dewi', 35), ('Rina', 30)],
    );
    await Setup.applyPrefs(prefs, r);
    await Setup.markDone(prefs, BusinessType.salon);

    final db = await AppDatabase.open(path: inMemoryDatabasePath);
    await DemoSeeder(db.db, prefs).seedIfFirstRun();
    await Setup.applyDb(db.db, r);

    final settings = SettingsRepository(prefs).load();
    expect(settings.storeName, 'Salon Ayu');
    expect(settings.taxPercent, 10);
    expect(await db.db.query('products'), isEmpty);
    expect(DemoSeeder(db.db, prefs).isDemoActive, isFalse);
    final staff = await StaffRepository(db.db).list();
    expect(staff.map((s) => s.name), containsAll(['Dewi', 'Rina']));
    expect(Setup.needed(prefs, BusinessType.salon), isFalse);
    await db.db.close();
  });

  test('kafe dengan data contoh tetap mengisi data contoh', () async {
    Biz.current = Businesses.kafe;
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await Setup.applyPrefs(prefs, const SetupResult(storeName: 'Kafe Senja', useDemo: true, servicePercent: 5));
    final db = await AppDatabase.open(path: inMemoryDatabasePath);
    await DemoSeeder(db.db, prefs).seedIfFirstRun();
    expect(await db.db.query('products'), isNotEmpty);
    expect(SettingsRepository(prefs).load().servicePercent, 5);
    await db.db.close();
  });

  test('pengguna lama (sudah ada data) tidak ditanya ulang', () async {
    Biz.current = Businesses.warung;
    SharedPreferences.setMockInitialValues({'demo_seed_done_v1_warung': true});
    final prefs = await SharedPreferences.getInstance();
    expect(Setup.needed(prefs, BusinessType.warung), isFalse);
  });

  test('laundry: profil tersimpan di pengaturan Laundry', () async {
    Biz.current = Businesses.laundry;
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await Setup.applyPrefs(prefs, const SetupResult(storeName: 'Laundry Bersih', useDemo: false));
    expect(laundry.SettingsRepository(prefs).load().storeName, 'Laundry Bersih');
    expect(prefs.getBool(Setup.laundrySkipDemoKey), isTrue);
  });
}
