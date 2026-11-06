import '../data/models/order.dart';
import '../data/models/product.dart';
import 'discount.dart';

/// Satu baris keranjang.
///
/// Aturan:
/// - gross   = harga satuan × qty (dibulatkan ke Rupiah terdekat)
/// - diskon item dibatasi maksimal sebesar gross
/// - net     = gross − diskon item
class CartLine {
  const CartLine({
    required this.product,
    required this.qty,
    required this.unitPrice,
    this.discount = const Discount.none(),
    this.note,
    this.staffId,
    this.staffName,
    this.commissionPercent = 0,
  });

  final Product product;
  final double qty;

  /// Harga satuan yang dipakai (bisa diubah manual oleh kasir).
  final int unitPrice;
  final Discount discount;

  /// Catatan pengerjaan, mis. "warna 6.1", "potong 3 cm".
  final String? note;

  /// Karyawan yang mengerjakan (stylist/terapis) & persen komisinya saat itu.
  final int? staffId;
  final String? staffName;
  final double commissionPercent;

  int get productId => product.id!;
  bool get priceOverridden => unitPrice != product.sellPrice;
  bool get belowCost => unitPrice < product.costPrice;
  bool get hasNote => note != null && note!.trim().isNotEmpty;

  int get gross => (unitPrice * qty).round();
  int get discountAmount => discount.amountFor(gross);
  int get net => gross - discountAmount;
  int get costTotal => (product.costPrice * qty).round();

  /// Komisi = nilai item setelah diskon item × persen komisi karyawan.
  int get commissionAmount =>
      staffId == null || commissionPercent <= 0 || net <= 0 ? 0 : (net * commissionPercent / 100).round();

  CartLine copyWith({
    Product? product,
    double? qty,
    int? unitPrice,
    Discount? discount,
    String? note,
    int? staffId,
    String? staffName,
    double? commissionPercent,
    bool clearStaff = false,
  }) =>
      CartLine(
        product: product ?? this.product,
        qty: qty ?? this.qty,
        unitPrice: unitPrice ?? this.unitPrice,
        discount: discount ?? this.discount,
        note: note ?? this.note,
        staffId: clearStaff ? null : (staffId ?? this.staffId),
        staffName: clearStaff ? null : (staffName ?? this.staffName),
        commissionPercent: clearStaff ? 0 : (commissionPercent ?? this.commissionPercent),
      );
}

/// Persentase biaya layanan & pajak dari pengaturan salon.
class Charges {
  const Charges({this.servicePercent = 0, this.taxPercent = 0});

  final double servicePercent;
  final double taxPercent;

  bool get isNone => servicePercent <= 0 && taxPercent <= 0;

  @override
  bool operator ==(Object other) =>
      other is Charges && other.servicePercent == servicePercent && other.taxPercent == taxPercent;

  @override
  int get hashCode => Object.hash(servicePercent, taxPercent);
}

/// Keranjang transaksi (immutable).
///
/// - dasar     = Σ net item − diskon transaksi (dibatasi maksimal subtotal)
/// - layanan   = dasar × % layanan
/// - pajak     = (dasar + layanan) × % pajak   ← cara umum PB1 restoran
/// - total     = dasar + layanan + pajak
class CartState {
  const CartState({
    this.lines = const [],
    this.discount = const Discount.none(),
    this.info = const OrderInfo(),
    this.charges = const Charges(),
    this.openOrderId,
  });

  final List<CartLine> lines;

  /// Diskon level transaksi.
  final Discount discount;

  /// Pelanggan & stylist utama.
  final OrderInfo info;
  final Charges charges;

  /// Terisi bila keranjang dibuka dari antrian; antrian itu
  /// dihapus otomatis saat transaksi dibayar.
  final int? openOrderId;

  bool get isEmpty => lines.isEmpty;
  int get lineCount => lines.length;
  double get totalQty => lines.fold<double>(0, (a, l) => a + l.qty);

  int get grossTotal => lines.fold<int>(0, (a, l) => a + l.gross);
  int get lineDiscountTotal => lines.fold<int>(0, (a, l) => a + l.discountAmount);
  int get itemsSubtotal => lines.fold<int>(0, (a, l) => a + l.net);
  int get transactionDiscount => discount.amountFor(itemsSubtotal);
  int get totalDiscount => lineDiscountTotal + transactionDiscount;

  /// Subtotal setelah semua diskon, sebelum layanan & pajak.
  int get netBeforeCharges => itemsSubtotal - transactionDiscount;
  int get serviceAmount => _percent(netBeforeCharges, charges.servicePercent);
  int get taxAmount => _percent(netBeforeCharges + serviceAmount, charges.taxPercent);
  int get total => netBeforeCharges + serviceAmount + taxAmount;

  int get costTotal => lines.fold<int>(0, (a, l) => a + l.costTotal);
  int get commissionTotal => lines.fold<int>(0, (a, l) => a + l.commissionAmount);

  /// Estimasi laba kotor = total − pajak − harga modal (pajak milik negara).
  int get estimatedGrossProfit => total - taxAmount - costTotal;

  double qtyOf(int productId) {
    for (final l in lines) {
      if (l.product.id == productId) return l.qty;
    }
    return 0;
  }

  CartState copyWith({
    List<CartLine>? lines,
    Discount? discount,
    OrderInfo? info,
    Charges? charges,
    int? openOrderId,
    bool clearOpenOrder = false,
  }) =>
      CartState(
        lines: lines ?? this.lines,
        discount: discount ?? this.discount,
        info: info ?? this.info,
        charges: charges ?? this.charges,
        openOrderId: clearOpenOrder ? null : (openOrderId ?? this.openOrderId),
      );

  /// Pembulatan setengah ke atas ke Rupiah penuh.
  static int _percent(int base, double percent) {
    if (base <= 0 || percent <= 0) return 0;
    return (base * percent / 100 + 1e-9).round();
  }
}
