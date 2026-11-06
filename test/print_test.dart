import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:kasirpro/core/business/business.dart';
import 'package:kasirpro/core/print/thermal_printer.dart';
import 'package:kasirpro/data/db/app_database.dart';
import 'package:kasirpro/data/db/demo_seeder.dart';
import 'package:kasirpro/data/models/store_settings.dart';
import 'package:kasirpro/data/repositories/sale_repository.dart';
import 'package:kasirpro/domain/receipt.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    Intl.defaultLocale = 'id_ID';
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  tearDown(() => Biz.current = Businesses.warung);

  test('ESC/POS: huruf non-ASCII diganti, diawali init dan diakhiri potong kertas', () {
    expect(EscPos.ascii('Dine-in · Meja 3 — “ok” ×2'), 'Dine-in - Meja 3 - "ok" x2');
    final bytes = EscPos.document('TOKO\nTOTAL  10.000');
    expect(bytes.take(2), [0x1B, 0x40]);
    expect(bytes.sublist(bytes.length - 4), [0x1D, 0x56, 0x42, 0x00]);
    expect(bytes.every((b) => b >= 0 && b < 256), isTrue);
  });

  test('struk 80 mm memakai 48 kolom, lalu kembali ke 32', () async {
    Biz.current = Businesses.kafe;
    SharedPreferences.setMockInitialValues({});
    final db = await AppDatabase.open(path: inMemoryDatabasePath);
    await DemoSeeder(db.db, await SharedPreferences.getInstance()).seedIfFirstRun();
    final repo = SaleRepository(db.db);
    final first = (await db.db.query('sales', limit: 1)).first;
    final sale = (await repo.get(first['id'] as int))!;
    final store = StoreSettings.defaults();

    final wide = ReceiptBuilder.withWidth(48, () => ReceiptBuilder.build(sale, store));
    expect(wide.split('\n').any((l) => l == '-' * 48), isTrue);
    expect(wide.split('\n').every((l) => l.length <= 48), isTrue);
    final narrow = ReceiptBuilder.build(sale, store);
    expect(narrow.split('\n').every((l) => l.length <= 32), isTrue);

    // Pelanggan tersimpan: nomor yang sama (0812 / +62812) dihitung satu.
    await repo.setCustomer(sale.id, name: 'Budi', phone: '0812-1111-2222');
    final other = (await db.db.query('sales', limit: 1, offset: 1)).first['id'] as int;
    await repo.setCustomer(other, phone: '+62 812 1111 2222');
    final saved = await repo.savedCustomers();
    expect(saved.where((c) => c.phone.replaceAll(RegExp(r'[^0-9]'), '').endsWith('81211112222')).length, 1);
    await db.db.close();
  });
}
