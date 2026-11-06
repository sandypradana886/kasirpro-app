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
/// 3 mekanik berkomisi, 6 kategori, 22 jasa & sparepart, ±14 hari riwayat
/// servis (plat, KM, keluhan, mekanik & komisi), dan 2 servis berjalan.
/// Sparepart tetap konsisten dengan riwayat stoknya.
class BengkelSeed {
  BengkelSeed(this.db, this.prefs);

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
  static const _staff = [('Joko', 20.0), ('Agus', 20.0), ('Rudi', 15.0)];

  static const _categories = [
    'Servis Rutin',
    'Mesin & CVT',
    'Rem & Kaki-kaki',
    'Kelistrikan',
    'Oli & Cairan',
    'Ban & Sparepart'
  ];

  // (nama, kategori, satuan, modal, jual, stok awal, min stok, bobot laku, lacak stok)
  static const List<(String, int, String, int, int, double, double?, int, bool)> _products = [
    ('Servis Ringan', 0, 'jasa', 0, 50000, 0, null, 8, false),
    ('Servis Besar', 0, 'jasa', 0, 120000, 0, null, 3, false),
    ('Jasa Ganti Oli', 0, 'jasa', 0, 10000, 0, null, 9, false),
    ('Tune Up Injeksi', 1, 'jasa', 0, 75000, 0, null, 3, false),
    ('Bongkar & Bersihkan CVT', 1, 'jasa', 0, 60000, 0, null, 3, false),
    ('Servis Karburator', 1, 'jasa', 0, 45000, 0, null, 2, false),
    ('Jasa Ganti Kampas Rem', 2, 'jasa', 0, 15000, 0, null, 4, false),
    ('Tambal Ban Tubeless', 5, 'jasa', 2000, 20000, 0, null, 4, false),
    ('Cek & Perbaikan Kelistrikan', 3, 'jasa', 0, 35000, 0, null, 2, false),
    ('Oli Mesin 0,8 L', 4, 'botol', 35000, 45000, 60, 10, 9, true),
    ('Oli Gardan 120 ml', 4, 'botol', 12000, 18000, 40, 8, 5, true),
    ('Air Radiator 1 L', 4, 'botol', 12000, 20000, 20, 4, 1, true),
    ('Kampas Rem Depan', 2, 'set', 38000, 55000, 20, 4, 3, true),
    ('Kampas Rem Belakang', 2, 'set', 30000, 45000, 20, 4, 2, true),
    ('Busi Iridium', 3, 'pcs', 55000, 75000, 15, 4, 2, true),
    ('Busi Standar', 3, 'pcs', 15000, 25000, 30, 6, 3, true),
    ('Aki Kering 12V 5Ah', 3, 'unit', 190000, 250000, 6, 2, 1, true),
    ('Bohlam Lampu Depan', 3, 'pcs', 9000, 15000, 25, 5, 1, true),
    ('V-Belt', 1, 'pcs', 90000, 120000, 8, 2, 1, true),
    ('Roller Set', 1, 'set', 40000, 60000, 10, 2, 1, true),
    ('Filter Udara', 1, 'pcs', 38000, 55000, 12, 3, 1, true),
    ('Ban Luar 80/90-14', 5, 'pcs', 170000, 210000, 8, 2, 1, true),
  ];

  static const _vehicles = [
    'Honda Beat',
    'Honda Vario 125',
    'Yamaha NMAX',
    'Honda Scoopy',
    'Yamaha Aerox',
    'Yamaha Mio M3',
    'Honda Supra X 125',
    'Suzuki Satria FU',
    'Honda PCX',
    'Yamaha Fino',
  ];
  static const _plateLetters = ['B', 'D', 'F', 'AB', 'L', 'H'];
  static const _suffix = ['ABC', 'XYZ', 'KLM', 'RTA', 'QW', 'PJ', 'UDA', 'FN'];
  static const _names = ['Budi', 'Andi', 'Sari', 'Hendra', 'Wahyu', 'Rina', 'Dedi', 'Fajar', 'Yudi', 'Tono'];
  static const _complaints = [
    'Servis rutin',
    'Rem bunyi',
    'Tarikan berat',
    'Susah hidup pagi',
    'Ganti oli',
    'Lampu depan mati',
    'Mesin brebet',
    'Ban bocor',
  ];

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
          'sku': '${p.$9 ? 'PRT' : 'JSA'}-${(i + 1).toString().padLeft(3, '0')}',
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

      // Jam buka 08.00–17.00; akhir pekan lebih ramai.
      final events = <DateTime>[];
      const minMinute = 8 * 60;
      for (var d = 13; d >= 0; d--) {
        final day = DateTime(today.year, today.month, today.day - d);
        final weekend = day.weekday >= DateTime.saturday;
        final count = 8 + rng.nextInt(6) + (weekend ? 5 : 0);
        var maxMinute = 17 * 60;
        if (d == 0) maxMinute = min(maxMinute, clock.hour * 60 + clock.minute - 1);
        if (maxMinute <= minMinute) continue;
        final dayCount = d == 0 ? (count * (maxMinute - minMinute) / (17 * 60 - minMinute)).ceil() : count;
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

      // 40 kendaraan langganan (plat berulang).
      String plateOf(int n) =>
          '${_plateLetters[n % _plateLetters.length]} ${1000 + (n * 379) % 8999} ${_suffix[n % _suffix.length]}';

      final seqPerDay = <String, int>{};
      var voidedOne = false;

      for (final at in events) {
        final staffIdx = rng.nextInt(_staff.length);
        final chosen = <int>{pick(services)};
        if (rng.nextDouble() < 0.25) chosen.add(pick(services));
        // Hampir setiap servis memakai sparepart/oli.
        if (rng.nextDouble() < 0.85) chosen.add(pick(goods));
        if (rng.nextDouble() < 0.3) chosen.add(pick(goods));

        // (idx, qty, lineTotal, cost, note, staffIdx?)
        final lines = <(int, double, int, int, String?, int?)>[];
        for (final idx in chosen) {
          final p = _products[idx];
          final id = ids[idx];
          const qty = 1.0;
          if (p.$9 && (stock[id] ?? 0) < qty) continue;
          const String? note = null;
          // Sesekali layanan kedua dikerjakan karyawan lain.
          final worker = p.$9 ? null : (rng.nextDouble() < 0.15 ? rng.nextInt(_staff.length) : staffIdx);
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
          'vehicle_plate': plateOf(rng.nextInt(40)),
          'vehicle_name': _vehicles[rng.nextInt(_vehicles.length)],
          'odometer': 5000 + rng.nextInt(60) * 1000,
          'complaint': _complaints[rng.nextInt(_complaints.length)],
          'customer_name': rng.nextDouble() < 0.6 ? _names[rng.nextInt(_names.length)] : null,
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
            {'status': 'voided', 'void_reason': 'Salah input sparepart (data contoh)', 'voided_at': voidAt},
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
      final lowTargets = {idOf('Aki Kering 12V 5Ah'): 1.0, idOf('V-Belt'): 0.0, idOf('Kampas Rem Depan'): 3.0};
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

      // Dua kendaraan yang sedang dikerjakan (servis berjalan, belum dibayar).
      Future<void> workOrder(String plate, String vehicle, int km, String complaint, String? customer, int staffIdx,
          int minutesAgo, List<(String, double, String?)> items) async {
        final lines = [
          for (final (name, qty, note) in items)
            OpenOrderLine(
              productId: idOf(name),
              name: name,
              qty: qty,
              unitPrice: _products.firstWhere((p) => p.$1 == name).$5,
              note: note,
              staffId: _products.firstWhere((p) => p.$1 == name).$9 ? null : staffIds[staffIdx],
            ),
        ];
        final at = clock.subtract(Duration(minutes: minutesAgo)).millisecondsSinceEpoch;
        await txn.insert('open_orders', {
          'vehicle_plate': plate,
          'vehicle_name': vehicle,
          'odometer': km,
          'complaint': complaint,
          'customer_name': customer,
          'customer_phone': null,
          'staff_id': staffIds[staffIdx],
          'payload': OpenOrder.encodePayload(lines, const Discount.none(), staffName: _staff[staffIdx].$1),
          'total': lines.fold<int>(0, (a, l) => a + (l.unitPrice * l.qty).round()),
          'item_qty': lines.fold<double>(0, (a, l) => a + l.qty),
          'created_at': at,
          'updated_at': at,
        });
      }

      await workOrder('B 4521 KLM', 'Yamaha NMAX', 23450, 'Rem belakang bunyi, sekalian ganti oli', 'Hendra', 0, 40, [
        ('Servis Ringan', 1, null),
        ('Jasa Ganti Kampas Rem', 1, null),
        ('Kampas Rem Belakang', 1, null),
        ('Oli Mesin 0,8 L', 1, 'Oli full sintetis'),
      ]);
      await workOrder('D 1877 RTA', 'Honda Vario 125', 41200, 'Tarikan berat', null, 1, 15, [
        ('Bongkar & Bersihkan CVT', 1, null),
        ('Roller Set', 1, null),
      ]);
    });
  }
}
