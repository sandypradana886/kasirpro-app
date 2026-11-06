import 'order.dart';

// Transaksi penjualan. Diberi nama `Sale` (bukan `Transaction`) agar tidak
// bentrok dengan kelas `Transaction` milik sqflite.

enum PaymentMethod {
  cash('cash', 'Tunai'),
  transfer('transfer', 'Transfer'),
  qris('qris', 'QRIS');

  const PaymentMethod(this.code, this.label);
  final String code;
  final String label;

  static PaymentMethod fromCode(String code) =>
      PaymentMethod.values.firstWhere((m) => m.code == code, orElse: () => PaymentMethod.cash);
}

enum SaleStatus {
  completed('completed', 'Selesai'),
  voided('voided', 'Dibatalkan');

  const SaleStatus(this.code, this.label);
  final String code;
  final String label;

  static SaleStatus fromCode(String code) =>
      SaleStatus.values.firstWhere((s) => s.code == code, orElse: () => SaleStatus.completed);
}

/// Pembayaran. Untuk MVP satu transaksi = satu metode pembayaran.
/// Transfer & QRIS hanya *dicatat* — aplikasi tidak memverifikasi dana masuk.
class Payment {
  const Payment({required this.method, required this.paid, required this.change});
  final PaymentMethod method;
  final int paid;
  final int change;
}

class Sale {
  const Sale({
    required this.id,
    required this.number,
    required this.createdAt,
    required this.itemsSubtotal,
    required this.discountAmount,
    required this.total,
    required this.costTotal,
    required this.paymentMethod,
    required this.paidAmount,
    required this.changeAmount,
    required this.status,
    required this.itemQty,
    this.info = const OrderInfo(),
    this.serviceAmount = 0,
    this.taxAmount = 0,
    this.note,
    this.voidReason,
    this.voidedAt,
    this.items = const [],
  });

  final int id;

  /// Nomor unik yang tampil di struk, mis. TRX-261015-0007.
  final String number;
  final DateTime createdAt;

  /// Jumlah semua item setelah diskon per item.
  final int itemsSubtotal;

  /// Diskon level transaksi.
  final int discountAmount;

  /// Yang harus dibayar = itemsSubtotal − discountAmount + layanan + pajak.
  final int total;

  /// Total harga modal (snapshot saat transaksi).
  final int costTotal;
  final PaymentMethod paymentMethod;
  final int paidAmount;
  final int changeAmount;
  final SaleStatus status;
  final double itemQty;

  /// Identitas transaksi (meja / kendaraan / perangkat / pelanggan).
  final OrderInfo info;
  final int serviceAmount;
  final int taxAmount;
  final String? note;
  final String? voidReason;
  final DateTime? voidedAt;
  final List<SaleItem> items;

  bool get isVoided => status == SaleStatus.voided;
  int get grossProfit => total - taxAmount - costTotal;
  Payment get payment => Payment(method: paymentMethod, paid: paidAmount, change: changeAmount);

  factory Sale.fromMap(Map<String, Object?> m, {List<SaleItem> items = const []}) => Sale(
        id: m['id'] as int,
        number: m['number'] as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch((m['created_at'] as num).toInt()),
        itemsSubtotal: (m['items_subtotal'] as num).toInt(),
        discountAmount: (m['discount_amount'] as num).toInt(),
        total: (m['total'] as num).toInt(),
        costTotal: (m['cost_total'] as num).toInt(),
        paymentMethod: PaymentMethod.fromCode(m['payment_method'] as String),
        paidAmount: (m['paid_amount'] as num).toInt(),
        changeAmount: (m['change_amount'] as num).toInt(),
        status: SaleStatus.fromCode(m['status'] as String),
        itemQty: (m['item_qty'] as num).toDouble(),
        info: OrderInfo.fromRow(m),
        serviceAmount: (m['service_amount'] as num?)?.toInt() ?? 0,
        taxAmount: (m['tax_amount'] as num?)?.toInt() ?? 0,
        note: m['note'] as String?,
        voidReason: m['void_reason'] as String?,
        voidedAt: m['voided_at'] == null ? null : DateTime.fromMillisecondsSinceEpoch((m['voided_at'] as num).toInt()),
        items: items,
      );
}

class SaleItem {
  const SaleItem({
    required this.id,
    required this.saleId,
    required this.productId,
    required this.productName,
    required this.unit,
    required this.qty,
    required this.unitPrice,
    required this.originalPrice,
    required this.costPrice,
    required this.discountAmount,
    required this.lineTotal,
    this.note,
    this.staffId,
    this.staffName,
    this.commissionAmount = 0,
  });

  final int id;
  final int saleId;
  final int? productId;

  /// Snapshot nama/harga saat transaksi — riwayat tidak berubah walau produk diedit.
  final String productName;
  final String unit;
  final double qty;
  final int unitPrice;
  final int originalPrice;
  final int costPrice;
  final int discountAmount;
  final int lineTotal;

  /// Catatan pengerjaan.
  final String? note;

  /// Karyawan pengerja (snapshot nama) & komisinya.
  final int? staffId;
  final String? staffName;
  final int commissionAmount;

  bool get priceOverridden => unitPrice != originalPrice;

  factory SaleItem.fromMap(Map<String, Object?> m) => SaleItem(
        id: m['id'] as int,
        saleId: m['sale_id'] as int,
        productId: m['product_id'] as int?,
        productName: m['product_name'] as String,
        unit: m['unit'] as String,
        qty: (m['qty'] as num).toDouble(),
        unitPrice: (m['unit_price'] as num).toInt(),
        originalPrice: (m['original_price'] as num).toInt(),
        costPrice: (m['cost_price'] as num).toInt(),
        discountAmount: (m['discount_amount'] as num).toInt(),
        lineTotal: (m['line_total'] as num).toInt(),
        note: m['note'] as String?,
        staffId: (m['staff_id'] as num?)?.toInt(),
        staffName: m['staff_name'] as String?,
        commissionAmount: (m['commission_amount'] as num?)?.toInt() ?? 0,
      );
}

class SaleQuery {
  const SaleQuery({this.text = '', this.start, this.end, this.method});

  // Teks dicocokkan dengan nomor transaksi, IMEI, merk/tipe HP, nama, atau no. HP pelanggan.

  final String text;
  final DateTime? start;
  final DateTime? end;
  final PaymentMethod? method;

  @override
  bool operator ==(Object other) =>
      other is SaleQuery && other.text == text && other.start == start && other.end == end && other.method == method;

  @override
  int get hashCode => Object.hash(text, start, end, method);
}
