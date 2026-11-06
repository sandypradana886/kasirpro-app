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
/// 4 karyawan berkomisi, 5 kategori, 20 layanan & produk, ±14 hari riwayat
/// transaksi (dengan stylist & komisi), dan 2 pelanggan dalam antrian.
/// Produk berstok tetap konsisten dengan riwayat stoknya.
class SalonSeed {
  SalonSeed(this.db, this.prefs);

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

  // (nama, komisi %)
  static const _staff = [('Dewi', 35.0), ('Rina', 30.0), ('Bayu', 30.0), ('Lia', 25.0)];

  static const _categories = ['Rambut', 'Perawatan', 'Wajah & Kuku', 'Paket', 'Produk'];

  // (nama, kategori, satuan, modal/bahan, jual, stok awal, min stok, bobot laku, lacak stok)
  static const List<(String, int, String, int, int, double, double?, int, bool)> _products = [
    ('Potong Rambut Wanita', 0, 'layanan', 5000, 50000, 0, null, 8, false),
    ('Potong Rambut Pria', 0, 'layanan', 3000, 35000, 0, null, 7, false),
    ('Cuci & Blow', 0, 'layanan', 6000, 45000, 0, null, 6, false),
    ('Catok / Curly', 0, 'layanan', 5000, 60000, 0, null, 3, false),
    ('Cat Rambut (Coloring)', 0, 'layanan', 85000, 250000, 0, null, 3, false),
    ('Smoothing', 0, 'layanan', 120000, 350000, 0, null, 2, false),
    ('Creambath', 1, 'layanan', 15000, 75000, 0, null, 6, false),
    ('Hair Spa', 1, 'layanan', 20000, 90000, 0, null, 4, false),
    ('Hair Mask', 1, 'layanan', 18000, 85000, 0, null, 3, false),
    ('Facial Basic', 2, 'layanan', 25000, 100000, 0, null, 4, false),
    ('Manicure', 2, 'layanan', 10000, 60000, 0, null, 3, false),
    ('Pedicure', 2, 'layanan', 12000, 70000, 0, null, 3, false),
    ('Nail Art', 2, 'layanan', 15000, 90000, 0, null, 2, false),
    ('Paket Potong + Creambath', 3, 'paket', 20000, 110000, 0, null, 3, false),
    ('Paket Pengantin (Makeup + Hairdo)', 3, 'paket', 250000, 850000, 0, null, 1, false),
    ('Shampo Keratin 250 ml', 4, 'botol', 38000, 65000, 24, 5, 2, true),
    ('Vitamin Rambut (isi 6)', 4, 'pack', 12000, 25000, 40, 8, 3, true),
    ('Hair Tonic 100 ml', 4, 'botol', 30000, 55000, 15, 4, 1, true),
    ('Serum Wajah', 4, 'botol', 45000, 89000, 10, 3, 1, true),
    ('Pomade', 4, 'pcs', 25000, 50000, 18, 4, 1, true),
  ];

  static const _names = [
    'Ayu',
    'Sinta',
    'Maya',
    'Putri',
    'Dimas',
    'Rizky',
    'Nadia',
    'Tika',
    'Fajar',
    'Indah',
    'Bella',
    'Anisa'
  ];
  static const _notes = ['Potong 3 cm', 'Warna 6.1', 'Pakai vitamin', 'Kulit sensitif', 'Model layer'];

  Future<void> seed({DateTime? now}) async {
    final clock = now ?? DateTime.now();
    final today = startOfDay(clock);
    final rng = Random(42);
    final firstDay = DateTime(today.year, today.month, today.day - 13);
    final initialAt = DateTime(firstDay.year, firstDay.month, firstDay.day, 8, 0).millisecondsSinceEpoch;

    await db.transaction((txn) async {
      final staffIds = <int>[];
      for (final (name, pct) in _staff) {
        staffIds.add(await txn.insert('staff', {
          'name': name,
          'phone': null,
          'commission_percent': pct,
          'is_active': 1,
          'created_at': initialAt,
        }));
      }

      final categoryIds = <int>[];
      for (var i = 0; i < _categories.length; i++) {
        categoryIds.add(await txn.insert('categories', {
          'name': _categories[i],
          'color': kCategoryColors[i % kCategoryColors.length],
          'sort_order': i,
          'created_at': initialAt,
        }));
      }

      final ids = <int>[];
      final stock = <int, double>{};
      for (var i = 0; i < _products.length; i++) {
        final p = _products[i];
        final id = await txn.insert('products', {
          'name': p.$1,
          'sku': '${p.$9 ? 'PRD' : 'LYN'}-${(i + 1).toString().padLeft(3, '0')}',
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

      // Jam buka 09.00–20.00; akhir pekan lebih ramai.
      final events = <DateTime>[];
      const minMinute = 9 * 60;
      for (var d = 13; d >= 0; d--) {
        final day = DateTime(today.year, today.month, today.day - d);
        final weekend = day.weekday >= DateTime.saturday;
        final count = 9 + rng.nextInt(6) + (weekend ? 7 : 0);
        var maxMinute = 20 * 60;
        if (d == 0) maxMinute = min(maxMinute, clock.hour * 60 + clock.minute - 1);
        if (maxMinute <= minMinute) continue;
        final dayCount = d == 0 ? (count * (maxMinute - minMinute) / (20 * 60 - minMinute)).ceil() : count;
        for (var k = 0; k < dayCount; k++) {
          final minute = minMinute + rng.nextInt(maxMinute - minMinute);
          events.add(DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60, rng.nextInt(60)));
        }
      }
      events.sort();

      final services = [
        for (var i = 0; i < _products.length; i++)
          if (!_products[i].$9) i
      ];
      final goods = [
        for (var i = 0; i < _products.length; i++)
          if (_products[i].$9) i
      ];
      int pick(List<int> from) {
        final total = from.fold<int>(0, (a, i) => a + _products[i].$8);
        var r = rng.nextInt(total);
        for (final i in from) {
          r -= _products[i].$8;
          if (r < 0) return i;
        }
        return from.last;
      }

      final seqPerDay = <String, int>{};
      var voidedOne = false;

      for (final at in events) {
        final staffIdx = rng.nextInt(_staff.length);
        final chosen = <int>{pick(services)};
        if (rng.nextDouble() < 0.35) chosen.add(pick(services));
        if (rng.nextDouble() < 0.2) chosen.add(pick(goods));

        // (idx, qty, lineTotal, cost, note, staffIdx?)
        final lines = <(int, double, int, int, String?, int?)>[];
        for (final idx in chosen) {
          final p = _products[idx];
          final id = ids[idx];
          const qty = 1.0;
          if (p.$9 && (stock[id] ?? 0) < qty) continue;
          final note = !p.$9 && rng.nextDouble() < 0.15 ? _notes[rng.nextInt(_notes.length)] : null;
          // Sesekali layanan kedua dikerjakan karyawan lain.
          final worker = p.$9 ? null : (rng.nextDouble() < 0.2 ? rng.nextInt(_staff.length) : staffIdx);
          lines.add((idx, qty, p.$5, p.$4, note, worker));
        }
        if (lines.isEmpty) continue;

        final subtotal = lines.fold<int>(0, (a, l) => a + l.$3);
        final discount = (subtotal > 150000 && rng.nextDouble() < 0.15) ? (rng.nextBool() ? 10000 : 25000) : 0;
        final total = subtotal - discount;
        final costTotal = lines.fold<int>(0, (a, l) => a + l.$4);
        final roll = rng.nextDouble();
        final method = roll < 0.5 ? 'cash' : (roll < 0.85 ? 'qris' : 'transfer');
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
          'customer_name': rng.nextDouble() < 0.75 ? _names[rng.nextInt(_names.length)] : null,
          'customer_phone': null,
          'service_amount': 0,
          'tax_amount': 0,
          'note': null,
        });

        for (final l in lines) {
          final p = _products[l.$1];
          final id = ids[l.$1];
          final w = l.$6;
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
            'staff_id': w == null ? null : staffIds[w],
            'staff_name': w == null ? null : _staff[w].$1,
            'commission_amount': w == null ? 0 : (l.$3 * _staff[w].$2 / 100).round(),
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

        final daysAgo = today.difference(startOfDay(at)).inDays;
        if (!voidedOne && daysAgo == 3 && seq == 3) {
          voidedOne = true;
          final voidAt = at.add(const Duration(minutes: 4)).millisecondsSinceEpoch;
          await txn.update(
            'sales',
            {'status': 'voided', 'void_reason': 'Salah input layanan (data contoh)', 'voided_at': voidAt},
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

      // Beberapa produk dibuat menipis agar peringatan stok terlihat.
      final opnameAt = clock.subtract(const Duration(hours: 1)).millisecondsSinceEpoch;
      int idOf(String name) => ids[_products.indexWhere((p) => p.$1 == name)];
      final lowTargets = {idOf('Hair Tonic 100 ml'): 2.0, idOf('Serum Wajah'): 0.0};
      for (final entry in lowTargets.entries) {
        final before = stock[entry.key]!;
        if (before <= entry.value) continue;
        stock[entry.key] = entry.value;
        await txn.insert('stock_movements', {
          'product_id': entry.key,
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

      // Dua pelanggan yang sedang dilayani (antrian, belum dibayar).
      Future<void> queue(String customer, int staffIdx, int minutesAgo, List<(String, String?)> items) async {
        final lines = [
          for (final (name, note) in items)
            OpenOrderLine(
              productId: idOf(name),
              name: name,
              qty: 1,
              unitPrice: _products.firstWhere((p) => p.$1 == name).$5,
              note: note,
              staffId: staffIds[staffIdx],
            ),
        ];
        final at = clock.subtract(Duration(minutes: minutesAgo)).millisecondsSinceEpoch;
        await txn.insert('open_orders', {
          'customer_name': customer,
          'customer_phone': null,
          'staff_id': staffIds[staffIdx],
          'payload': OpenOrder.encodePayload(lines, const Discount.none(), staffName: _staff[staffIdx].$1),
          'total': lines.fold<int>(0, (a, l) => a + l.unitPrice),
          'item_qty': lines.length.toDouble(),
          'created_at': at,
          'updated_at': at,
        });
      }

      await queue('Sinta', 0, 35, [('Cat Rambut (Coloring)', 'Warna 6.1'), ('Hair Mask', null)]);
      await queue('Bella', 3, 10, [('Manicure', null), ('Nail Art', 'Motif bunga')]);
    });
  }
}
