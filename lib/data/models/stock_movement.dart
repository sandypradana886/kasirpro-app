enum MovementType {
  initial('initial', 'Stok awal'),
  sale('sale', 'Penjualan'),
  inbound('in', 'Barang masuk'),
  outbound('out', 'Barang keluar'),
  opname('opname', 'Stok opname'),
  voidSale('void', 'Pembatalan transaksi');

  const MovementType(this.code, this.label);
  final String code;
  final String label;

  static MovementType fromCode(String code) =>
      MovementType.values.firstWhere((t) => t.code == code, orElse: () => MovementType.opname);
}

/// Jenis penyesuaian stok manual dari layar produk.
enum StockAdjustMode {
  inbound('Barang masuk'),
  outbound('Barang keluar'),
  opname('Stok opname');

  const StockAdjustMode(this.label);
  final String label;
}

class StockMovement {
  const StockMovement({
    required this.id,
    required this.productId,
    required this.productName,
    required this.unit,
    required this.type,
    required this.qtyChange,
    required this.stockAfter,
    required this.createdAt,
    this.note,
    this.saleId,
  });

  final int id;
  final int productId;
  final String productName;
  final String unit;
  final MovementType type;

  /// Positif = stok bertambah, negatif = berkurang.
  final double qtyChange;
  final double stockAfter;
  final DateTime createdAt;
  final String? note;
  final int? saleId;

  factory StockMovement.fromMap(Map<String, Object?> m) => StockMovement(
        id: m['id'] as int,
        productId: m['product_id'] as int,
        productName: (m['product_name'] as String?) ?? '-',
        unit: (m['unit'] as String?) ?? '',
        type: MovementType.fromCode(m['type'] as String),
        qtyChange: (m['qty_change'] as num).toDouble(),
        stockAfter: (m['stock_after'] as num).toDouble(),
        createdAt: DateTime.fromMillisecondsSinceEpoch((m['created_at'] as num).toInt()),
        note: m['note'] as String?,
        saleId: m['sale_id'] as int?,
      );
}
