import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:kasirpro/core/business/business.dart';
import 'package:kasirpro/data/db/app_database.dart';
import 'package:kasirpro/data/db/demo_seeder.dart';
import 'package:kasirpro/data/repositories/open_order_repository.dart';
import 'package:kasirpro/data/repositories/report_repository.dart';
import 'package:kasirpro/data/repositories/sale_repository.dart';
import 'package:kasirpro/data/models/sale.dart';
import 'package:kasirpro/core/utils/date_range.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Memastikan data contoh setiap jenis usaha cocok dengan skema gabungan
/// dan bisa dibaca kembali oleh repository (laporan, riwayat, transaksi tersimpan).
void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    Intl.defaultLocale = 'id_ID';
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  tearDown(() => Biz.current = Businesses.warung);

  for (final b in Businesses.all.where((b) => !b.isLaundry)) {
    test('data contoh ${b.title}', () async {
      Biz.current = b;
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = await AppDatabase.open(path: inMemoryDatabasePath);
      await DemoSeeder(db.db, prefs).seedIfFirstRun();

      final now = DateTime.now();
      final sales = await SaleRepository(db.db).list(SaleQuery(start: now.subtract(const Duration(days: 20))));
      expect(sales, isNotEmpty);
      final detail = await SaleRepository(db.db).get(sales.first.id);
      expect(detail!.items, isNotEmpty);

      final report = await ReportRepository(db.db).summary(ReportPeriod.last7.rangeFor(now)!);
      expect(report.transactionCount, greaterThan(0));

      final open = await OpenOrderRepository(db.db).list();
      if (b.type != BusinessType.warung) expect(open, isNotEmpty);
      for (final o in open) {
        expect(o.lines, isNotEmpty);
        expect(o.info.hasIdentity, isTrue, reason: o.info.describe());
      }
      // Stok tidak pernah minus setelah data contoh.
      final neg = await db.db.rawQuery('SELECT name FROM products WHERE track_stock = 1 AND stock < 0');
      expect(neg, isEmpty);
      await db.db.close();
    });
  }
}
