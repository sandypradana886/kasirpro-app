import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/utils/date_range.dart';
import '../../../core/utils/units.dart';
import '../../../domain/payment_calc.dart';
import '../sale_number.dart';

/// Mengisi data contoh agar aplikasi bisa langsung didemokan:
/// 5 kategori, 25 produk, dan ±14 hari riwayat penjualan yang konsisten
/// dengan stok (setiap penjualan juga tercatat di riwayat stok).
class WarungSeed {
  WarungSeed(this.db, this.prefs);

  final Database db;
  final SharedPreferences prefs;

  static const String seededKey = 'demo_seed_done_v1';
  static const String demoActiveKey = 'demo_data_active';

  bool get isDemoActive => prefs.getBool(demoActiveKey) ?? false;

  Future<void> seedIfFirstRun() async {
    if (prefs.getBool(seededKey) ?? false) return;
    final existing = await db.rawQuery('SELECT 1 FROM products LIMIT 1');
    if (existing.isEmpty) {
      await seed();
      await prefs.setBool(demoActiveKey, true);
    }
    await prefs.setBool(seededKey, true);
  }

  static const _categories = ['Sembako', 'Minuman', 'Makanan Ringan', 'Kebutuhan Rumah', 'Bumbu Dapur'];

  // (nama, kategori, satuan, modal, jual, stok awal, min stok, bobot laku)
  static const List<(String, int, String, int, int, double, double?, int)> _products = [
    ('Beras Curah', 0, 'kg', 12000, 13500, 60.0, 10.0, 6),
    ('Gula Pasir', 0, 'kg', 15500, 17500, 40.0, 5.0, 6),
    ('Minyak Goreng 1 L', 0, 'botol', 16500, 18500, 48.0, 6.0, 6),
    ('Telur Ayam', 0, 'kg', 26000, 29000, 30.0, 5.0, 7),
    ('Tepung Terigu 1 kg', 0, 'bungkus', 11000, 12500, 30.0, 5.0, 2),
    ('Mi Instan Goreng', 0, 'bungkus', 2800, 3500, 160.0, 24.0, 10),
    ('Mi Instan Kuah Ayam', 0, 'bungkus', 2700, 3500, 140.0, 24.0, 8),
    ('Air Mineral 600 ml', 1, 'botol', 2500, 3500, 96.0, 12.0, 9),
    ('Teh Kemasan 350 ml', 1, 'botol', 3500, 5000, 72.0, 12.0, 6),
    ('Kopi Sachet', 1, 'sachet', 1200, 2000, 240.0, 30.0, 10),
    ('Susu Kental Manis Sachet', 1, 'sachet', 1300, 2000, 120.0, 20.0, 4),
    ('Minuman Isotonik 500 ml', 1, 'botol', 5000, 7000, 36.0, 6.0, 3),
    ('Air Mineral 1 Dus', 1, 'dus', 38000, 45000, 12.0, 3.0, 1),
    ('Keripik Singkong', 2, 'bungkus', 4000, 6000, 50.0, 8.0, 4),
    ('Biskuit Kelapa', 2, 'bungkus', 6500, 8500, 40.0, 6.0, 3),
    ('Wafer Cokelat', 2, 'pcs', 1500, 2000, 100.0, 15.0, 6),
    ('Roti Tawar', 2, 'bungkus', 13000, 16000, 20.0, 4.0, 2),
    ('Sabun Mandi Batang', 3, 'pcs', 3000, 4000, 60.0, 10.0, 3),
    ('Deterjen Bubuk 800 g', 3, 'bungkus', 19000, 22500, 24.0, 4.0, 2),
    ('Sabun Cuci Piring 400 ml', 3, 'pcs', 9000, 11000, 30.0, 5.0, 2),
    ('Pasta Gigi 120 g', 3, 'pcs', 10500, 13000, 24.0, 4.0, 1),
    ('Garam Halus 250 g', 4, 'bungkus', 2000, 3000, 40.0, 6.0, 2),
    ('Kecap Manis 135 ml', 4, 'botol', 6000, 8000, 30.0, 5.0, 2),
    ('Penyedap Rasa', 4, 'sachet', 400, 1000, 300.0, 40.0, 5),
    ('Bawang Merah', 4, 'kg', 32000, 40000, 15.0, 2.0, 3),
  ];

  Future<void> seed({DateTime? now}) async {
    final clock = now ?? DateTime.now();
    final today = startOfDay(clock);
    final rng = Random(42);
    final firstDay = DateTime(today.year, today.month, today.day - 13);
    final initialAt = DateTime(firstDay.year, firstDay.month, firstDay.day, 6, 0).millisecondsSinceEpoch;

    await db.transaction((txn) async {
      // Kategori
      final categoryIds = <int>[];
      for (var i = 0; i < _categories.length; i++) {
        categoryIds.add(await txn.insert('categories', {
          'name': _categories[i],
          'color': kCategoryColors[i % kCategoryColors.length],
          'sort_order': i,
          'created_at': initialAt,
        }));
      }

      // Produk + stok awal
      final ids = <int>[];
      final stock = <int, double>{};
      for (var i = 0; i < _products.length; i++) {
        final p = _products[i];
        final id = await txn.insert('products', {
          'name': p.$1,
          'sku': 'PRD-${(i + 1).toString().padLeft(4, '0')}',
          'barcode': null,
          'category_id': categoryIds[p.$2],
          'cost_price': p.$4,
          'sell_price': p.$5,
          'stock': p.$6,
          'unit': p.$3,
          'min_stock': p.$7,
          'image_path': null,
          'is_active': 1,
          'created_at': initialAt,
          'updated_at': initialAt,
        });
        ids.add(id);
        stock[id] = p.$6;
        await txn.insert('stock_movements', {
          'product_id': id,
          'type': 'initial',
          'qty_change': p.$6,
          'stock_after': p.$6,
          'note': 'Stok awal (data contoh)',
          'sale_id': null,
          'created_at': initialAt,
        });
      }

      // Waktu transaksi selama 14 hari, diurutkan kronologis
      final events = <DateTime>[];
      for (var d = 13; d >= 0; d--) {
        final day = DateTime(today.year, today.month, today.day - d);
        final weekend = day.weekday >= DateTime.saturday;
        final count = 14 + rng.nextInt(14) + (weekend ? 6 : 0);
        var maxMinute = 21 * 60 + 30;
        if (d == 0) maxMinute = min(maxMinute, clock.hour * 60 + clock.minute - 1);
        const minMinute = 6 * 60 + 30;
        if (maxMinute <= minMinute) continue;
        final dayCount = d == 0 ? (count * (maxMinute - minMinute) / (21 * 60 - minMinute)).ceil() : count;
        for (var k = 0; k < dayCount; k++) {
          final minute = minMinute + rng.nextInt(maxMinute - minMinute);
          events.add(DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60, rng.nextInt(60)));
        }
      }
      events.sort();

      final totalWeight = _products.fold<int>(0, (a, p) => a + p.$8);
      int pickIndex() {
        var r = rng.nextInt(totalWeight);
        for (var i = 0; i < _products.length; i++) {
          r -= _products[i].$8;
          if (r < 0) return i;
        }
        return _products.length - 1;
      }

      final seqPerDay = <String, int>{};
      var voidedOne = false;

      for (final at in events) {
        final lineCount = 1 + rng.nextInt(rng.nextDouble() < 0.6 ? 2 : 4);
        final chosen = <int>{};
        for (var k = 0; k < lineCount; k++) {
          chosen.add(pickIndex());
        }

        final lines = <(int idx, double qty, int lineTotal, int cost)>[];
        for (final idx in chosen) {
          final p = _products[idx];
          final id = ids[idx];
          final qty = Units.allowsDecimal(p.$3)
              ? const [0.25, 0.5, 1.0, 1.0, 2.0][rng.nextInt(5)]
              : (rng.nextDouble() < 0.7 ? 1.0 : (2 + rng.nextInt(3)).toDouble());
          if ((stock[id] ?? 0) < qty) continue;
          lines.add((idx, qty, (p.$5 * qty).round(), (p.$4 * qty).round()));
        }
        if (lines.isEmpty) continue;

        final subtotal = lines.fold<int>(0, (a, l) => a + l.$3);
        final discount = (subtotal > 25000 && rng.nextDouble() < 0.08) ? (rng.nextBool() ? 500 : 1000) : 0;
        final total = subtotal - discount;
        final costTotal = lines.fold<int>(0, (a, l) => a + l.$4);
        final roll = rng.nextDouble();
        final method = roll < 0.7 ? 'cash' : (roll < 0.85 ? 'qris' : 'transfer');
        var paid = total;
        if (method == 'cash') {
          final options = PaymentCalc.quickCashOptions(total);
          paid = options[rng.nextInt(min(3, options.length))];
        }
        final dayKey = saleNumberPrefix(at);
        final seq = (seqPerDay[dayKey] ?? 0) + 1;
        seqPerDay[dayKey] = seq;
        final number = formatSaleNumber(at, seq);
        final ms = at.millisecondsSinceEpoch;

        final saleId = await txn.insert('sales', {
          'number': number,
          'created_at': ms,
          'items_subtotal': subtotal,
          'discount_amount': discount,
          'total': total,
          'cost_total': costTotal,
          'payment_method': method,
          'paid_amount': paid,
          'change_amount': paid - total,
          'status': 'completed',
          'item_qty': lines.fold<double>(0, (a, l) => a + l.$2),
          'note': null,
        });

        for (final l in lines) {
          final p = _products[l.$1];
          final id = ids[l.$1];
          await txn.insert('sale_items', {
            'sale_id': saleId,
            'product_id': id,
            'product_name': p.$1,
            'unit': p.$3,
            'qty': l.$2,
            'unit_price': p.$5,
            'original_price': p.$5,
            'cost_price': p.$4,
            'discount_amount': 0,
            'line_total': l.$3,
          });
          stock[id] = roundQty(stock[id]! - l.$2);
          await txn.insert('stock_movements', {
            'product_id': id,
            'type': 'sale',
            'qty_change': -l.$2,
            'stock_after': stock[id],
            'note': number,
            'sale_id': saleId,
            'created_at': ms,
          });
        }

        // Satu contoh transaksi yang dibatalkan (3 hari lalu).
        final daysAgo = today.difference(startOfDay(at)).inDays;
        if (!voidedOne && daysAgo == 3 && seq == 5) {
          voidedOne = true;
          final voidAt = at.add(const Duration(minutes: 4)).millisecondsSinceEpoch;
          await txn.update(
            'sales',
            {'status': 'voided', 'void_reason': 'Salah input barang (data contoh)', 'voided_at': voidAt},
            where: 'id = ?',
            whereArgs: [saleId],
          );
          for (final l in lines) {
            final id = ids[l.$1];
            stock[id] = roundQty(stock[id]! + l.$2);
            await txn.insert('stock_movements', {
              'product_id': id,
              'type': 'void',
              'qty_change': l.$2,
              'stock_after': stock[id],
              'note': 'Batal $number',
              'sale_id': saleId,
              'created_at': voidAt,
            });
          }
        }
      }

      // Beberapa produk dibuat menipis agar fitur peringatan stok terlihat.
      final opnameAt = clock.subtract(const Duration(hours: 1)).millisecondsSinceEpoch;
      const lowTargets = {11: 2.0, 16: 1.0, 24: 1.5, 20: 0.0};
      for (final entry in lowTargets.entries) {
        final id = ids[entry.key];
        final before = stock[id]!;
        if (before <= entry.value) continue;
        stock[id] = entry.value;
        await txn.insert('stock_movements', {
          'product_id': id,
          'type': 'opname',
          'qty_change': roundQty(entry.value - before),
          'stock_after': entry.value,
          'note': 'Stok opname (data contoh)',
          'sale_id': null,
          'created_at': opnameAt,
        });
      }

      for (final id in ids) {
        await txn.update('products', {'stock': stock[id]}, where: 'id = ?', whereArgs: [id]);
      }
    });
  }
}
