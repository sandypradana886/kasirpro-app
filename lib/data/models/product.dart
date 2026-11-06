import '../../core/utils/units.dart';

class Product {
  const Product({
    this.id,
    required this.name,
    required this.sku,
    this.barcode,
    this.categoryId,
    required this.costPrice,
    required this.sellPrice,
    this.stock = 0,
    this.unit = 'pcs',
    this.minStock,
    this.imagePath,
    this.trackStock = true,
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
    this.categoryName,
    this.categoryColor,
    this.soldQty = 0,
  });

  final int? id;
  final String name;
  final String sku;
  final String? barcode;
  final int? categoryId;

  /// Harga modal per satuan (Rupiah).
  final int costPrice;

  /// Harga jual per satuan (Rupiah).
  final int sellPrice;

  final double stock;
  final String unit;

  /// Batas stok menipis khusus produk ini. null = pakai pengaturan toko.
  final double? minStock;
  final String? imagePath;

  /// false = menu racikan (kopi, makanan) yang dibuat saat dipesan:
  /// tidak punya stok, tidak pernah "habis", dan tidak masuk peringatan stok.
  final bool trackStock;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  // Kolom hasil JOIN (read-only)
  final String? categoryName;
  final int? categoryColor;

  /// Terjual 30 hari terakhir (untuk urutan "paling laku").
  final double soldQty;

  bool get allowsDecimal => Units.allowsDecimal(unit);
  int get margin => sellPrice - costPrice;
  double effectiveMinStock(double fallback) => minStock ?? fallback;
  bool isLowStock(double fallback) => trackStock && stock <= effectiveMinStock(fallback);
  bool get isOutOfStock => trackStock && stock <= 0;

  factory Product.fromMap(Map<String, Object?> m) => Product(
        id: m['id'] as int?,
        name: m['name'] as String,
        sku: m['sku'] as String,
        barcode: m['barcode'] as String?,
        categoryId: m['category_id'] as int?,
        costPrice: (m['cost_price'] as num).toInt(),
        sellPrice: (m['sell_price'] as num).toInt(),
        stock: (m['stock'] as num).toDouble(),
        unit: m['unit'] as String,
        minStock: (m['min_stock'] as num?)?.toDouble(),
        imagePath: m['image_path'] as String?,
        trackStock: ((m['track_stock'] as num?) ?? 1) == 1,
        isActive: ((m['is_active'] as num?) ?? 1) == 1,
        createdAt: DateTime.fromMillisecondsSinceEpoch((m['created_at'] as num).toInt()),
        updatedAt: DateTime.fromMillisecondsSinceEpoch((m['updated_at'] as num).toInt()),
        categoryName: m['category_name'] as String?,
        categoryColor: (m['category_color'] as num?)?.toInt(),
        soldQty: (m['sold_qty'] as num?)?.toDouble() ?? 0,
      );

  /// Kolom tabel `products` (tanpa id).
  Map<String, Object?> toMap() => {
        'name': name,
        'sku': sku,
        'barcode': (barcode == null || barcode!.trim().isEmpty) ? null : barcode!.trim(),
        'category_id': categoryId,
        'cost_price': costPrice,
        'sell_price': sellPrice,
        'stock': stock,
        'unit': unit,
        'min_stock': minStock,
        'image_path': imagePath,
        'track_stock': trackStock ? 1 : 0,
        'is_active': isActive ? 1 : 0,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };
}

enum ProductSort {
  bestSelling('Paling laku'),
  name('Nama A–Z'),
  priceLow('Harga termurah'),
  priceHigh('Harga termahal'),
  stockLow('Stok paling sedikit');

  const ProductSort(this.label);
  final String label;
}

/// Parameter pencarian produk (value object → aman sebagai key provider).
class ProductQuery {
  const ProductQuery({
    this.text = '',
    this.categoryId,
    this.sort = ProductSort.name,
    this.lowStockOnly = false,
  });

  final String text;
  final int? categoryId;
  final ProductSort sort;
  final bool lowStockOnly;

  ProductQuery copyWith({
    String? text,
    int? categoryId,
    bool clearCategory = false,
    ProductSort? sort,
    bool? lowStockOnly,
  }) =>
      ProductQuery(
        text: text ?? this.text,
        categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
        sort: sort ?? this.sort,
        lowStockOnly: lowStockOnly ?? this.lowStockOnly,
      );

  @override
  bool operator ==(Object other) =>
      other is ProductQuery &&
      other.text == text &&
      other.categoryId == categoryId &&
      other.sort == sort &&
      other.lowStockOnly == lowStockOnly;

  @override
  int get hashCode => Object.hash(text, categoryId, sort, lowStockOnly);
}
