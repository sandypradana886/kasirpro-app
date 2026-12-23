import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../../core/utils/number_code.dart';

/// Pembungkus database SQLite.
///
/// Aturan konsistensi:
/// - Uang disimpan INTEGER (Rupiah penuh).
/// - Berat/jumlah disimpan REAL (dibulatkan 2 desimal di aplikasi).
/// - `orders.paid_amount` selalu = SUM(payments.amount) untuk nota tersebut;
///   keduanya diubah di dalam `db.transaction` yang sama.
/// - Nota tidak pernah dihapus: pembatalan mengubah status dan mencatat refund.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const int schemaVersion = 1;
  static const String fileName = 'kasirpro_laundry.db';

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
        // Tempat migrasi skema di versi berikutnya.
      },
    );
    return AppDatabase._(db);
  }

  /// Tabel transaksi (anak dulu). Layanan tidak termasuk karena itu daftar harga,
  /// bukan data transaksi.
  static const List<String> transactionTablesChildFirst = [
    'payments',
    'order_items',
    'orders',
    'customers',
    'expenses',
  ];

  static const List<String> schemaV1 = [
    '''
    CREATE TABLE services(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      unit TEXT NOT NULL,
      price INTEGER NOT NULL CHECK (price >= 0),
      duration_hours INTEGER NOT NULL CHECK (duration_hours > 0),
      min_qty REAL NOT NULL DEFAULT 0,
      is_active INTEGER NOT NULL DEFAULT 1,
      sort_order INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    )
    ''',
    '''
    CREATE TABLE customers(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      phone TEXT NOT NULL DEFAULT '',
      address TEXT NOT NULL DEFAULT '',
      note TEXT NOT NULL DEFAULT '',
      created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL
    )
    ''',
    'CREATE INDEX idx_customers_phone ON customers(phone)',
    'CREATE INDEX idx_customers_name ON customers(name COLLATE NOCASE)',
    '''
    CREATE TABLE orders(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      number TEXT NOT NULL UNIQUE,
      customer_id INTEGER REFERENCES customers(id) ON DELETE SET NULL,
      customer_name TEXT NOT NULL,
      customer_phone TEXT NOT NULL DEFAULT '',
      created_at INTEGER NOT NULL,
      due_at INTEGER NOT NULL,
      status TEXT NOT NULL DEFAULT 'received',
      speed TEXT NOT NULL DEFAULT 'regular',
      subtotal INTEGER NOT NULL,
      speed_fee INTEGER NOT NULL DEFAULT 0,
      delivery_fee INTEGER NOT NULL DEFAULT 0,
      discount_amount INTEGER NOT NULL DEFAULT 0,
      total INTEGER NOT NULL CHECK (total >= 0),
      paid_amount INTEGER NOT NULL DEFAULT 0,
      piece_count INTEGER,
      perfume TEXT NOT NULL DEFAULT '',
      note TEXT NOT NULL DEFAULT '',
      ready_at INTEGER,
      picked_up_at INTEGER,
      cancelled_at INTEGER,
      cancel_reason TEXT,
      updated_at INTEGER NOT NULL
    )
    ''',
    'CREATE INDEX idx_orders_created ON orders(created_at)',
    'CREATE INDEX idx_orders_status ON orders(status, due_at)',
    'CREATE INDEX idx_orders_customer ON orders(customer_id)',
    '''
    CREATE TABLE order_items(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      order_id INTEGER NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
      service_id INTEGER REFERENCES services(id) ON DELETE SET NULL,
      service_name TEXT NOT NULL,
      unit TEXT NOT NULL,
      qty REAL NOT NULL CHECK (qty > 0),
      charged_qty REAL NOT NULL,
      unit_price INTEGER NOT NULL,
      line_total INTEGER NOT NULL,
      note TEXT NOT NULL DEFAULT ''
    )
    ''',
    'CREATE INDEX idx_items_order ON order_items(order_id)',
    '''
    CREATE TABLE payments(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      order_id INTEGER NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
      amount INTEGER NOT NULL,
      method TEXT NOT NULL,
      note TEXT NOT NULL DEFAULT '',
      created_at INTEGER NOT NULL
    )
    ''',
    'CREATE INDEX idx_payments_order ON payments(order_id)',
    'CREATE INDEX idx_payments_created ON payments(created_at)',
    '''
    CREATE TABLE expenses(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      category TEXT NOT NULL,
      amount INTEGER NOT NULL CHECK (amount > 0),
      note TEXT NOT NULL DEFAULT '',
      spent_at INTEGER NOT NULL,
      created_at INTEGER NOT NULL
    )
    ''',
    'CREATE INDEX idx_expenses_spent ON expenses(spent_at)',
  ];

  /// Menghapus semua data transaksi (pelanggan, nota, pembayaran, pengeluaran).
  /// Daftar layanan & harga tetap.
  static Future<void> wipeTransactions(DatabaseExecutor txn) async {
    for (final table in transactionTablesChildFirst) {
      await txn.delete(table);
    }
    await txn.rawDelete(
      "DELETE FROM sqlite_sequence WHERE name IN ('payments','order_items','orders','customers','expenses')",
    );
  }
}

/// Format nomor nota: LD-yyMMdd-NNN (urut per hari) — pendek agar mudah
/// ditulis di label kantong cucian.
String orderNumberPrefix(DateTime at) => 'LD-${DateFormat('yyMMdd').format(at)}-${NumberCode.prefix}';

String formatOrderNumber(DateTime at, int sequence) => '${orderNumberPrefix(at)}${sequence.toString().padLeft(3, '0')}';

/// Dipanggil di dalam transaksi yang sama dengan INSERT nota.
Future<String> nextOrderNumber(DatabaseExecutor txn, DateTime at) async {
  final prefix = orderNumberPrefix(at);
  final rows = await txn.rawQuery(
    'SELECT number FROM orders WHERE number GLOB ? ORDER BY length(number) DESC, number DESC LIMIT 1',
    ['$prefix[0-9]*'],
  );
  var next = 1;
  if (rows.isNotEmpty) {
    final last = rows.first['number'] as String;
    next = (int.tryParse(RegExp(r'^\d+').stringMatch(last.substring(prefix.length)) ?? '') ?? 0) + 1;
  }
  return formatOrderNumber(at, next);
}
