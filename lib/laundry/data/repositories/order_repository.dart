import 'package:sqflite/sqflite.dart';

import '../../core/utils/business_exception.dart';
import '../../core/utils/date_range.dart';
import '../../domain/pricing.dart';
import '../db/app_database.dart';
import '../models/customer.dart';
import '../models/order.dart';
import 'customer_repository.dart';

/// Filter daftar cucian.
enum OrderFilter {
  active('Semua aktif'),
  received('Antrian'),
  washing('Diproses'),
  ready('Siap diambil'),
  late('Terlambat'),
  unpaid('Belum lunas'),
  done('Diambil'),
  cancelled('Dibatalkan'),
  all('Semua');

  const OrderFilter(this.label);
  final String label;
}

class OrderQuery {
  const OrderQuery({this.filter = OrderFilter.active, this.text = '', this.customerId, this.range, this.limit = 300});

  final OrderFilter filter;
  final String text;
  final int? customerId;
  final DayRange? range;
  final int limit;

  OrderQuery copyWith({OrderFilter? filter, String? text}) => OrderQuery(
      filter: filter ?? this.filter, text: text ?? this.text, customerId: customerId, range: range, limit: limit);

  @override
  bool operator ==(Object other) =>
      other is OrderQuery &&
      other.filter == filter &&
      other.text == text &&
      other.customerId == customerId &&
      other.range == range &&
      other.limit == limit;

  @override
  int get hashCode => Object.hash(filter, text, customerId, range, limit);
}

/// Pembayaran yang diterima saat nota dibuat atau saat pelunasan.
class PaymentInput {
  const PaymentInput({required this.amount, required this.method, this.note = ''});
  final int amount;
  final PaymentMethod method;
  final String note;
}

class NewOrderInput {
  const NewOrderInput({
    required this.customer,
    required this.lines,
    required this.speed,
    required this.dueAt,
    required this.price,
    this.pieceCount,
    this.perfume = '',
    this.note = '',
    this.payment,
    this.receivedAt,
  });

  /// id null → pelanggan baru (atau dicocokkan dengan nomor HP yang sudah ada).
  final Customer customer;
  final List<DraftLine> lines;
  final OrderSpeed speed;
  final DateTime dueAt;
  final PriceBreakdown price;
  final int? pieceCount;
  final String perfume;
  final String note;
  final PaymentInput? payment;

  /// Untuk data contoh; normalnya sekarang.
  final DateTime? receivedAt;
}

/// Jumlah cucian per status untuk chip filter & beranda.
class OrderCounts {
  const OrderCounts({
    this.received = 0,
    this.washing = 0,
    this.ready = 0,
    this.late = 0,
    this.unpaidActive = 0,
    this.dueToday = 0,
    this.waitingLong = 0,
  });

  final int received;
  final int washing;
  final int ready;
  final int late;

  /// Nota aktif yang belum lunas.
  final int unpaidActive;
  final int dueToday;

  /// Siap tapi belum diambil lebih dari batas pengingat.
  final int waitingLong;

  int get active => received + washing + ready;

  int of(OrderFilter f) => switch (f) {
        OrderFilter.active => active,
        OrderFilter.received => received,
        OrderFilter.washing => washing,
        OrderFilter.ready => ready,
        OrderFilter.late => late,
        OrderFilter.unpaid => unpaidActive,
        _ => 0,
      };
}

class OrderRepository {
  OrderRepository(this.db);

  final Database db;
  late final CustomerRepository _customers = CustomerRepository(db);

  // ---------------------------------------------------------------------------
  // Baca
  // ---------------------------------------------------------------------------

  Future<LaundryOrder?> get(int id) async {
    final rows = await db.query('orders', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    final items = await db.query('order_items', where: 'order_id = ?', whereArgs: [id], orderBy: 'id');
    final pays = await db.query('payments', where: 'order_id = ?', whereArgs: [id], orderBy: 'created_at, id');
    return LaundryOrder.fromMap(
      rows.first,
      items: items.map(OrderItem.fromMap).toList(),
      payments: pays.map(Payment.fromMap).toList(),
    );
  }

  Future<List<LaundryOrder>> list(OrderQuery q, {DateTime? now}) async {
    final where = <String>[];
    final args = <Object?>[];
    final nowMs = (now ?? DateTime.now()).millisecondsSinceEpoch;

    switch (q.filter) {
      case OrderFilter.active:
        where.add("status IN ('received','washing','ready')");
      case OrderFilter.received:
        where.add("status = 'received'");
      case OrderFilter.washing:
        where.add("status = 'washing'");
      case OrderFilter.ready:
        where.add("status = 'ready'");
      case OrderFilter.late:
        where.add("status IN ('received','washing') AND due_at < ?");
        args.add(nowMs);
      case OrderFilter.unpaid:
        where.add("status != 'cancelled' AND paid_amount < total");
      case OrderFilter.done:
        where.add("status = 'done'");
      case OrderFilter.cancelled:
        where.add("status = 'cancelled'");
      case OrderFilter.all:
        break;
    }
    final text = q.text.trim();
    if (text.isNotEmpty) {
      final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
      where.add(
          '(number LIKE ? OR customer_name LIKE ?${digits.length >= 4 ? " OR REPLACE(REPLACE(customer_phone,'-',''),' ','') LIKE ?" : ''})');
      args.addAll(
          ['%$text%', '%$text%', if (digits.length >= 4) '%${digits.startsWith('0') ? digits.substring(1) : digits}%']);
    }
    if (q.customerId != null) {
      where.add('customer_id = ?');
      args.add(q.customerId);
    }
    if (q.range != null) {
      where.add('created_at >= ? AND created_at < ?');
      args.addAll([q.range!.start.millisecondsSinceEpoch, q.range!.end.millisecondsSinceEpoch]);
    }

    // Cucian aktif diurutkan menurut tenggat (yang paling mendesak di atas);
    // riwayat diurutkan dari yang terbaru.
    final activeSort =
        {OrderFilter.active, OrderFilter.received, OrderFilter.washing, OrderFilter.late}.contains(q.filter);
    final orderBy = activeSort
        ? 'due_at ASC, id ASC'
        : (q.filter == OrderFilter.ready ? 'ready_at ASC, id ASC' : 'created_at DESC, id DESC');

    final rows = await db.query(
      'orders',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: orderBy,
      limit: q.limit,
    );
    if (rows.isEmpty) return const [];

    final ids = rows.map((r) => r['id'] as int).toList();
    final itemRows = await db.rawQuery(
      'SELECT * FROM order_items WHERE order_id IN (${List.filled(ids.length, '?').join(',')}) ORDER BY id',
      ids,
    );
    final byOrder = <int, List<OrderItem>>{};
    for (final r in itemRows) {
      final item = OrderItem.fromMap(r);
      byOrder.putIfAbsent(item.orderId!, () => []).add(item);
    }
    return rows.map((r) => LaundryOrder.fromMap(r, items: byOrder[r['id'] as int] ?? const [])).toList();
  }

  Future<OrderCounts> counts({required int reminderDays, DateTime? now}) async {
    final n = now ?? DateTime.now();
    final nowMs = n.millisecondsSinceEpoch;
    final today = DayRange.day(n);
    final waitLimit = n.subtract(Duration(days: reminderDays)).millisecondsSinceEpoch;
    final rows = await db.rawQuery('''
      SELECT
        SUM(CASE WHEN status = 'received' THEN 1 ELSE 0 END) AS received,
        SUM(CASE WHEN status = 'washing' THEN 1 ELSE 0 END) AS washing,
        SUM(CASE WHEN status = 'ready' THEN 1 ELSE 0 END) AS ready,
        SUM(CASE WHEN status IN ('received','washing') AND due_at < ? THEN 1 ELSE 0 END) AS late,
        SUM(CASE WHEN status IN ('received','washing') AND due_at >= ? AND due_at < ? THEN 1 ELSE 0 END) AS due_today,
        SUM(CASE WHEN paid_amount < total THEN 1 ELSE 0 END) AS unpaid,
        SUM(CASE WHEN status = 'ready' AND ready_at < ? THEN 1 ELSE 0 END) AS waiting_long
      FROM orders WHERE status IN ('received','washing','ready')
    ''', [nowMs, nowMs, today.end.millisecondsSinceEpoch, waitLimit]);
    final r = rows.first;
    int v(String k) => (r[k] as int?) ?? 0;
    final unpaidAll = await db.rawQuery(
      "SELECT COUNT(*) AS n FROM orders WHERE status != 'cancelled' AND paid_amount < total",
    );
    return OrderCounts(
      received: v('received'),
      washing: v('washing'),
      ready: v('ready'),
      late: v('late'),
      dueToday: v('due_today'),
      unpaidActive: (unpaidAll.first['n'] as int?) ?? 0,
      waitingLong: v('waiting_long'),
    );
  }

  // ---------------------------------------------------------------------------
  // Tulis
  // ---------------------------------------------------------------------------

  Future<int> create(NewOrderInput input) async {
    if (input.lines.isEmpty) throw const BusinessException('Pilih minimal satu layanan.');
    if (input.customer.name.trim().isEmpty) throw const BusinessException('Nama pelanggan wajib diisi.');
    for (final l in input.lines) {
      if (l.qty <= 0) throw BusinessException('Jumlah "${l.service.name}" harus lebih dari 0.');
    }
    final total = input.price.total;
    if (total < 0) throw const BusinessException('Total nota tidak boleh minus.');
    final pay = input.payment;
    if (pay != null && (pay.amount <= 0 || pay.amount > total)) {
      throw const BusinessException('Nominal pembayaran tidak valid.');
    }

    final at = input.receivedAt ?? DateTime.now();
    final ms = at.millisecondsSinceEpoch;

    return db.transaction((txn) async {
      // 1. Pelanggan: pakai yang dipilih, atau cocokkan nomor HP, atau buat baru.
      var c = input.customer;
      int customerId;
      if (c.id != null) {
        customerId = c.id!;
      } else {
        final existing = c.phone.trim().isEmpty ? null : await _customers.findByPhone(txn, c.phone);
        if (existing != null) {
          customerId = existing.id!;
          c = existing;
        } else {
          customerId = await txn.insert('customers', {
            ...c.toMap(),
            'name': c.name.trim(),
            'phone': c.phone.trim(),
            'created_at': ms,
            'updated_at': ms,
          });
        }
      }

      // 2. Nota
      final number = await nextOrderNumber(txn, at);
      final orderId = await txn.insert('orders', {
        'number': number,
        'customer_id': customerId,
        'customer_name': c.name.trim(),
        'customer_phone': c.phone.trim(),
        'created_at': ms,
        'due_at': input.dueAt.millisecondsSinceEpoch,
        'status': OrderStatus.received.code,
        'speed': input.speed.code,
        'subtotal': input.price.subtotal,
        'speed_fee': input.price.speedFee,
        'delivery_fee': input.price.deliveryFee,
        'discount_amount': input.price.discountAmount,
        'total': total,
        'paid_amount': pay?.amount ?? 0,
        'piece_count': input.pieceCount,
        'perfume': input.perfume.trim(),
        'note': input.note.trim(),
        'updated_at': ms,
      });

      // 3. Rincian layanan (snapshot harga)
      for (final l in input.lines) {
        await txn.insert('order_items', l.toItem().toMap(orderId));
      }

      // 4. Pembayaran di muka (lunas / DP)
      if (pay != null) {
        await txn.insert('payments', {
          'order_id': orderId,
          'amount': pay.amount,
          'method': pay.method.code,
          'note': pay.note.isEmpty ? (pay.amount >= total ? 'Lunas saat terima' : 'DP') : pay.note,
          'created_at': ms,
        });
      }
      return orderId;
    });
  }

  Future<LaundryOrder> _require(DatabaseExecutor txn, int id) async {
    final rows = await txn.query('orders', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) throw const BusinessException('Nota tidak ditemukan.');
    return LaundryOrder.fromMap(rows.first);
  }

  Future<void> _insertPayment(DatabaseExecutor txn, LaundryOrder o, PaymentInput p, int atMs) async {
    if (p.amount <= 0) throw const BusinessException('Nominal pembayaran harus lebih dari Rp0.');
    if (p.amount > o.remaining) {
      throw const BusinessException('Pembayaran melebihi sisa tagihan.');
    }
    await txn.insert('payments', {
      'order_id': o.id,
      'amount': p.amount,
      'method': p.method.code,
      'note': p.note,
      'created_at': atMs,
    });
    await txn.rawUpdate(
      'UPDATE orders SET paid_amount = paid_amount + ?, updated_at = ? WHERE id = ?',
      [p.amount, atMs, o.id],
    );
  }

  Future<void> addPayment(int orderId, PaymentInput p) async {
    await db.transaction((txn) async {
      final o = await _require(txn, orderId);
      if (o.status == OrderStatus.cancelled) throw const BusinessException('Nota sudah dibatalkan.');
      await _insertPayment(txn, o, p, DateTime.now().millisecondsSinceEpoch);
    });
  }

  /// Maju satu langkah: Antrian → Diproses → Siap. Penyerahan memakai [pickUp].
  Future<void> advance(int orderId, {DateTime? at}) async {
    await db.transaction((txn) async {
      final o = await _require(txn, orderId);
      final next = o.status.next;
      if (next == null || next == OrderStatus.done) {
        throw const BusinessException('Status nota ini tidak bisa dimajukan.');
      }
      final ms = (at ?? DateTime.now()).millisecondsSinceEpoch;
      await txn.update(
        'orders',
        {
          'status': next.code,
          if (next == OrderStatus.ready) 'ready_at': ms,
          'updated_at': ms,
        },
        where: 'id = ?',
        whereArgs: [orderId],
      );
    });
  }

  /// Serahkan cucian. Bila masih ada sisa tagihan, [payment] melunasi
  /// (seluruhnya atau sebagian). Sisa yang belum dibayar hanya diizinkan bila
  /// [allowDebt] (pelanggan langganan yang bayar belakangan).
  Future<void> pickUp(int orderId, {PaymentInput? payment, bool allowDebt = false, DateTime? at}) async {
    await db.transaction((txn) async {
      var o = await _require(txn, orderId);
      if (o.status == OrderStatus.done) throw const BusinessException('Cucian ini sudah diambil.');
      if (o.status == OrderStatus.cancelled) throw const BusinessException('Nota sudah dibatalkan.');
      final ms = (at ?? DateTime.now()).millisecondsSinceEpoch;
      if (payment != null && payment.amount > 0) {
        await _insertPayment(txn, o, payment, ms);
        o = await _require(txn, orderId);
      }
      if (o.remaining > 0 && !allowDebt) {
        throw const BusinessException('Masih ada sisa tagihan. Lunasi dulu atau pilih "Bayar nanti".');
      }
      await txn.update(
        'orders',
        {
          'status': OrderStatus.done.code,
          'ready_at': o.readyAt?.millisecondsSinceEpoch ?? ms,
          'picked_up_at': ms,
          'updated_at': ms,
        },
        where: 'id = ?',
        whereArgs: [orderId],
      );
    });
  }

  /// Urungkan satu langkah status bila kasir salah ketuk.
  Future<void> revert(int orderId) async {
    await db.transaction((txn) async {
      final o = await _require(txn, orderId);
      final prev = o.status.previous;
      if (prev == null) throw const BusinessException('Status nota ini tidak bisa diurungkan.');
      await txn.update(
        'orders',
        {
          'status': prev.code,
          if (o.status == OrderStatus.ready) 'ready_at': null,
          if (o.status == OrderStatus.done) 'picked_up_at': null,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'id = ?',
        whereArgs: [orderId],
      );
    });
  }

  Future<void> updateDetails(int orderId,
      {DateTime? dueAt, String? note, int? pieceCount, bool clearPieces = false}) async {
    await db.update(
      'orders',
      {
        if (dueAt != null) 'due_at': dueAt.millisecondsSinceEpoch,
        if (note != null) 'note': note.trim(),
        if (pieceCount != null || clearPieces) 'piece_count': pieceCount,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [orderId],
    );
  }

  /// Batalkan nota. Uang yang sudah dibayar dicatat sebagai pengembalian
  /// (nominal negatif) sehingga laporan uang masuk tetap benar.
  Future<void> cancel(int orderId, {required String reason, PaymentMethod refundMethod = PaymentMethod.cash}) async {
    await db.transaction((txn) async {
      final o = await _require(txn, orderId);
      if (o.status == OrderStatus.done) {
        throw const BusinessException('Cucian yang sudah diambil tidak bisa dibatalkan.');
      }
      if (o.status == OrderStatus.cancelled) throw const BusinessException('Nota sudah dibatalkan.');
      final ms = DateTime.now().millisecondsSinceEpoch;
      if (o.paidAmount > 0) {
        await txn.insert('payments', {
          'order_id': orderId,
          'amount': -o.paidAmount,
          'method': refundMethod.code,
          'note': 'Pengembalian dana (nota dibatalkan)',
          'created_at': ms,
        });
      }
      await txn.update(
        'orders',
        {
          'status': OrderStatus.cancelled.code,
          'paid_amount': 0,
          'cancelled_at': ms,
          'cancel_reason': reason.trim(),
          'updated_at': ms,
        },
        where: 'id = ?',
        whereArgs: [orderId],
      );
    });
  }
}
