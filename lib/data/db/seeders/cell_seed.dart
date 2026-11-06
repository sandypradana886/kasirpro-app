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
/// 2 teknisi berkomisi, 5 kategori, 24 produk (pulsa, token, aksesoris, unit HP,
/// jasa servis), ±14 hari riwayat transaksi, dan 2 HP yang sedang diservis.
/// Barang berstok tetap konsisten dengan riwayat stoknya.
class CellSeed {
  CellSeed(this.db, this.prefs);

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
  static const _staff = [('Arif', 30.0), ('Dimas', 30.0)];

  static const _categories = ['Pulsa & Data', 'Token & E-Wallet', 'Aksesoris', 'HP & Sparepart', 'Jasa Servis'];

  // (nama, kategori, satuan, modal, jual, stok awal, min stok, bobot laku, lacak stok)
  static const List<(String, int, String, int, int, double, double?, int, bool)> _products = [
    ('Pulsa 5.000', 0, 'pcs', 5200, 7000, 0, null, 6, false),
    ('Pulsa 10.000', 0, 'pcs', 10200, 12000, 0, null, 9, false),
    ('Pulsa 25.000', 0, 'pcs', 25100, 27000, 0, null, 6, false),
    ('Pulsa 50.000', 0, 'pcs', 49800, 52000, 0, null, 3, false),
    ('Paket Data 10 GB', 0, 'paket', 42000, 50000, 0, null, 5, false),
    ('Paket Data 25 GB', 0, 'paket', 75000, 85000, 0, null, 3, false),
    ('Token Listrik 50.000', 1, 'pcs', 50500, 53000, 0, null, 5, false),
    ('Token Listrik 100.000', 1, 'pcs', 100500, 103000, 0, null, 3, false),
    ('Top Up E-Wallet 100.000', 1, 'pcs', 100000, 102000, 0, null, 3, false),
    ('Tempered Glass', 2, 'pcs', 5000, 25000, 80, 15, 5, true),
    ('Casing Silikon', 2, 'pcs', 8000, 30000, 50, 10, 3, true),
    ('Kabel Data Type-C', 2, 'pcs', 12000, 30000, 40, 8, 3, true),
    ('Charger Fast 18W', 2, 'pcs', 45000, 85000, 15, 4, 2, true),
    ('Earphone', 2, 'pcs', 15000, 35000, 40, 5, 2, true),
    ('Kartu Perdana', 0, 'pcs', 8000, 15000, 50, 10, 3, true),
    ('Voucher Fisik 10 GB', 0, 'voucher', 55000, 65000, 25, 5, 2, true),
    ('Memory Card 32 GB', 2, 'pcs', 45000, 75000, 20, 3, 1, true),
    ('LCD Oppo A57', 3, 'pcs', 180000, 250000, 15, 2, 1, true),
    ('Baterai Samsung A10', 3, 'pcs', 65000, 120000, 15, 3, 1, true),
    ('HP Samsung Galaxy A05', 3, 'unit', 1350000, 1499000, 8, 2, 1, true),
    ('Jasa Ganti LCD', 4, 'jasa', 0, 75000, 0, null, 2, false),
    ('Jasa Ganti Baterai', 4, 'jasa', 0, 35000, 0, null, 2, false),
    ('Jasa Flash / Install Ulang', 4, 'jasa', 0, 75000, 0, null, 2, false),
    ('Jasa Ganti Konektor Cas', 4, 'jasa', 0, 50000, 0, null, 1, false),
  ];

  static const _devices = [
    'Oppo A57',
    'Samsung A10',
    'Xiaomi Redmi 9',
    'Vivo Y20',
    'Realme C11',
    'iPhone 7',
    'Infinix Hot 10'
  ];
  static const _complaints = [
    'LCD pecah',
    'Baterai cepat habis',
    'Bootloop',
    'Tidak bisa dicas',
    'Lupa pola',
    'Speaker mati'
  ];
  static const _accessories = ['HP saja', 'HP + charger', 'HP tanpa SIM & memori'];
  static const _names = ['Budi', 'Sari', 'Rina', 'Andi', 'Wati', 'Hendra', 'Nina', 'Yoga', 'Lusi', 'Tono'];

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
          'sku': 'CEL-${(i + 1).toString().padLeft(3, '0')}',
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

      // Buka 08.00–21.00; pulsa laku sepanjang hari.
      final events = <DateTime>[];
      const minMinute = 8 * 60;
      for (var d = 13; d >= 0; d--) {
        final day = DateTime(today.year, today.month, today.day - d);
        final weekend = day.weekday >= DateTime.saturday;
        final count = 18 + rng.nextInt(10) + (weekend ? 6 : 0);
        var maxMinute = 21 * 60;
        if (d == 0) maxMinute = min(maxMinute, clock.hour * 60 + clock.minute - 1);
        if (maxMinute <= minMinute) continue;
        final dayCount = d == 0 ? (count * (maxMinute - minMinute) / (21 * 60 - minMinute)).ceil() : count;
        for (var k = 0; k < dayCount; k++) {
          final minute = minMinute + rng.nextInt(maxMinute - minMinute);
          events.add(DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60, rng.nextInt(60)));
        }
      }
      events.sort();

      final retail = [
        for (var i = 0; i < _products.length; i++)
          if (_products[i].$2 <= 2) i
      ];
      final services = [
        for (var i = 0; i < _products.length; i++)
          if (_products[i].$2 == 4) i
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

      String phoneNo() => '08${12 + rng.nextInt(8)}${(10000000 + rng.nextInt(89999999))}';
      int idOf(String name) => ids[_products.indexWhere((p) => p.$1 == name)];
      final partFor = {
        'Jasa Ganti LCD': 'LCD Oppo A57',
        'Jasa Ganti Baterai': 'Baterai Samsung A10',
      };

      final seqPerDay = <String, int>{};
      var voidedOne = false;

      for (final at in events) {
        final service = rng.nextDouble() < 0.12;
        final staffIdx = rng.nextInt(_staff.length);
        final chosen = <int>{};
        if (service) {
          final svc = pick(services);
          chosen.add(svc);
          final part = partFor[_products[svc].$1];
          if (part != null) chosen.add(_products.indexWhere((p) => p.$1 == part));
        } else {
          chosen.add(pick(retail));
          if (rng.nextDouble() < 0.2) chosen.add(pick(retail));
        }
        // Sesekali beli unit HP baru.
        if (!service && rng.nextDouble() < 0.01) {
          chosen.add(_products.indexWhere((p) => p.$1 == 'HP Samsung Galaxy A05'));
        }

        // (idx, qty, lineTotal, cost, note, staffIdx?)
        final lines = <(int, double, int, int, String?, int?)>[];
        for (final idx in chosen) {
          final p = _products[idx];
          final id = ids[idx];
          final qty = p.$2 == 2 && rng.nextDouble() < 0.15 ? 2.0 : 1.0;
          if (p.$9 && (stock[id] ?? 0) < qty) continue;
          final note = p.$2 <= 1 && !p.$9 ? 'No. ${phoneNo()}' : null;
          final worker = p.$2 == 4 ? staffIdx : null;
          lines.add((idx, qty, (p.$5 * qty).round(), (p.$4 * qty).round(), note, worker));
        }
        if (lines.isEmpty) continue;

        final subtotal = lines.fold<int>(0, (a, l) => a + l.$3);
        final total = subtotal;
        final costTotal = lines.fold<int>(0, (a, l) => a + l.$4);
        final roll = rng.nextDouble();
        final method = roll < 0.65 ? 'cash' : (roll < 0.9 ? 'qris' : 'transfer');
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
          'discount_amount': 0,
          'total': total,
          'cost_total': costTotal,
          'payment_method': method,
          'paid_amount': paid,
          'change_amount': paid - total,
          'status': 'completed',
          'item_qty': lines.fold<double>(0, (a, l) => a + l.$2),
          'device_imei': null,
          'device_name': service ? _devices[rng.nextInt(_devices.length)] : null,
          'accessories': service ? _accessories[rng.nextInt(_accessories.length)] : null,
          'complaint': service ? _complaints[rng.nextInt(_complaints.length)] : null,
          'customer_name': service || rng.nextDouble() < 0.2 ? _names[rng.nextInt(_names.length)] : null,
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
        if (!voidedOne && daysAgo == 3 && seq == 4) {
          voidedOne = true;
          final voidAt = at.add(const Duration(minutes: 4)).millisecondsSinceEpoch;
          await txn.update(
            'sales',
            {'status': 'voided', 'void_reason': 'Pulsa gagal masuk (data contoh)', 'voided_at': voidAt},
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

      // Beberapa barang dibuat menipis agar peringatan stok terlihat.
      final opnameAt = clock.subtract(const Duration(hours: 1)).millisecondsSinceEpoch;
      final lowTargets = {idOf('Charger Fast 18W'): 2.0, idOf('Memory Card 32 GB'): 0.0};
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

      // Dua HP yang sedang diservis (belum diambil & dibayar).
      Future<void> serviceOrder(String device, String accessories, String complaint, String customer, String phone,
          int staffIdx, int minutesAgo, List<String> items) async {
        final lines = [
          for (final name in items)
            OpenOrderLine(
              productId: idOf(name),
              name: name,
              qty: 1,
              unitPrice: _products.firstWhere((p) => p.$1 == name).$5,
              staffId: _products.firstWhere((p) => p.$1 == name).$9 ? null : staffIds[staffIdx],
            ),
        ];
        final at = clock.subtract(Duration(minutes: minutesAgo)).millisecondsSinceEpoch;
        await txn.insert('open_orders', {
          'device_imei': null,
          'device_name': device,
          'accessories': accessories,
          'complaint': complaint,
          'customer_name': customer,
          'customer_phone': phone,
          'staff_id': staffIds[staffIdx],
          'payload': OpenOrder.encodePayload(lines, const Discount.none(), staffName: _staff[staffIdx].$1),
          'total': lines.fold<int>(0, (a, l) => a + l.unitPrice),
          'item_qty': lines.length.toDouble(),
          'created_at': at,
          'updated_at': at,
        });
      }

      await serviceOrder('Oppo A57', 'HP + charger', 'LCD pecah, sentuh tidak respon', 'Rina', '081234567890', 0, 90,
          ['Jasa Ganti LCD', 'LCD Oppo A57']);
      await serviceOrder('Xiaomi Redmi 9', 'HP saja', 'Bootloop setelah update', 'Andi', '085711223344', 1, 30,
          ['Jasa Flash / Install Ulang']);
    });
  }
}
