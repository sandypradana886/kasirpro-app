import 'package:sqflite/sqflite.dart';

import '../../core/utils/business_exception.dart';
import '../../core/utils/units.dart';
import '../../domain/cart.dart';
import '../../core/business/business.dart';
import '../models/order.dart';

/// Transaksi tersimpan (open bill / antrian / servis berjalan) yang belum dibayar.
/// Tidak mengurangi stok — stok baru berkurang saat dibayar.
/// Tidak mengurangi stok — stok baru berkurang saat transaksi dibayar.
class OpenOrderRepository {
  OpenOrderRepository(this.db);

  final Database db;

  Future<List<OpenOrder>> list() async {
    final rows = await db.query('open_orders', orderBy: 'created_at ASC, id ASC');
    return rows.map(OpenOrder.fromMap).toList();
  }

  Future<int> count() async {
    final rows = await db.rawQuery('SELECT COUNT(*) AS n FROM open_orders');
    return (rows.first['n'] as num).toInt();
  }

  /// Menyimpan keranjang sebagai servis berjalan (memperbarui bila berasal dari sana). Mengembalikan id.
  Future<int> save(CartState cart) async {
    if (cart.isEmpty) throw const BusinessException('Belum ada item dipilih.');
    if (!cart.info.hasIdentity) {
      throw const BusinessException('Isi identitas transaksi (meja, plat, HP, atau nama pelanggan) agar mudah dicari.');
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final payload = OpenOrder.encodePayload([
      for (final l in cart.lines)
        OpenOrderLine(
          productId: l.productId,
          name: l.product.name,
          qty: l.qty,
          unitPrice: l.unitPrice,
          discount: l.discount,
          note: l.hasNote ? l.note!.trim() : null,
          staffId: l.staffId,
        ),
    ], cart.discount, staffName: cart.info.staffName);
    final row = {
      ...cart.info.toRow(),
      'staff_id': cart.info.staffId,
      'payload': payload,
      'total': cart.total,
      'item_qty': roundQty(cart.totalQty),
      'updated_at': now,
    };
    final table = cart.info.table;
    if (Biz.current.orderType && table != null) {
      final clash = await db.query('open_orders',
          columns: ['id'],
          where: 'table_label = ? COLLATE NOCASE AND order_type = ? AND id != ?',
          whereArgs: [table, OrderType.dineIn.code, cart.openOrderId ?? -1],
          limit: 1);
      if (clash.isNotEmpty) {
        throw BusinessException('Meja $table sudah punya pesanan tersimpan. Buka pesanan itu untuk menambah menu.');
      }
    }
    final plate = cart.info.plate;
    if (plate != null) {
      final clash = await db.query('open_orders',
          columns: ['id'],
          where: "REPLACE(vehicle_plate, ' ', '') = ? AND id != ?",
          whereArgs: [plate.replaceAll(' ', ''), cart.openOrderId ?? -1],
          limit: 1);
      if (clash.isNotEmpty) {
        throw BusinessException('$plate sudah punya servis berjalan. Buka servis itu untuk menambah item.');
      }
    }
    if (cart.openOrderId != null) {
      final n = await db.update('open_orders', row, where: 'id = ?', whereArgs: [cart.openOrderId]);
      if (n > 0) return cart.openOrderId!;
    }
    return db.insert('open_orders', {...row, 'created_at': now});
  }

  Future<void> delete(int id) => db.delete('open_orders', where: 'id = ?', whereArgs: [id]);
}
