import 'package:sqflite/sqflite.dart';

import '../../core/business/business.dart';
import '../../core/utils/business_exception.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/units.dart';
import '../models/stock_movement.dart';

class StockRepository {
  StockRepository(this.db);

  final Database db;

  /// Penyesuaian stok manual (barang masuk, barang keluar, stok opname).
  /// Dijalankan atomik: baca stok → validasi → update produk → catat riwayat.
  Future<double> adjust({
    required int productId,
    required StockAdjustMode mode,
    required double qty,
    required String reason,
    required bool allowNegative,
  }) async {
    final note = reason.trim();
    if (note.isEmpty) throw const BusinessException('Alasan/keterangan wajib diisi.');
    if (qty < 0) throw const BusinessException('Jumlah tidak boleh negatif.');
    if (mode != StockAdjustMode.opname && qty <= 0) {
      throw const BusinessException('Jumlah harus lebih dari 0.');
    }

    return db.transaction((txn) async {
      final rows = await txn.query('products',
          columns: ['stock', 'unit', 'name'], where: 'id = ? AND is_active = 1', whereArgs: [productId]);
      if (rows.isEmpty) throw BusinessException('${biz.itemNoun.capitalized} tidak ditemukan.');
      final current = (rows.first['stock'] as num).toDouble();
      final unit = rows.first['unit'] as String;
      if (!Units.allowsDecimal(unit) && qty != qty.roundToDouble()) {
        throw BusinessException('Jumlah untuk satuan $unit harus bilangan bulat.');
      }

      final next = roundQty(switch (mode) {
        StockAdjustMode.inbound => current + qty,
        StockAdjustMode.outbound => current - qty,
        StockAdjustMode.opname => qty,
      });
      if (next < 0 && !allowNegative) {
        throw BusinessException('Stok tidak cukup. Stok saat ini ${qtyText(current)} $unit.');
      }
      final change = roundQty(next - current);
      if (change == 0) throw const BusinessException('Tidak ada perubahan stok.');

      final now = DateTime.now().millisecondsSinceEpoch;
      await txn.update('products', {'stock': next, 'updated_at': now}, where: 'id = ?', whereArgs: [productId]);
      await txn.insert('stock_movements', {
        'product_id': productId,
        'type': switch (mode) {
          StockAdjustMode.inbound => MovementType.inbound.code,
          StockAdjustMode.outbound => MovementType.outbound.code,
          StockAdjustMode.opname => MovementType.opname.code,
        },
        'qty_change': change,
        'stock_after': next,
        'note': note,
        'sale_id': null,
        'created_at': now,
      });
      return next;
    });
  }

  Future<List<StockMovement>> movements({int? productId, int limit = 300}) async {
    final rows = await db.rawQuery('''
      SELECT m.*, p.name AS product_name, p.unit AS unit
      FROM stock_movements m JOIN products p ON p.id = m.product_id
      ${productId == null ? '' : 'WHERE m.product_id = ?'}
      ORDER BY m.created_at DESC, m.id DESC
      LIMIT ?
    ''', [if (productId != null) productId, limit]);
    return rows.map(StockMovement.fromMap).toList();
  }
}
