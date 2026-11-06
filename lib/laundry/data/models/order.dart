// Nota laundry. Diberi nama `LaundryOrder` agar tidak bentrok dengan
// istilah umum "order" di paket lain.

import 'service.dart';

/// Alur cucian: Antrian → Diproses → Siap diambil → Diambil.
/// Dibatalkan bisa terjadi dari status mana pun sebelum diambil.
enum OrderStatus {
  received('received', 'Antrian'),
  washing('washing', 'Diproses'),
  ready('ready', 'Siap diambil'),
  done('done', 'Diambil'),
  cancelled('cancelled', 'Dibatalkan');

  const OrderStatus(this.code, this.label);
  final String code;
  final String label;

  static OrderStatus fromCode(String? c) =>
      OrderStatus.values.firstWhere((s) => s.code == c, orElse: () => OrderStatus.received);

  /// Masih di laundry (belum diambil, tidak dibatalkan).
  bool get isActive => this == received || this == washing || this == ready;

  /// Langkah berikutnya untuk tombol utama. null bila sudah final.
  OrderStatus? get next => switch (this) {
        received => washing,
        washing => ready,
        ready => done,
        _ => null,
      };

  /// Langkah sebelumnya untuk "urungkan status" bila salah ketuk.
  OrderStatus? get previous => switch (this) {
        washing => received,
        ready => washing,
        done => ready,
        _ => null,
      };

  /// Label tombol untuk maju ke status ini.
  String get actionLabel => switch (this) {
        washing => 'Mulai proses',
        ready => 'Tandai siap diambil',
        done => 'Serahkan ke pelanggan',
        _ => label,
      };
}

/// Kecepatan layanan. Kilat & express dikenai biaya tambahan (persen)
/// dan memakai durasi tetap dari Pengaturan.
enum OrderSpeed {
  regular('regular', 'Reguler'),
  kilat('kilat', 'Kilat'),
  express('express', 'Express');

  const OrderSpeed(this.code, this.label);
  final String code;
  final String label;

  static OrderSpeed fromCode(String? c) =>
      OrderSpeed.values.firstWhere((s) => s.code == c, orElse: () => OrderSpeed.regular);
}

enum PaymentMethod {
  cash('cash', 'Tunai'),
  transfer('transfer', 'Transfer'),
  qris('qris', 'QRIS');

  const PaymentMethod(this.code, this.label);
  final String code;
  final String label;

  static PaymentMethod fromCode(String? c) =>
      PaymentMethod.values.firstWhere((m) => m.code == c, orElse: () => PaymentMethod.cash);
}

enum PaymentStatus {
  unpaid('Belum bayar'),
  partial('DP'),
  paid('Lunas');

  const PaymentStatus(this.label);
  final String label;
}

class OrderItem {
  const OrderItem({
    this.id,
    this.orderId,
    this.serviceId,
    required this.serviceName,
    required this.unit,
    required this.qty,
    required this.chargedQty,
    required this.unitPrice,
    required this.lineTotal,
    this.note = '',
  });

  final int? id;
  final int? orderId;
  final int? serviceId;

  /// Snapshot nama & harga saat nota dibuat — mengubah layanan
  /// tidak mengubah nota lama.
  final String serviceName;
  final ServiceUnit unit;

  /// Berat/jumlah sebenarnya.
  final double qty;

  /// Yang ditagih (setelah minimal, mis. 2,4 kg ditagih 3 kg).
  final double chargedQty;
  final int unitPrice;
  final int lineTotal;
  final String note;

  bool get hasMinimumApplied => chargedQty > qty;

  Map<String, Object?> toMap(int orderId) => {
        'order_id': orderId,
        'service_id': serviceId,
        'service_name': serviceName,
        'unit': unit.code,
        'qty': qty,
        'charged_qty': chargedQty,
        'unit_price': unitPrice,
        'line_total': lineTotal,
        'note': note,
      };

  factory OrderItem.fromMap(Map<String, Object?> m) => OrderItem(
        id: m['id'] as int,
        orderId: m['order_id'] as int,
        serviceId: m['service_id'] as int?,
        serviceName: m['service_name'] as String,
        unit: ServiceUnit.fromCode(m['unit'] as String?),
        qty: (m['qty'] as num).toDouble(),
        chargedQty: (m['charged_qty'] as num).toDouble(),
        unitPrice: m['unit_price'] as int,
        lineTotal: m['line_total'] as int,
        note: m['note'] as String? ?? '',
      );
}

/// Satu pembayaran. Pengembalian dana (refund) dicatat sebagai nominal negatif
/// sehingga laporan uang masuk tetap seimbang.
class Payment {
  const Payment({
    this.id,
    required this.orderId,
    required this.amount,
    required this.method,
    required this.createdAt,
    this.note = '',
  });

  final int? id;
  final int orderId;
  final int amount;
  final PaymentMethod method;
  final DateTime createdAt;
  final String note;

  bool get isRefund => amount < 0;

  factory Payment.fromMap(Map<String, Object?> m) => Payment(
        id: m['id'] as int,
        orderId: m['order_id'] as int,
        amount: m['amount'] as int,
        method: PaymentMethod.fromCode(m['method'] as String?),
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['created_at'] as int),
        note: m['note'] as String? ?? '',
      );
}

class LaundryOrder {
  const LaundryOrder({
    required this.id,
    required this.number,
    this.customerId,
    required this.customerName,
    this.customerPhone = '',
    required this.createdAt,
    required this.dueAt,
    required this.status,
    required this.speed,
    required this.subtotal,
    this.speedFee = 0,
    this.deliveryFee = 0,
    this.discountAmount = 0,
    required this.total,
    this.paidAmount = 0,
    this.pieceCount,
    this.perfume = '',
    this.note = '',
    this.readyAt,
    this.pickedUpAt,
    this.cancelledAt,
    this.cancelReason,
    this.items = const [],
    this.payments = const [],
  });

  final int id;
  final String number;
  final int? customerId;
  final String customerName;
  final String customerPhone;
  final DateTime createdAt;

  /// Estimasi selesai.
  final DateTime dueAt;
  final OrderStatus status;
  final OrderSpeed speed;
  final int subtotal;
  final int speedFee;

  /// Ongkos antar/jemput.
  final int deliveryFee;
  final int discountAmount;
  final int total;

  /// Jumlah bersih semua pembayaran (dikurangi refund).
  final int paidAmount;

  /// Jumlah potong pakaian — dihitung saat terima agar tidak ada yang hilang.
  final int? pieceCount;
  final String perfume;
  final String note;
  final DateTime? readyAt;
  final DateTime? pickedUpAt;
  final DateTime? cancelledAt;
  final String? cancelReason;

  final List<OrderItem> items;
  final List<Payment> payments;

  int get remaining => status == OrderStatus.cancelled ? 0 : (total - paidAmount).clamp(0, total);

  PaymentStatus get paymentStatus {
    if (total > 0 && paidAmount >= total) return PaymentStatus.paid;
    if (total == 0) return PaymentStatus.paid;
    return paidAmount > 0 ? PaymentStatus.partial : PaymentStatus.unpaid;
  }

  /// Belum selesai dikerjakan padahal estimasi sudah lewat.
  bool isLate(DateTime now) => (status == OrderStatus.received || status == OrderStatus.washing) && dueAt.isBefore(now);

  bool isDueToday(DateTime now) =>
      (status == OrderStatus.received || status == OrderStatus.washing) &&
      !isLate(now) &&
      dueAt.year == now.year &&
      dueAt.month == now.month &&
      dueAt.day == now.day;

  /// Berapa hari cucian siap tetapi belum diambil.
  int waitingDays(DateTime now) => status == OrderStatus.ready && readyAt != null ? now.difference(readyAt!).inDays : 0;

  double get totalKg => items.where((i) => i.unit == ServiceUnit.kg).fold(0.0, (a, i) => a + i.qty);

  factory LaundryOrder.fromMap(
    Map<String, Object?> m, {
    List<OrderItem> items = const [],
    List<Payment> payments = const [],
  }) {
    DateTime? dt(String k) => m[k] == null ? null : DateTime.fromMillisecondsSinceEpoch(m[k] as int);
    return LaundryOrder(
      id: m['id'] as int,
      number: m['number'] as String,
      customerId: m['customer_id'] as int?,
      customerName: m['customer_name'] as String,
      customerPhone: m['customer_phone'] as String? ?? '',
      createdAt: dt('created_at')!,
      dueAt: dt('due_at')!,
      status: OrderStatus.fromCode(m['status'] as String?),
      speed: OrderSpeed.fromCode(m['speed'] as String?),
      subtotal: m['subtotal'] as int,
      speedFee: m['speed_fee'] as int? ?? 0,
      deliveryFee: m['delivery_fee'] as int? ?? 0,
      discountAmount: m['discount_amount'] as int? ?? 0,
      total: m['total'] as int,
      paidAmount: m['paid_amount'] as int? ?? 0,
      pieceCount: m['piece_count'] as int?,
      perfume: m['perfume'] as String? ?? '',
      note: m['note'] as String? ?? '',
      readyAt: dt('ready_at'),
      pickedUpAt: dt('picked_up_at'),
      cancelledAt: dt('cancelled_at'),
      cancelReason: m['cancel_reason'] as String?,
      items: items,
      payments: payments,
    );
  }
}
