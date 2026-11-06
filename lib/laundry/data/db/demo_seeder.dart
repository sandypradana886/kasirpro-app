import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../domain/pricing.dart';
import '../models/customer.dart';
import '../models/expense.dart';
import '../models/order.dart';
import '../models/service.dart';
import '../models/store_settings.dart';
import '../repositories/order_repository.dart';
import 'app_database.dart';

/// Mengisi data awal:
/// - **Daftar layanan & harga** umum laundry kiloan/satuan — selalu, sekali saja,
///   karena itu titik awal yang berguna (harga bisa diubah).
/// - **Data contoh** (pelanggan, nota ±2 minggu, pengeluaran) agar aplikasi bisa
///   langsung dicoba. Bisa dihapus dari Lainnya → Backup & data.
class DemoSeeder {
  DemoSeeder(this.db, this.prefs);

  final Database db;
  final SharedPreferences prefs;

  static const _seededKey = 'laundry_seeded_v1';
  static const demoActiveKey = 'laundry_demo_active';

  bool get isDemoActive => prefs.getBool(demoActiveKey) ?? false;

  static const List<LaundryService> defaultServices = [
    LaundryService(name: 'Cuci Kering Setrika', unit: ServiceUnit.kg, price: 8000, durationHours: 48, minQty: 3),
    LaundryService(name: 'Cuci Kering Lipat', unit: ServiceUnit.kg, price: 6000, durationHours: 48, minQty: 3),
    LaundryService(name: 'Setrika Saja', unit: ServiceUnit.kg, price: 5000, durationHours: 24, minQty: 3),
    LaundryService(name: 'Gorden', unit: ServiceUnit.kg, price: 12000, durationHours: 72, minQty: 2),
    LaundryService(name: 'Bed Cover Besar', unit: ServiceUnit.pcs, price: 35000, durationHours: 72),
    LaundryService(name: 'Bed Cover Kecil', unit: ServiceUnit.pcs, price: 25000, durationHours: 72),
    LaundryService(name: 'Selimut', unit: ServiceUnit.pcs, price: 20000, durationHours: 72),
    LaundryService(name: 'Sprei + Sarung Bantal', unit: ServiceUnit.set, price: 15000, durationHours: 48),
    LaundryService(name: 'Jas / Blazer', unit: ServiceUnit.pcs, price: 25000, durationHours: 72),
    LaundryService(name: 'Kebaya / Gaun Pesta', unit: ServiceUnit.pcs, price: 35000, durationHours: 72),
    LaundryService(name: 'Boneka Sedang', unit: ServiceUnit.pcs, price: 20000, durationHours: 72),
    LaundryService(name: 'Sepatu', unit: ServiceUnit.pasang, price: 35000, durationHours: 72),
    LaundryService(name: 'Tas', unit: ServiceUnit.pcs, price: 30000, durationHours: 96),
    LaundryService(name: 'Karpet', unit: ServiceUnit.m2, price: 15000, durationHours: 120, minQty: 2),
  ];

  Future<void> seedIfFirstRun(StoreSettings settings) async {
    if (prefs.getBool(_seededKey) ?? false) return;
    final services = await _seedServices();
    // Pengguna yang memilih "mulai dari kosong" saat onboarding tetap
    // mendapat daftar layanan bawaan, tanpa nota & pelanggan contoh.
    final skipDemo = prefs.getBool('laundry_skip_demo') ?? false;
    if (!skipDemo) await _seedDemo(services, settings);
    await prefs.setBool(_seededKey, true);
    await prefs.setBool(demoActiveKey, !skipDemo);
  }

  Future<List<LaundryService>> _seedServices() async {
    final existing = await db.query('services', limit: 1);
    if (existing.isEmpty) {
      final now = DateTime.now().millisecondsSinceEpoch;
      final batch = db.batch();
      for (final (i, s) in defaultServices.indexed) {
        batch.insert('services', {...s.toMap(), 'sort_order': i + 1, 'created_at': now, 'updated_at': now});
      }
      await batch.commit(noResult: true);
    }
    final rows = await db.query('services', orderBy: 'sort_order');
    return rows.map(LaundryService.fromMap).toList();
  }

  Future<void> _seedDemo(List<LaundryService> services, StoreSettings settings) async {
    final rnd = Random(7);
    final repo = OrderRepository(db);
    final now = DateTime.now();
    final kiloan = services.where((s) => s.unit == ServiceUnit.kg && s.name != 'Gorden').toList();
    final satuan = services.where((s) => s.unit != ServiceUnit.kg).toList();

    const people = [
      ('Bu Ani Lestari', '081234567801'),
      ('Pak Budi Santoso', '081234567802'),
      ('Rina Wati', '081234567803'),
      ('Mbak Dewi', '081234567804'),
      ('Kos Melati (Pak Joko)', '081234567805'),
      ('Siti Aminah', '081234567806'),
      ('Mas Andi', '081234567807'),
      ('Bu Ratna', '081234567808'),
      ('Fajar Nugroho', '081234567809'),
      ('Yuni Kartika', '081234567810'),
      ('Pak Hendra', '081234567811'),
      ('Lina Marlina', '081234567812'),
    ];
    final customers = <Customer>[];
    final ms = now.subtract(const Duration(days: 30)).millisecondsSinceEpoch;
    for (final (name, phone) in people) {
      final id = await db.insert('customers', {
        'name': name,
        'phone': phone,
        'address': '',
        'note': '',
        'created_at': ms,
        'updated_at': ms,
      });
      customers.add(Customer(id: id, name: name, phone: phone));
    }

    final perfumes = settings.perfumes.isEmpty ? kDefaultPerfumes : settings.perfumes;
    for (var dayAgo = 13; dayAgo >= 0; dayAgo--) {
      final day = DateTime(now.year, now.month, now.day - dayAgo);
      final count = dayAgo == 0 ? 4 : 5 + rnd.nextInt(5);
      for (var n = 0; n < count; n++) {
        var at = day.add(Duration(hours: 8 + rnd.nextInt(12), minutes: rnd.nextInt(60)));
        if (at.isAfter(now)) at = now.subtract(Duration(minutes: 20 + n * 15));

        final lines = <DraftLine>[
          DraftLine(
              service: kiloan[rnd.nextInt(10) < 7 ? 0 : 1 + rnd.nextInt(kiloan.length - 1)],
              qty: roundQty(2 + rnd.nextDouble() * 6)),
        ];
        if (rnd.nextInt(10) < 3) {
          lines.add(DraftLine(service: satuan[rnd.nextInt(satuan.length)], qty: (1 + rnd.nextInt(2)).toDouble()));
        }
        final speed =
            switch (rnd.nextInt(10)) { 0 => OrderSpeed.express, 1 || 2 => OrderSpeed.kilat, _ => OrderSpeed.regular };
        final price = Pricing.compute(lines: lines, speed: speed, settings: settings);
        final due = Pricing.dueDate(receivedAt: at, lines: lines, speed: speed, settings: settings);
        final payKind = rnd.nextInt(20);
        final method = PaymentMethod.values[rnd.nextInt(10) < 6 ? 0 : 1 + rnd.nextInt(2)];
        final payment = payKind < 8
            ? PaymentInput(amount: price.total, method: method)
            : payKind < 13
                ? PaymentInput(amount: ((price.total / 2) / 1000).ceil() * 1000, method: method)
                : null;

        final id = await repo.create(NewOrderInput(
          customer: customers[rnd.nextInt(customers.length)],
          lines: lines,
          speed: speed,
          dueAt: due,
          price: price,
          pieceCount: 8 + rnd.nextInt(30),
          perfume: perfumes[rnd.nextInt(perfumes.length)],
          note: rnd.nextInt(8) == 0 ? 'Ada noda di kemeja putih' : '',
          payment: payment,
          receivedAt: at,
        ));

        // Majukan status sesuai umur nota agar tampilan beranda realistis.
        final ageH = now.difference(at).inHours;
        final dueH = due.difference(at).inHours;
        if (dayAgo >= 4 && rnd.nextInt(40) == 0) {
          await repo.cancel(id, reason: 'Pelanggan batal');
          continue;
        }
        if (ageH >= 3) await repo.advance(id, at: at.add(const Duration(hours: 2)));
        final readyAt = at.add(Duration(hours: (dueH - 2).clamp(3, 200)));
        if (ageH >= dueH - 2 && readyAt.isBefore(now)) {
          await repo.advance(id, at: readyAt);
          final pickAt = readyAt.add(Duration(hours: 4 + rnd.nextInt(30)));
          // Nota lama selalu sudah diambil; beberapa nota 2–4 hari terakhir
          // sengaja belum diambil (untuk contoh pengingat).
          if (pickAt.isBefore(now) && (dayAgo > 4 || rnd.nextInt(3) != 0)) {
            final o = (await repo.get(id))!;
            final debt = o.remaining > 0 && rnd.nextInt(8) == 0;
            await repo.pickUp(
              id,
              payment: debt || o.remaining == 0 ? null : PaymentInput(amount: o.remaining, method: method),
              allowDebt: debt,
              at: pickAt,
            );
          }
        }
      }
    }

    // Pengeluaran operasional contoh.
    final expenses = <Expense>[];
    for (var w = 0; w < 2; w++) {
      final d = DateTime(now.year, now.month, now.day - 2 - w * 7, 9);
      expenses
        ..add(Expense(category: 'Deterjen & sabun', amount: 185000, note: 'Deterjen cair 20 L', spentAt: d))
        ..add(Expense(category: 'Pewangi & pelembut', amount: 120000, note: 'Parfum laundry 5 L', spentAt: d))
        ..add(Expense(
            category: 'Plastik & hanger',
            amount: 65000,
            note: 'Plastik kemasan',
            spentAt: d.add(const Duration(days: 1))))
        ..add(Expense(
            category: 'Gas',
            amount: 44000,
            note: 'Gas 12 kg untuk pengering',
            spentAt: d.add(const Duration(days: 2))));
    }
    expenses.add(Expense(
        category: 'Listrik',
        amount: 450000,
        note: 'Token listrik',
        spentAt: DateTime(now.year, now.month, now.day - 10, 10)));
    for (final e in expenses) {
      await db.insert('expenses', {...e.toMap(), 'created_at': e.spentAt.millisecondsSinceEpoch});
    }
  }

  /// Hapus data contoh (pelanggan, nota, pengeluaran). Daftar layanan tetap.
  Future<void> clearDemo() async {
    await db.transaction((txn) => AppDatabase.wipeTransactions(txn));
    await prefs.setBool(demoActiveKey, false);
  }
}
