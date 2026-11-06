import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../core/business/business.dart';

/// Pembungkus database SQLite.
///
/// Aturan konsistensi:
/// - Uang disimpan INTEGER (Rupiah penuh).
/// - Stok & qty disimpan REAL (dibulatkan 3 desimal di aplikasi) untuk satuan kg/liter.
/// - Semua operasi yang mengubah lebih dari satu tabel (checkout, pembatalan,
///   penyesuaian stok, restore) dijalankan di dalam `db.transaction` sehingga
///   bila aplikasi ditutup/crash di tengah jalan, SQLite membatalkan semuanya.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const int schemaVersion = 1;

  /// Satu file database per jenis usaha, jadi berganti usaha tidak mencampur data.
  static String get fileName => 'kasirpro_${Biz.current.type.name}.db';

  static Future<AppDatabase> open({String? path}) async {
    final dbPath = path ?? p.join(await getDatabasesPath(), fileName);
    final db = await openDatabase(
      dbPath,
      version: schemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        final batch = db.batch();
        for (final statement in schemaV1) {
          batch.execute(statement);
        }
        await batch.commit(noResult: true);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // Tempat migrasi skema di versi berikutnya, contoh:
        // if (oldVersion < 2) await db.execute('ALTER TABLE products ADD COLUMN ...');
      },
    );
    return AppDatabase._(db);
  }

  /// Urutan penting untuk delete/restore (anak dulu baru induk).
  static const List<String> tablesChildFirst = [
    'open_orders',
    'stock_movements',
    'sale_items',
    'sales',
    'staff',
    'products',
    'categories',
  ];

  static const List<String> schemaV1 = [
    '''
    CREATE TABLE categories(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL UNIQUE COLLATE NOCASE,
      color INTEGER NOT NULL,
      sort_order INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL
    )
    ''',
    '''
    CREATE TABLE products(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      sku TEXT NOT NULL,
      barcode TEXT,
      category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL,
      cost_price INTEGER NOT NULL CHECK (cost_price >= 0),
      sell_price INTEGER NOT NULL CHECK (sell_price >= 0),
      stock REAL NOT NULL DEFAULT 0,
      unit TEXT NOT NULL,
      min_stock REAL,
      image_path TEXT,
      track_stock INTEGER NOT NULL DEFAULT 1,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    )
    ''',
    'CREATE UNIQUE INDEX idx_products_sku_active ON products(sku) WHERE is_active = 1',
    'CREATE INDEX idx_products_barcode ON products(barcode)',
    'CREATE INDEX idx_products_category ON products(category_id)',
    '''
    CREATE TABLE sales(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      number TEXT NOT NULL UNIQUE,
      created_at INTEGER NOT NULL,
      items_subtotal INTEGER NOT NULL,
      discount_amount INTEGER NOT NULL DEFAULT 0,
      total INTEGER NOT NULL CHECK (total >= 0),
      cost_total INTEGER NOT NULL,
      payment_method TEXT NOT NULL,
      paid_amount INTEGER NOT NULL,
      change_amount INTEGER NOT NULL CHECK (change_amount >= 0),
      status TEXT NOT NULL DEFAULT 'completed',
      item_qty REAL NOT NULL,
      order_type TEXT NOT NULL DEFAULT 'dine_in',
      table_label TEXT,
      vehicle_plate TEXT,
      vehicle_name TEXT,
      odometer INTEGER,
      device_imei TEXT,
      device_name TEXT,
      accessories TEXT,
      complaint TEXT,
      customer_name TEXT,
      customer_phone TEXT,
      service_amount INTEGER NOT NULL DEFAULT 0,
      tax_amount INTEGER NOT NULL DEFAULT 0,
      note TEXT,
      void_reason TEXT,
      voided_at INTEGER
    )
    ''',
    'CREATE INDEX idx_sales_created ON sales(created_at)',
    'CREATE INDEX idx_sales_imei ON sales(device_imei)',
    // Teknisi/karyawan beserta persentase komisi jasanya.
    '''
    CREATE TABLE staff(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      phone TEXT,
      commission_percent REAL NOT NULL DEFAULT 0,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at INTEGER NOT NULL
    )
    ''',
    '''
    CREATE TABLE sale_items(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      sale_id INTEGER NOT NULL REFERENCES sales(id) ON DELETE CASCADE,
      product_id INTEGER REFERENCES products(id),
      product_name TEXT NOT NULL,
      unit TEXT NOT NULL,
      qty REAL NOT NULL CHECK (qty > 0),
      unit_price INTEGER NOT NULL,
      original_price INTEGER NOT NULL,
      cost_price INTEGER NOT NULL,
      discount_amount INTEGER NOT NULL DEFAULT 0,
      line_total INTEGER NOT NULL,
      note TEXT,
      staff_id INTEGER REFERENCES staff(id),
      staff_name TEXT,
      commission_amount INTEGER NOT NULL DEFAULT 0
    )
    ''',
    'CREATE INDEX idx_sale_items_sale ON sale_items(sale_id)',
    'CREATE INDEX idx_sale_items_product ON sale_items(product_id)',
    'CREATE INDEX idx_sale_items_staff ON sale_items(staff_id)',
    '''
    CREATE TABLE stock_movements(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      product_id INTEGER NOT NULL REFERENCES products(id),
      type TEXT NOT NULL,
      qty_change REAL NOT NULL,
      stock_after REAL NOT NULL,
      note TEXT,
      sale_id INTEGER REFERENCES sales(id),
      created_at INTEGER NOT NULL
    )
    ''',
    'CREATE INDEX idx_movements_product ON stock_movements(product_id, created_at)',
    'CREATE INDEX idx_movements_created ON stock_movements(created_at)',
    // Servis berjalan: perangkat yang sedang diservis dan belum dibayar.
    // Isi keranjang disimpan sebagai JSON.
    '''
    CREATE TABLE open_orders(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      order_type TEXT NOT NULL DEFAULT 'dine_in',
      table_label TEXT,
      vehicle_plate TEXT,
      vehicle_name TEXT,
      odometer INTEGER,
      device_imei TEXT,
      device_name TEXT,
      accessories TEXT,
      complaint TEXT,
      customer_name TEXT,
      customer_phone TEXT,
      staff_id INTEGER,
      payload TEXT NOT NULL,
      total INTEGER NOT NULL,
      item_qty REAL NOT NULL,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    )
    ''',
  ];

  Future<bool> hasAnyProduct() async {
    final rows = await db.rawQuery('SELECT 1 FROM products LIMIT 1');
    return rows.isNotEmpty;
  }

  /// Menghapus semua data bisnis (dipakai "Hapus semua data" & sebelum restore).
  static Future<void> wipe(DatabaseExecutor txn) async {
    for (final table in tablesChildFirst) {
      await txn.delete(table);
    }
    await txn.rawDelete(
      "DELETE FROM sqlite_sequence WHERE name IN ('open_orders','stock_movements','sale_items','sales','staff','products','categories')",
    );
  }
}
