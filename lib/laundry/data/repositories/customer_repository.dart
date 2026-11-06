import 'package:sqflite/sqflite.dart';

import '../../core/utils/business_exception.dart';
import '../../core/utils/phone.dart';
import '../models/customer.dart';

class CustomerRepository {
  CustomerRepository(this.db);

  final Database db;

  // SUM(CASE ...) dipakai (bukan FILTER) agar jalan di SQLite Android lama.
  static const _summarySelect = '''
    SELECT c.*,
      COALESCE(SUM(CASE WHEN o.status != 'cancelled' THEN 1 ELSE 0 END), 0) AS order_count,
      COALESCE(SUM(CASE WHEN o.status != 'cancelled' THEN o.total ELSE 0 END), 0) AS total_spent,
      COALESCE(SUM(CASE WHEN o.status = 'done' AND o.total > o.paid_amount
                        THEN o.total - o.paid_amount ELSE 0 END), 0) AS outstanding,
      COALESCE(SUM(CASE WHEN o.status IN ('received','washing','ready') THEN 1 ELSE 0 END), 0) AS active_orders,
      MAX(o.created_at) AS last_order_at
    FROM customers c
    LEFT JOIN orders o ON o.customer_id = c.id
  ''';

  static const _digitsExpr = "REPLACE(REPLACE(REPLACE(REPLACE(c.phone, '-', ''), ' ', ''), '+', ''), '.', '')";

  /// Cari nama atau nomor HP. Kosong = pelanggan terbaru.
  Future<List<CustomerSummary>> search(String text, {int limit = 100, bool withDebtOnly = false}) async {
    final q = text.trim();
    final where = <String>[];
    final args = <Object?>[];
    if (q.isNotEmpty) {
      final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
      if (digits.length >= 3) {
        // 0812... dan 62812... sama-sama cocok.
        final local =
            digits.startsWith('62') ? digits.substring(2) : (digits.startsWith('0') ? digits.substring(1) : digits);
        where.add('(c.name LIKE ? OR $_digitsExpr LIKE ?)');
        args.addAll(['%$q%', '%$local%']);
      } else {
        where.add('c.name LIKE ?');
        args.add('%$q%');
      }
    }
    final rows = await db.rawQuery(
      '$_summarySelect ${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'} '
      'GROUP BY c.id ${withDebtOnly ? 'HAVING outstanding > 0' : ''} '
      'ORDER BY last_order_at IS NULL, last_order_at DESC, c.name COLLATE NOCASE LIMIT ?',
      [...args, limit],
    );
    return rows.map(CustomerSummary.fromMap).toList();
  }

  Future<CustomerSummary?> summary(int id) async {
    final rows = await db.rawQuery('$_summarySelect WHERE c.id = ? GROUP BY c.id', [id]);
    return rows.isEmpty ? null : CustomerSummary.fromMap(rows.first);
  }

  /// Mencari pelanggan dengan nomor HP yang sama (format apa pun).
  Future<Customer?> findByPhone(DatabaseExecutor exec, String phone) async {
    final wa = waNumber(phone);
    if (wa == null) return null;
    final local = wa.substring(2);
    final rows = await exec.rawQuery(
      'SELECT c.* FROM customers c WHERE $_digitsExpr IN (?, ?, ?) LIMIT 1',
      [wa, '0$local', local],
    );
    return rows.isEmpty ? null : Customer.fromMap(rows.first);
  }

  Future<int> save(Customer c) async {
    if (c.name.trim().isEmpty) throw const BusinessException('Nama pelanggan wajib diisi.');
    final now = DateTime.now().millisecondsSinceEpoch;
    if (c.phone.trim().isNotEmpty) {
      final dup = await findByPhone(db, c.phone);
      if (dup != null && dup.id != c.id) {
        throw BusinessException('Nomor ini sudah dipakai pelanggan "${dup.name}".');
      }
    }
    final map = {...c.toMap(), 'name': c.name.trim(), 'phone': c.phone.trim(), 'updated_at': now};
    if (c.id == null) return db.insert('customers', {...map, 'created_at': now});
    await db.transaction((txn) async {
      await txn.update('customers', map, where: 'id = ?', whereArgs: [c.id]);
      // Nama & nomor di nota yang masih berjalan ikut diperbarui agar
      // pesan WhatsApp terkirim ke nomor yang benar.
      await txn.update(
        'orders',
        {'customer_name': c.name.trim(), 'customer_phone': c.phone.trim()},
        where: "customer_id = ? AND status IN ('received','washing','ready')",
        whereArgs: [c.id],
      );
    });
    return c.id!;
  }

  /// Hanya pelanggan tanpa nota yang boleh dihapus.
  Future<void> delete(int id) async {
    final used = await db.rawQuery('SELECT 1 FROM orders WHERE customer_id = ? LIMIT 1', [id]);
    if (used.isNotEmpty) {
      throw const BusinessException('Pelanggan ini sudah punya riwayat nota sehingga tidak bisa dihapus.');
    }
    await db.delete('customers', where: 'id = ?', whereArgs: [id]);
  }
}
