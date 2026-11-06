import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:kasirpro/core/business/business.dart';
import 'package:kasirpro/core/sync/cloud_sync.dart';
import 'package:kasirpro/core/sync/sync_engine.dart';
import 'package:kasirpro/data/db/app_database.dart';
import 'package:kasirpro/data/db/demo_seeder.dart';
import 'package:kasirpro/laundry/data/db/app_database.dart' as laundry;
import 'package:kasirpro/laundry/data/db/demo_seeder.dart' as laundry_seed;
import 'package:kasirpro/laundry/data/repositories/settings_repository.dart' as laundry_settings;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Backup Google Drive tanpa jaringan: catatan perubahan, delta, snapshot,
/// dan pemulihan ke database kosong (seolah HP baru).
void main() {
  late Directory dir;
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    Intl.defaultLocale = 'id_ID';
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  setUp(() async => dir = await Directory.systemTemp.createTemp('kp_sync'));
  tearDown(() async {
    Biz.current = Businesses.warung;
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  });

  Future<Map<String, int>> counts(Database db, SyncSpec spec) async => {
        for (final t in spec.tablesParentFirst)
          t: ((await db.rawQuery('SELECT COUNT(*) AS n FROM $t')).first['n'] as num).toInt(),
      };

  test('kasir: snapshot + delta dipulihkan sama persis', () async {
    Biz.current = Businesses.kafe;
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final spec = SyncSpecs.pos('kafe');

    final a = await AppDatabase.open(path: '${dir.path}/a.db');
    await DemoSeeder(a.db, prefs).seedIfFirstRun();
    await ChangeTracker.ensure(a.db, spec.tablesParentFirst);
    await ChangeTracker.ensure(a.db, spec.tablesParentFirst); // aman dipanggil ulang
    final engine = SyncEngine(a.db, spec);

    // Snapshot awal.
    final snap = SyncPayload(
      kind: 'snap', business: 'kafe', device: 'aaaa', createdAt: DateTime.now(),
      tables: await engine.readAll(), settings: '{"storeName":"Kopi A"}',
    );
    await engine.clearChanges(1 << 40);
    expect(await ChangeTracker.pendingCount(a.db), 0);

    // Perubahan: ubah harga, tambah produk, hapus satu transaksi (anak ikut terhapus).
    final firstProduct = (await a.db.query('products', limit: 1)).first;
    await a.db.update('products', {'sell_price': 99999}, where: 'id = ?', whereArgs: [firstProduct['id']]);
    final now = DateTime.now().millisecondsSinceEpoch;
    await a.db.insert('products', {
      'name': 'Produk baru', 'sku': 'NEW-1', 'cost_price': 1000, 'sell_price': 2000, 'stock': 5,
      'unit': 'pcs', 'track_stock': 1, 'is_active': 1, 'created_at': now, 'updated_at': now,
    });
    final sale = (await a.db.query('sales', limit: 1, orderBy: 'id')).first;
    await a.db.delete('stock_movements', where: 'sale_id = ?', whereArgs: [sale['id']]);
    await a.db.delete('sales', where: 'id = ?', whereArgs: [sale['id']]);
    expect(await ChangeTracker.pendingCount(a.db), greaterThan(2));

    final (up, del, seq) = await engine.readChanges();
    expect(up['products']!.length, 2);
    expect(del['sales'], [sale['id']]);
    expect(del['sale_items'], isNotEmpty, reason: 'ON DELETE CASCADE ikut tercatat');
    final delta = SyncPayload(
      kind: 'delta', business: 'kafe', device: 'aaaa', createdAt: DateTime.now(), tables: up, deletes: del,
    );
    await engine.clearChanges(seq);
    expect(await ChangeTracker.pendingCount(a.db), 0);

    // Lewat gzip/JSON seperti di Google Drive.
    final snap2 = SyncPayload.decode(snap.encode());
    final delta2 = SyncPayload.decode(delta.encode());
    expect(snap2.settings, '{"storeName":"Kopi A"}');
    expect(delta2.rowCount, delta.rowCount);

    // HP baru dengan data contoh lain: dipulihkan menjadi persis sama.
    final b = await AppDatabase.open(path: '${dir.path}/b.db');
    SharedPreferences.setMockInitialValues({});
    await DemoSeeder(b.db, await SharedPreferences.getInstance()).seedIfFirstRun();
    await SyncEngine(b.db, spec).restore(snap2, [delta2]);
    expect(await counts(b.db, spec), await counts(a.db, spec));
    final restored = await b.db.query('products', where: 'id = ?', whereArgs: [firstProduct['id']]);
    expect(restored.single['sell_price'], 99999);
    expect(await ChangeTracker.pendingCount(b.db), 0, reason: 'pemulihan tidak dicatat sebagai perubahan lokal');

    // Setelah dipulihkan, perubahan baru kembali tercatat.
    await b.db.update('products', {'stock': 1}, where: 'id = ?', whereArgs: [firstProduct['id']]);
    expect(await ChangeTracker.pendingCount(b.db), 1);

    // Integritas foreign key tetap utuh.
    expect(await b.db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    await a.db.close();
    await b.db.close();
  });

  test('laundry: snapshot dipulihkan', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    const spec = SyncSpecs.laundry;
    final a = await laundry.AppDatabase.open(path: '${dir.path}/la.db');
    await laundry_seed.DemoSeeder(a.db, prefs).seedIfFirstRun(laundry_settings.SettingsRepository(prefs).load());
    await ChangeTracker.ensure(a.db, spec.tablesParentFirst);
    final snap = SyncPayload.decode(SyncPayload(
      kind: 'snap', business: 'laundry', device: 'aaaa', createdAt: DateTime.now(),
      tables: await SyncEngine(a.db, spec).readAll(),
    ).encode());

    final b = await laundry.AppDatabase.open(path: '${dir.path}/lb.db');
    await SyncEngine(b.db, spec).restore(snap, const []);
    expect(await counts(b.db, spec), await counts(a.db, spec));
    expect((await counts(b.db, spec))['orders'], greaterThan(0));
    expect(await b.db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    await a.db.close();
    await b.db.close();
  });
}
