import 'package:sqflite/sqflite.dart';

import '../../core/business/business.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/business_exception.dart';
import '../../core/utils/units.dart';
import '../models/category.dart';
import '../models/product.dart';

class ProductRepository {
  ProductRepository(this.db);

  final Database db;

  static const _select = '''
    SELECT p.*, c.name AS category_name, c.color AS category_color,
           COALESCE(sold.qty, 0) AS sold_qty
    FROM products p
    LEFT JOIN categories c ON c.id = p.category_id
    LEFT JOIN (
      SELECT si.product_id, SUM(si.qty) AS qty
      FROM sale_items si JOIN sales s ON s.id = si.sale_id
      WHERE s.status = 'completed' AND s.created_at >= ?
      GROUP BY si.product_id
    ) sold ON sold.product_id = p.id
  ''';

  int get _soldWindowStart => DateTime.now().subtract(const Duration(days: 30)).millisecondsSinceEpoch;

  Future<List<Product>> list(ProductQuery q, {required double defaultMinStock}) async {
    final where = <String>['p.is_active = 1'];
    final args = <Object?>[_soldWindowStart];
    final text = q.text.trim();
    if (text.isNotEmpty) {
      where.add('(p.name LIKE ? OR p.sku LIKE ? OR p.barcode = ?)');
      args.addAll(['%$text%', '%$text%', text]);
    }
    if (q.categoryId != null) {
      where.add('p.category_id = ?');
      args.add(q.categoryId);
    }
    if (q.lowStockOnly) {
      where.add('p.track_stock = 1 AND p.stock <= COALESCE(p.min_stock, ?)');
      args.add(defaultMinStock);
    }
    final order = switch (q.sort) {
      ProductSort.name => 'p.name COLLATE NOCASE ASC',
      ProductSort.priceLow => 'p.sell_price ASC, p.name COLLATE NOCASE',
      ProductSort.priceHigh => 'p.sell_price DESC, p.name COLLATE NOCASE',
      ProductSort.stockLow => 'p.track_stock DESC, p.stock ASC, p.name COLLATE NOCASE',
      ProductSort.bestSelling => 'sold_qty DESC, p.name COLLATE NOCASE',
    };
    final rows = await db.rawQuery('$_select WHERE ${where.join(' AND ')} ORDER BY $order', args);
    return rows.map(Product.fromMap).toList();
  }

  Future<Product?> get(int id) async {
    final rows = await db.rawQuery('$_select WHERE p.id = ?', [_soldWindowStart, id]);
    return rows.isEmpty ? null : Product.fromMap(rows.first);
  }

  /// Pencarian persis berdasarkan SKU/barcode (mis. dari scanner USB/Bluetooth
  /// yang bekerja seperti keyboard).
  Future<Product?> findByCode(String code) async {
    final c = code.trim();
    if (c.isEmpty) return null;
    final rows = await db.rawQuery(
      '$_select WHERE p.is_active = 1 AND (p.barcode = ? OR p.sku = ? COLLATE NOCASE) LIMIT 1',
      [_soldWindowStart, c, c],
    );
    return rows.isEmpty ? null : Product.fromMap(rows.first);
  }

  Future<List<Product>> lowStock({required double defaultMinStock, int limit = 50}) async {
    final rows = await db.rawQuery(
      '$_select WHERE p.is_active = 1 AND p.track_stock = 1 AND p.stock <= COALESCE(p.min_stock, ?) '
      'ORDER BY (p.stock / MAX(COALESCE(p.min_stock, ?), 1)) ASC, p.name LIMIT ?',
      [_soldWindowStart, defaultMinStock, defaultMinStock, limit],
    );
    return rows.map(Product.fromMap).toList();
  }

  Future<int> countLowStock({required double defaultMinStock}) async {
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM products WHERE is_active = 1 AND track_stock = 1 AND stock <= COALESCE(min_stock, ?)',
      [defaultMinStock],
    );
    return (rows.first['n'] as num).toInt();
  }

  Future<String> suggestSku() async {
    final rows = await db.rawQuery('SELECT COALESCE(MAX(id), 0) + 1 AS n FROM products');
    var n = (rows.first['n'] as num).toInt();
    while (await _skuTaken('PRD-${n.toString().padLeft(4, '0')}', null)) {
      n++;
    }
    return 'PRD-${n.toString().padLeft(4, '0')}';
  }

  Future<bool> _skuTaken(String sku, int? excludeId, [DatabaseExecutor? ex]) async {
    final rows = await (ex ?? db).rawQuery(
      'SELECT id FROM products WHERE is_active = 1 AND sku = ? COLLATE NOCASE AND id != ? LIMIT 1',
      [sku.trim(), excludeId ?? -1],
    );
    return rows.isNotEmpty;
  }

  void _validate(Product p) {
    if (p.name.trim().isEmpty) throw BusinessException('Nama ${biz.itemNoun} wajib diisi.');
    if (p.sku.trim().isEmpty) throw const BusinessException('Kode wajib diisi.');
    if (p.sellPrice <= 0) throw const BusinessException('Harga jual harus lebih dari Rp0.');
    if (p.costPrice < 0) throw const BusinessException('Harga modal tidak boleh negatif.');
    if (p.trackStock && p.stock < 0) throw const BusinessException('Stok tidak boleh negatif.');
    if (p.minStock != null && p.minStock! < 0) {
      throw const BusinessException('Batas stok minimum tidak boleh negatif.');
    }
    if (!Units.allowsDecimal(p.unit) && p.stock != p.stock.roundToDouble()) {
      throw BusinessException('Stok untuk satuan ${p.unit} harus bilangan bulat.');
    }
  }

  /// Membuat produk + mencatat stok awal sebagai pergerakan stok (atomik).
  Future<int> create(Product p) async {
    _validate(p);
    return db.transaction((txn) async {
      if (await _skuTaken(p.sku, null, txn)) {
        throw BusinessException('Kode ${p.sku} sudah dipakai ${biz.itemNoun} lain.');
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      final map = p.toMap()
        ..['stock'] = p.trackStock ? roundQty(p.stock) : 0
        ..['created_at'] = now
        ..['updated_at'] = now;
      final id = await txn.insert('products', map);
      if (p.trackStock && p.stock > 0) {
        await txn.insert('stock_movements', {
          'product_id': id,
          'type': 'initial',
          'qty_change': roundQty(p.stock),
          'stock_after': roundQty(p.stock),
          'note': 'Stok awal',
          'sale_id': null,
          'created_at': now,
        });
      }
      return id;
    });
  }

  /// Mengubah data produk. Stok TIDAK diubah di sini — gunakan
  /// StockRepository.adjust agar setiap perubahan stok tercatat.
  Future<void> update(Product p) async {
    if (p.id == null) throw BusinessException('${biz.itemNoun.capitalized} tidak ditemukan.');
    _validate(p);
    await db.transaction((txn) async {
      if (await _skuTaken(p.sku, p.id, txn)) {
        throw BusinessException('Kode ${p.sku} sudah dipakai ${biz.itemNoun} lain.');
      }
      final map = p.toMap()
        ..remove('stock')
        ..remove('created_at')
        ..['updated_at'] = DateTime.now().millisecondsSinceEpoch;
      await txn.update('products', map, where: 'id = ?', whereArgs: [p.id]);
    });
  }

  /// Hapus = arsipkan (soft delete) supaya riwayat transaksi tetap utuh.
  Future<void> archive(int id) async {
    await db.update(
      'products',
      {'is_active': 0, 'updated_at': DateTime.now().millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ---------------- Kategori ----------------

  Future<List<ProductCategory>> categories() async {
    final rows = await db.rawQuery('''
      SELECT c.*, (SELECT COUNT(*) FROM products p WHERE p.category_id = c.id AND p.is_active = 1) AS product_count
      FROM categories c ORDER BY c.sort_order, c.name COLLATE NOCASE
    ''');
    return rows.map(ProductCategory.fromMap).toList();
  }

  Future<int> createCategory(String name) async {
    final n = name.trim();
    if (n.isEmpty) throw const BusinessException('Nama kategori wajib diisi.');
    final exists = await db.rawQuery('SELECT id FROM categories WHERE name = ? COLLATE NOCASE', [n]);
    if (exists.isNotEmpty) throw BusinessException('Kategori "$n" sudah ada.');
    final count = await db.rawQuery('SELECT COUNT(*) AS n FROM categories');
    final idx = (count.first['n'] as num).toInt();
    return db.insert('categories', {
      'name': n,
      'color': kCategoryColors[idx % kCategoryColors.length],
      'sort_order': idx,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> renameCategory(int id, String name) async {
    final n = name.trim();
    if (n.isEmpty) throw const BusinessException('Nama kategori wajib diisi.');
    final exists = await db.rawQuery('SELECT id FROM categories WHERE name = ? COLLATE NOCASE AND id != ?', [n, id]);
    if (exists.isNotEmpty) throw BusinessException('Kategori "$n" sudah ada.');
    await db.update('categories', {'name': n}, where: 'id = ?', whereArgs: [id]);
  }

  /// Produk di kategori ini menjadi "Tanpa kategori" (ON DELETE SET NULL).
  Future<void> deleteCategory(int id) async {
    await db.delete('categories', where: 'id = ?', whereArgs: [id]);
  }
}
