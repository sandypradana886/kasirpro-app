class ProductCategory {
  const ProductCategory({this.id, required this.name, required this.color, this.productCount = 0});

  final int? id;
  final String name;

  /// ARGB, lihat kCategoryColors.
  final int color;
  final int productCount;

  factory ProductCategory.fromMap(Map<String, Object?> m) => ProductCategory(
        id: m['id'] as int?,
        name: m['name'] as String,
        color: (m['color'] as num).toInt(),
        productCount: (m['product_count'] as num?)?.toInt() ?? 0,
      );
}
