import 'package:sqflite/sqflite.dart';

import '../../core/utils/business_exception.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/units.dart';
import '../../domain/cart.dart';
import '../../domain/payment_calc.dart';
import '../db/sale_number.dart';
import '../models/sale.dart';
import '../models/stock_movement.dart';

class SaleRepository {
  SaleRepository(this.db);

  final Database db;

  /// Menyimpan transaksi dalam SATU transaksi database:
  /// 1. validasi keranjang & pembayaran
  /// 2. baca stok terkini setiap produk berstok, tolak bila tidak cukup
  /// 3. insert `sales` + `sale_items` (snapshot nama, harga, modal, catatan)
  /// 4. kurangi stok + catat `stock_movements` (hanya produk yang stoknya dilacak)
  /// 5. hapus antrian asalnya (bila ada)
  /// Bila salah satu langkah gagal atau aplikasi tertutup di tengah jalan,
  /// SQLite melakukan rollback sehingga stok dan transaksi tetap konsisten.
  Future<int> checkout({
    required CartState cart,
    required PaymentMethod method,
    required int cashReceived,
    required bool allowNegativeStock,
    String? note,
    DateTime? at,
  }) async {
    if (cart.isEmpty) throw const BusinessException('Keranjang masih kosong.');
    for (final l in cart.lines) {
      if (l.qty <= 0) throw BusinessException('Jumlah ${l.product.name} tidak valid.');
      if (l.unitPrice <= 0) throw BusinessException('Harga ${l.product.name} harus lebih dari Rp0.');
    }
    final total = cart.total;
    if (!PaymentCalc.isSufficient(method, total, cashReceived)) {
      throw BusinessException(
          'Uang yang diterima kurang ${rupiah(PaymentCalc.shortage(method, total, cashReceived))}.');
    }
    final paid = PaymentCalc.effectivePaid(method, total, cashReceived);
    final change = PaymentCalc.change(method, total, cashReceived);
    final when = at ?? DateTime.now();
    final ms = when.millisecondsSinceEpoch;

    return db.transaction((txn) async {
      // Validasi stok & ambil harga modal terkini.
      final costs = <int, int>{};
      final newStock = <int, double>{};
      for (final line in cart.lines) {
        final rows = await txn.query('products',
            columns: ['name', 'stock', 'cost_price', 'is_active', 'track_stock'],
            where: 'id = ?',
            whereArgs: [line.productId]);
        if (rows.isEmpty || (rows.first['is_active'] as num) != 1) {
          throw BusinessException('"${line.product.name}" sudah tidak tersedia.');
        }
        costs[line.productId] = (rows.first['cost_price'] as num).toInt();
        if ((rows.first['track_stock'] as num) != 1) continue;
        final stock = (rows.first['stock'] as num).toDouble();
        final after = roundQty(stock - line.qty);
        if (after < 0 && !allowNegativeStock) {
          throw BusinessException(
              'Stok ${rows.first['name']} tidak cukup (tersisa ${qtyText(stock)} ${line.product.unit}).');
        }
        newStock[line.productId] = after;
      }

      final costTotal = cart.lines.fold<int>(0, (a, l) => a + (costs[l.productId]! * l.qty).round());
      final number = await nextSaleNumber(txn, when);

      final saleId = await txn.insert('sales', {
        'number': number,
        'created_at': ms,
        'items_subtotal': cart.itemsSubtotal,
        'discount_amount': cart.transactionDiscount,
        'total': total,
        'cost_total': costTotal,
        'payment_method': method.code,
        'paid_amount': paid,
        'change_amount': change,
        'status': SaleStatus.completed.code,
        'item_qty': roundQty(cart.totalQty),
        ...cart.info.toRow(),
        'service_amount': cart.serviceAmount,
        'tax_amount': cart.taxAmount,
        'note': (note == null || note.trim().isEmpty) ? null : note.trim(),
      });

      for (final line in cart.lines) {
        await txn.insert('sale_items', {
          'sale_id': saleId,
          'product_id': line.productId,
          'product_name': line.product.name,
          'unit': line.product.unit,
          'qty': line.qty,
          'unit_price': line.unitPrice,
          'original_price': line.product.sellPrice,
          'cost_price': costs[line.productId],
          'discount_amount': line.discountAmount,
          'line_total': line.net,
          'note': line.hasNote ? line.note!.trim() : null,
          'staff_id': line.staffId,
          'staff_name': line.staffName,
          'commission_amount': line.commissionAmount,
        });
        if (!newStock.containsKey(line.productId)) continue; // layanan: tanpa stok
        await txn.update('products', {'stock': newStock[line.productId], 'updated_at': ms},
            where: 'id = ?', whereArgs: [line.productId]);
        await txn.insert('stock_movements', {
          'product_id': line.productId,
          'type': MovementType.sale.code,
          'qty_change': -line.qty,
          'stock_after': newStock[line.productId],
          'note': number,
          'sale_id': saleId,
          'created_at': ms,
        });
      }
      if (cart.openOrderId != null) {
        await txn.delete('open_orders', where: 'id = ?', whereArgs: [cart.openOrderId]);
      }
      return saleId;
    });
  }

  /// Pembatalan transaksi: data TIDAK dihapus. Status menjadi "voided",
  /// alasan & waktu dicatat, stok dikembalikan dengan riwayat stok baru,
  /// dan laporan otomatis tidak menghitung transaksi ini.
  Future<void> voidSale(int saleId, String reason) async {
    final r = reason.trim();
    if (r.isEmpty) throw const BusinessException('Alasan pembatalan wajib diisi.');
    await db.transaction((txn) async {
      final rows = await txn.query('sales', where: 'id = ?', whereArgs: [saleId]);
      if (rows.isEmpty) throw const BusinessException('Transaksi tidak ditemukan.');
      final sale = rows.first;
      if (sale['status'] != SaleStatus.completed.code) {
        throw const BusinessException('Transaksi ini sudah dibatalkan.');
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      await txn.update('sales', {'status': SaleStatus.voided.code, 'void_reason': r, 'voided_at': now},
          where: 'id = ?', whereArgs: [saleId]);

      final items = await txn.query('sale_items', where: 'sale_id = ?', whereArgs: [saleId]);
      for (final item in items) {
        final productId = item['product_id'] as int?;
        if (productId == null) continue;
        final moved = await txn.query('stock_movements',
            columns: ['id'],
            where: 'sale_id = ? AND product_id = ? AND type = ?',
            whereArgs: [saleId, productId, MovementType.sale.code],
            limit: 1);
        if (moved.isEmpty) continue; // layanan tidak punya stok
        final p = await txn.query('products', columns: ['stock'], where: 'id = ?', whereArgs: [productId]);
        if (p.isEmpty) continue;
        final qty = (item['qty'] as num).toDouble();
        final after = roundQty((p.first['stock'] as num).toDouble() + qty);
        await txn.update('products', {'stock': after, 'updated_at': now}, where: 'id = ?', whereArgs: [productId]);
        await txn.insert('stock_movements', {
          'product_id': productId,
          'type': MovementType.voidSale.code,
          'qty_change': qty,
          'stock_after': after,
          'note': 'Batal ${sale['number']}: $r',
          'sale_id': saleId,
          'created_at': now,
        });
      }
    });
  }

  Future<List<Sale>> list(SaleQuery q, {int limit = 500}) async {
    final where = <String>[];
    final args = <Object?>[];
    final text = q.text.trim();
    if (text.isNotEmpty) {
      // Plat dicocokkan tanpa spasi, jadi "b1234xyz" menemukan "B 1234 XYZ".
      where.add(
          "(number LIKE ? OR REPLACE(device_imei, ' ', '') LIKE ? OR customer_phone LIKE ? OR customer_name LIKE ?)");
      args.addAll(['%${text.toUpperCase()}%', '%${text.replaceAll(' ', '').toUpperCase()}%', '%$text%', '%$text%']);
    }
    if (q.start != null) {
      where.add('created_at >= ?');
      args.add(q.start!.millisecondsSinceEpoch);
    }
    if (q.end != null) {
      where.add('created_at < ?');
      args.add(q.end!.millisecondsSinceEpoch);
    }
    if (q.method != null) {
      where.add('payment_method = ?');
      args.add(q.method!.code);
    }
    final rows = await db.query(
      'sales',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'created_at DESC, id DESC',
      limit: limit,
    );
    return rows.map((m) => Sale.fromMap(m)).toList();
  }

  Future<Sale?> get(int id) async {
    final rows = await db.query('sales', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final items = await db.query('sale_items', where: 'sale_id = ?', whereArgs: [id], orderBy: 'id');
    return Sale.fromMap(rows.first, items: items.map(SaleItem.fromMap).toList());
  }

  /// Pelanggan yang pernah dicatat beserta nomor HP-nya (terbaru dulu),
  /// dari transaksi & pesanan berjalan. Satu nomor = satu pelanggan.
  Future<List<SavedCustomer>> savedCustomers() async {
    final rows = await db.rawQuery('''
      SELECT customer_name AS name, customer_phone AS phone, MAX(created_at) AS last, COUNT(*) AS n FROM (
        SELECT customer_name, customer_phone, created_at FROM sales
          WHERE customer_phone IS NOT NULL AND TRIM(customer_phone) <> ''
        UNION ALL
        SELECT customer_name, customer_phone, updated_at FROM open_orders
          WHERE customer_phone IS NOT NULL AND TRIM(customer_phone) <> ''
      ) GROUP BY customer_phone ORDER BY last DESC LIMIT 300
    ''');
    final seen = <String>{};
    final out = <SavedCustomer>[];
    for (final r in rows) {
      final phone = (r['phone'] as String).trim();
      final key = phone.replaceAll(RegExp(r'[^0-9]'), '').replaceFirst(RegExp(r'^(62|0)'), '');
      if (!seen.add(key)) continue;
      final name = (r['name'] as String?)?.trim();
      out.add(SavedCustomer(name: name == null || name.isEmpty ? null : name, phone: phone, visits: (r['n'] as num).toInt()));
    }
    return out;
  }

  /// Menyimpan pelanggan ke transaksi (mis. saat struk dikirim ke nomor baru).
  Future<void> setCustomer(int saleId, {String? name, required String phone}) => db.update(
        'sales',
        {'customer_phone': phone.trim(), if (name != null && name.trim().isNotEmpty) 'customer_name': name.trim()},
        where: 'id = ?',
        whereArgs: [saleId],
      );
}

class SavedCustomer {
  const SavedCustomer({this.name, required this.phone, this.visits = 1});
  final String? name;
  final String phone;
  final int visits;
}
