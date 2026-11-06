import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/utils/date_range.dart';
import '../../../core/utils/units.dart';
import '../../../domain/discount.dart';
import '../../../domain/payment_calc.dart';
import '../../models/order.dart';
import '../sale_number.dart';

/// Mengisi data contoh agar aplikasi bisa langsung didemokan:
/// 5 kategori, 23 menu, ±14 hari riwayat pesanan (meja, bawa pulang,
/// catatan dapur), dan 2 pesanan meja yang belum dibayar.
/// Menu berstok (kemasan & kue) tetap konsisten dengan riwayat stoknya.
class KafeSeed {
  KafeSeed(this.db, this.prefs);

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

  static const _categories = ['Kopi', 'Non-Kopi', 'Makanan', 'Camilan', 'Kemasan'];

  // (nama, kategori, satuan, modal, jual, stok awal, min stok, bobot laku, lacak stok)
  static const List<(String, int, String, int, int, double, double?, int, bool)> _products = [
    ('Espresso', 0, 'cup', 5000, 18000, 0, null, 3, false),
    ('Americano', 0, 'cup', 6000, 22000, 0, null, 6, false),
    ('Cappuccino', 0, 'cup', 8000, 26000, 0, null, 5, false),
    ('Caffe Latte', 0, 'cup', 8500, 27000, 0, null, 6, false),
    ('Es Kopi Susu Gula Aren', 0, 'cup', 9000, 25000, 0, null, 10, false),
    ('Kopi Tubruk', 0, 'cup', 3500, 12000, 0, null, 3, false),
    ('V60 Manual Brew', 0, 'cup', 9000, 28000, 0, null, 2, false),
    ('Matcha Latte', 1, 'cup', 10000, 28000, 0, null, 4, false),
    ('Cokelat Panas', 1, 'cup', 8000, 24000, 0, null, 3, false),
    ('Es Teh Manis', 1, 'gelas', 2000, 8000, 0, null, 8, false),
    ('Lemon Tea', 1, 'gelas', 3500, 15000, 0, null, 3, false),
    ('Red Velvet Latte', 1, 'cup', 9000, 26000, 0, null, 2, false),
    ('Nasi Goreng Kampung', 2, 'porsi', 12000, 30000, 0, null, 4, false),
    ('Mie Goreng Spesial', 2, 'porsi', 11000, 28000, 0, null, 3, false),
    ('Rice Bowl Ayam Sambal Matah', 2, 'porsi', 14000, 35000, 0, null, 4, false),
    ('Spaghetti Bolognese', 2, 'porsi', 15000, 38000, 0, null, 2, false),
    ('Kentang Goreng', 3, 'porsi', 7000, 20000, 0, null, 5, false),
    ('Pisang Goreng Keju', 3, 'porsi', 6000, 18000, 0, null, 4, false),
    ('Croissant Butter', 3, 'pcs', 9000, 22000, 60, 4, 3, true),
    ('Brownies Panggang', 3, 'slice', 5000, 15000, 80, 5, 2, true),
    ('Air Mineral 600 ml', 4, 'botol', 2500, 8000, 96, 12, 4, true),
    ('Soda Kaleng', 4, 'kaleng', 5500, 15000, 60, 6, 2, true),
    ('Kopi Susu Literan 1 L', 4, 'botol', 35000, 85000, 20, 2, 1, true),
  ];

  static const _names = ['Budi', 'Sari', 'Rina', 'Dimas', 'Ayu', 'Fajar', 'Nadia', 'Rizky', 'Tika', 'Andre'];
  static const _drinkNotes = ['Less sugar', 'Less ice', 'Tanpa gula', 'Extra shot', 'Panas'];
  static const _foodNotes = ['Pedas', 'Tidak pedas', 'Tanpa bawang', 'Telur setengah matang'];

  Future<void> seed({DateTime? now}) async {
    final clock = now ?? DateTime.now();
    final today = startOfDay(clock);
    final rng = Random(42);
    final firstDay = DateTime(today.year, today.month, today.day - 13);
    final initialAt = DateTime(firstDay.year, firstDay.month, firstDay.day, 7, 0).millisecondsSinceEpoch;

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

      // Menu + stok awal (hanya menu berstok)
      final ids = <int>[];
      final stock = <int, double>{};
      for (var i = 0; i < _products.length; i++) {
        final p = _products[i];
        final id = await txn.insert('products', {
          'name': p.$1,
          'sku': 'MNU-${(i + 1).toString().padLeft(3, '0')}',
          'barcode': null,
          'category_id': categoryIds[p.$2],
          'cost_price': p.$4,
          'sell_price': p.$5,
          'stock': p.$6,
          'unit': p.$3,
          'min_stock': p.$7,
          'image_path': null,
          'track_stock': p.$9 ? 1 : 0,
          'is_active': 1,
          'created_at': initialAt,
          'updated_at': initialAt,
        });
        ids.add(id);
        if (!p.$9) continue;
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

      // Waktu pesanan selama 14 hari (buka 08.00–22.00), diurutkan kronologis
      final events = <DateTime>[];
      const minMinute = 8 * 60;
      for (var d = 13; d >= 0; d--) {
        final day = DateTime(today.year, today.month, today.day - d);
        final weekend = day.weekday >= DateTime.saturday;
        final count = 22 + rng.nextInt(14) + (weekend ? 12 : 0);
        var maxMinute = 22 * 60;
        if (d == 0) maxMinute = min(maxMinute, clock.hour * 60 + clock.minute - 1);
        if (maxMinute <= minMinute) continue;
        final dayCount = d == 0 ? (count * (maxMinute - minMinute) / (22 * 60 - minMinute)).ceil() : count;
        for (var k = 0; k < dayCount; k++) {
          // Lebih ramai saat makan siang & sore.
          final minute = rng.nextDouble() < 0.4
              ? (rng.nextBool() ? 12 * 60 : 16 * 60) + rng.nextInt(150)
              : minMinute + rng.nextInt(maxMinute - minMinute);
          if (minute >= maxMinute) continue;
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

      String? noteFor(int idx) {
        if (rng.nextDouble() > 0.18) return null;
        final cat = _products[idx].$2;
        if (cat <= 1) return _drinkNotes[rng.nextInt(_drinkNotes.length)];
        if (cat == 2) return _foodNotes[rng.nextInt(_foodNotes.length)];
        return null;
      }

      final seqPerDay = <String, int>{};
      var voidedOne = false;

      for (final at in events) {
        final lineCount = 1 + rng.nextInt(rng.nextDouble() < 0.5 ? 2 : 4);
        final chosen = <int>{};
        for (var k = 0; k < lineCount; k++) {
          chosen.add(pickIndex());
        }

        final lines = <(int idx, double qty, int lineTotal, int cost, String? note)>[];
        for (final idx in chosen) {
          final p = _products[idx];
          final id = ids[idx];
          final qty = rng.nextDouble() < 0.75 ? 1.0 : (2 + rng.nextInt(2)).toDouble();
          if (p.$9 && (stock[id] ?? 0) < qty) continue;
          lines.add((idx, qty, (p.$5 * qty).round(), (p.$4 * qty).round(), noteFor(idx)));
        }
        if (lines.isEmpty) continue;

        final dineIn = rng.nextDouble() < 0.65;
        final table = dineIn ? '${1 + rng.nextInt(12)}' : null;
        final customer = (!dineIn && rng.nextDouble() < 0.7) || (dineIn && rng.nextDouble() < 0.25)
            ? _names[rng.nextInt(_names.length)]
            : null;

        final subtotal = lines.fold<int>(0, (a, l) => a + l.$3);
        final discount = (subtotal > 80000 && rng.nextDouble() < 0.1) ? (rng.nextBool() ? 5000 : 10000) : 0;
        final total = subtotal - discount;
        final costTotal = lines.fold<int>(0, (a, l) => a + l.$4);
        final roll = rng.nextDouble();
        final method = roll < 0.45 ? 'cash' : (roll < 0.85 ? 'qris' : 'transfer');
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
          'order_type': dineIn ? OrderType.dineIn.code : OrderType.takeAway.code,
          'table_label': table,
          'customer_name': customer,
          'service_amount': 0,
          'tax_amount': 0,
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
            'note': l.$5,
          });
          if (!p.$9) continue;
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
            {'status': 'voided', 'void_reason': 'Salah input menu (data contoh)', 'voided_at': voidAt},
            where: 'id = ?',
            whereArgs: [saleId],
          );
          for (final l in lines) {
            if (!_products[l.$1].$9) continue;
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

      // Beberapa menu berstok dibuat menipis agar peringatan stok terlihat.
      final opnameAt = clock.subtract(const Duration(hours: 1)).millisecondsSinceEpoch;
      int idOf(String name) => ids[_products.indexWhere((p) => p.$1 == name)];
      final lowTargets = {idOf('Croissant Butter'): 3.0, idOf('Soda Kaleng'): 2.0, idOf('Kopi Susu Literan 1 L'): 0.0};
      for (final entry in lowTargets.entries) {
        final id = entry.key;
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

      for (final entry in stock.entries) {
        await txn.update('products', {'stock': entry.value}, where: 'id = ?', whereArgs: [entry.key]);
      }

      // Dua meja yang masih makan (pesanan tersimpan, belum dibayar).
      Future<void> openOrder(
          String table, String? customer, int minutesAgo, List<(String, double, String?)> items) async {
        final lines = [
          for (final (name, qty, note) in items)
            OpenOrderLine(
              productId: idOf(name),
              name: name,
              qty: qty,
              unitPrice: _products.firstWhere((p) => p.$1 == name).$5,
              note: note,
            ),
        ];
        final at = clock.subtract(Duration(minutes: minutesAgo)).millisecondsSinceEpoch;
        await txn.insert('open_orders', {
          'order_type': OrderType.dineIn.code,
          'table_label': table,
          'customer_name': customer,
          'payload': OpenOrder.encodePayload(lines, const Discount.none()),
          'total': lines.fold<int>(0, (a, l) => a + (l.unitPrice * l.qty).round()),
          'item_qty': lines.fold<double>(0, (a, l) => a + l.qty),
          'created_at': at,
          'updated_at': at,
        });
      }

      await openOrder('3', 'Rina', 25, [
        ('Es Kopi Susu Gula Aren', 2, 'Less sugar'),
        ('Rice Bowl Ayam Sambal Matah', 1, 'Pedas'),
        ('Kentang Goreng', 1, null),
      ]);
      await openOrder('7', null, 8, [
        ('Caffe Latte', 1, null),
        ('Matcha Latte', 1, 'Less ice'),
        ('Croissant Butter', 2, null),
      ]);
    });
  }
}
