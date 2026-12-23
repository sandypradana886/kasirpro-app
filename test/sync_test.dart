import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:kasirpro/core/business/business.dart';
import 'package:kasirpro/core/sync/google_drive.dart';
import 'package:kasirpro/core/sync/sync_engine.dart';
import 'package:kasirpro/core/sync/sync_session.dart';
import 'package:kasirpro/core/utils/number_code.dart';
import 'package:kasirpro/data/db/app_database.dart';
import 'package:kasirpro/data/db/demo_seeder.dart';
import 'package:kasirpro/data/db/sale_number.dart';
import 'package:kasirpro/data/models/sale.dart';
import 'package:kasirpro/data/repositories/product_repository.dart';
import 'package:kasirpro/data/repositories/sale_repository.dart';
import 'package:kasirpro/domain/cart.dart';
import 'package:kasirpro/laundry/data/db/app_database.dart' as laundry;
import 'package:kasirpro/laundry/data/db/demo_seeder.dart' as laundry_seed;
import 'package:kasirpro/laundry/data/repositories/settings_repository.dart' as laundry_settings;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Google Drive tiruan di memori.
class MemoryStore implements SyncStore {
  final files = <String, List<int>>{};
  final hidden = <String>{};
  bool offline = false;

  /// Internet putus tepat setelah file sampai: pengirim mengira gagal.
  bool dropReply = false;

  void _net() {
    if (offline) throw const SocketException('offline');
  }

  @override
  Future<List<({String id, String name})>> list(String prefix) async {
    _net();
    return [
      for (final n in files.keys)
        if (n.startsWith(prefix) && !hidden.contains(n)) (id: n, name: n),
    ];
  }

  @override
  Future<List<int>> download(String id) async {
    _net();
    return files[id]!;
  }

  @override
  Future<void> upload(String name, List<int> bytes) async {
    _net();
    files[name] = bytes;
    if (dropReply) throw const SocketException('reset');
  }

  @override
  Future<void> delete(String id) async {
    _net();
    files.remove(id);
  }
}

class Phone {
  Phone(this.id, this.db, this.spec, MemoryStore store, {int compactAfter = 40}) {
    session = SyncSession(
      db: db,
      spec: spec,
      store: store,
      device: id,
      deviceName: 'HP $id',
      readSettings: () => settings,
      writeSettings: (s) async => settings = s,
      compactAfter: compactAfter,
    );
  }

  final String id;
  final Database db;
  final SyncSpec spec;
  String? settings;
  late final SyncSession session;

  Future<SyncResult> sync() => session.run();
  Future<int> n(String table, [String where = '1']) async =>
      ((await db.rawQuery('SELECT COUNT(*) AS n FROM $table WHERE $where')).first['n'] as num).toInt();
  Future<int> pid(String sku) async =>
      (await db.query('products', where: 'sku = ? AND is_active = 1', whereArgs: [sku])).first['id'] as int;
  Future<double> stock(String sku) async =>
      ((await db.query('products', where: 'id = ?', whereArgs: [await pid(sku)])).first['stock'] as num).toDouble();

  Future<int> sell(String sku, double qty) async {
    NumberCode.device = NumberCode.of(id);
    final p = (await ProductRepository(db).get(await pid(sku)))!;
    return SaleRepository(db).checkout(
      cart: CartState(lines: [CartLine(product: p, qty: qty, unitPrice: p.sellPrice)]),
      method: PaymentMethod.cash,
      cashReceived: 100000000,
      allowNegativeStock: true,
    );
  }

  /// Seluruh isi data dengan id diganti identitas global: harus sama di semua HP.
  Future<String> fingerprint() async {
    final e = await session.engine.export(all: true);
    String sorted(Object? o) => jsonEncode(o is Map ? {for (final k in o.keys.toList()..sort()) k: o[k]} : o);
    final counters = <String>[
      for (final t in spec.tables)
        for (final c in [if (t.counter != null) t.counter!, ...t.derived.keys])
          for (final r in await db.rawQuery(
              'SELECT i.gid AS g, x.$c AS v FROM ${t.name} x JOIN sync_ids i ON i.tbl = ? AND i.row_id = x.id',
              [t.name]))
            '${r['g']}.$c=${(r['v'] as num).toDouble()}',
    ]..sort();
    return [
      for (final t in e.rows.entries)
        for (final r in t.value) '${t.key} ${r[0]} ${sorted({...r[3] as Map}..remove('updated_at'))}',
      ...counters,
    ].map((s) => s).toList().sortedCopy().join('\n');
  }
}

extension on List<String> {
  List<String> sortedCopy() => [...this]..sort();
}

void main() {
  late Directory dir;
  late MemoryStore store;
  final open = <Database>[];

  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    Intl.defaultLocale = 'id_ID';
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('kp_sync');
    store = MemoryStore();
    Biz.current = Businesses.warung;
  });
  tearDown(() async {
    NumberCode.device = null;
    Biz.current = Businesses.warung;
    for (final d in open) {
      expect(await d.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      await d.close();
    }
    open.clear();
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  });

  Future<Phone> phone(String id, {int compactAfter = 40}) async {
    final db = (await AppDatabase.open(path: '${dir.path}/$id.db')).db;
    open.add(db);
    final spec = SyncSpecs.pos('warung');
    await ChangeTracker.ensure(db, spec, device: id);
    return Phone(id, db, spec, store, compactAfter: compactAfter);
  }

  Future<void> product(Phone p, String sku, {double stock = 100, int price = 1000, int? category, String? name}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return p.db.transaction((txn) async {
      final id = await txn.insert('products', {
        'name': name ?? 'Barang $sku', 'sku': sku, 'cost_price': 500, 'sell_price': price, 'stock': stock,
        'unit': 'pcs', 'category_id': category, 'image_path': '/foto/${p.id}', 'created_at': now, 'updated_at': now,
      });
      await txn.insert('stock_movements', {
        'product_id': id, 'type': 'initial', 'qty_change': stock, 'stock_after': stock, 'created_at': now,
      });
    });
  }

  Future<void> settle(List<Phone> phones) async {
    for (var i = 0; i < 2; i++) {
      for (final p in phones) {
        await p.sync();
      }
    }
  }

  Future<void> expectSame(List<Phone> phones) async {
    final first = await phones.first.fingerprint();
    for (final p in phones.skip(1)) {
      expect(await p.fingerprint(), first, reason: '${p.id} berbeda dari ${phones.first.id}');
    }
  }

  test('jualan bersamaan di dua HP: semua transaksi ada, stok berkurang dari keduanya', () async {
    final a = await phone('aaaaaaaa'), b = await phone('bbbbbbbb');
    await product(a, 'KOPI');
    a.settings = '{"storeName":"Berkah","themePref":"dark"}';
    b.settings = '{"storeName":"Toko Saya","themePref":"light"}';
    await a.session.join(SyncJoin.merge);
    await b.session.join(SyncJoin.replace);
    expect(await b.stock('KOPI'), 100);
    expect(jsonDecode(b.settings!), {'storeName': 'Berkah', 'themePref': 'light'}, reason: 'tema tetap per HP');
    expect((await b.db.query('products')).single['image_path'], isNull);

    // Keduanya offline dan berjualan pada saat yang sama.
    store.offline = true;
    final voided = await a.sell('KOPI', 3);
    await a.sell('KOPI', 2);
    await b.sell('KOPI', 5);
    await expectLater(a.sync(), throwsA(isA<SocketException>()));
    store.offline = false;
    await settle([a, b]);
    for (final p in [a, b]) {
      expect(await p.stock('KOPI'), 90);
      expect(await p.n('sales'), 3);
      expect(await p.n('sale_items'), 3);
      expect(await p.n('stock_movements'), 4);
    }
    final numbers = (await a.db.query('sales')).map((r) => r['number'] as String).toSet();
    expect(numbers.length, 3);
    expect(numbers.every((n) => RegExp(r'^TRX-\d{6}-[A-Z]{2}-\d{4}$').hasMatch(n)), isTrue, reason: '$numbers');

    await SaleRepository(a.db).voidSale(voided, 'salah');
    await settle([a, b]);
    expect(await b.stock('KOPI'), 93);
    expect(await b.n('sales', "status = 'voided'"), 1);
    await expectSame([a, b]);

    // Tidak ada perubahan → tidak ada kiriman.
    final before = store.files.length;
    expect((await a.sync()).sent, isFalse);
    expect(store.files.length, before);
    expect(await a.session.otherDevices(), ['HP bbbbbbbb']);
  });

  test('jual di HP A tidak menimpa harga yang diubah di HP B; edit terakhir menang', () async {
    final a = await phone('aaaaaaaa'), b = await phone('bbbbbbbb');
    await product(a, 'TEH');
    await a.session.join(SyncJoin.merge);
    await b.session.join(SyncJoin.replace);
    await b.db.update('products', {'sell_price': 2000});
    await a.sell('TEH', 1);
    await settle([a, b]);
    expect((await a.db.query('products')).single['sell_price'], 2000);
    expect(await b.stock('TEH'), 99);

    await a.db.update('products', {'sell_price': 3000});
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await b.db.update('products', {'sell_price': 4000});
    await settle([b, a]);
    expect((await a.db.query('products')).single['sell_price'], 4000);
    await expectSame([a, b]);
  });

  test('hapus tidak hidup lagi, dan kategori yang dihapus dilepas dari produk', () async {
    final a = await phone('aaaaaaaa'), b = await phone('bbbbbbbb');
    final cat = await ProductRepository(a.db).createCategory('Minuman');
    await product(a, 'SUSU', category: cat);
    await a.session.join(SyncJoin.merge);
    await b.session.join(SyncJoin.replace);
    expect((await b.db.query('products')).single['category_id'], isNotNull);
    await b.db.update('categories', {'name': 'Dingin'});
    await ProductRepository(a.db).deleteCategory(cat);
    await settle([a, b]);
    expect(await a.n('categories'), 0);
    expect(await b.n('categories'), 0);
    expect((await b.db.query('products')).single['category_id'], isNull);
    await expectSame([a, b]);
  });

  test('nama kategori, kode, dan nomor yang sama di dua HP tidak bentrok', () async {
    final a = await phone('aaaaaaaa'), b = await phone('bbbbbbbb');
    await a.session.join(SyncJoin.merge);
    await b.session.join(SyncJoin.replace);
    for (final p in [a, b]) {
      await ProductRepository(p.db).createCategory('Snack');
      await product(p, 'PRD-0001', name: 'Dari ${p.id}');
      await p.db.insert('sales', {
        'number': 'TRX-1', 'created_at': 1, 'items_subtotal': 1, 'total': 1, 'cost_total': 0,
        'payment_method': 'cash', 'paid_amount': 1, 'change_amount': 0, 'item_qty': 1,
      });
    }
    await settle([a, b]);
    expect(await a.n('categories'), 2);
    expect(await a.n('products'), 2);
    expect(await a.n('sales'), 2);
    await settle([a, b]);
    // Nilai yang tampil sama di kedua HP.
    for (final (t, c) in [('categories', 'name'), ('products', 'sku'), ('sales', 'number')]) {
      Future<List<Object?>> v(Phone p) async => (await p.db.query(t, orderBy: c)).map((r) => r[c]).toList();
      expect(await v(a), await v(b));
      expect((await v(a)).toSet().length, 2);
    }
  });

  test('pesanan terbuka: id produk di dalam keranjang diterjemahkan', () async {
    final a = await phone('aaaaaaaa'), b = await phone('bbbbbbbb');
    await product(a, 'X1');
    await a.session.join(SyncJoin.merge);
    await b.session.join(SyncJoin.replace);
    await product(b, 'LOKAL'); // membuat urutan id berbeda
    await product(a, 'X2');
    final idA = await a.pid('X2');
    await a.db.insert('open_orders', {
      'payload': jsonEncode({'lines': [{'productId': idA, 'qty': 2}]}),
      'total': 1, 'item_qty': 2, 'created_at': 1, 'updated_at': 1,
    });
    await settle([a, b]);
    final idB = await b.pid('X2');
    expect(idB, isNot(idA));
    final payload = jsonDecode((await b.db.query('open_orders')).single['payload'] as String) as Map;
    expect(((payload['lines'] as List).single as Map)['productId'], idB);
    // Dibayar di HP B → hilang dari HP A.
    await b.db.delete('open_orders');
    await settle([b, a]);
    expect(await a.n('open_orders'), 0);
  });

  test('gabungkan: barang yang sama jadi satu, data kedua HP dipertahankan; ulang tidak menggandakan', () async {
    final a = await phone('aaaaaaaa'), b = await phone('bbbbbbbb');
    await product(a, 'GULA', stock: 50, price: 15000);
    await product(b, 'GULA', stock: 7, price: 14000);
    await product(b, 'GARAM', stock: 9);
    await a.sell('GULA', 1);
    await b.sell('GULA', 2);
    await a.session.join(SyncJoin.merge);
    await b.session.join(SyncJoin.merge);
    await settle([a, b]);
    for (final p in [a, b]) {
      expect(await p.n('products'), 2);
      expect(await p.stock('GULA'), 49);
      expect(await p.stock('GARAM'), 9);
      expect(await p.n('sales'), 2);
    }
    expect((await b.db.query('products', where: "sku = 'GULA'")).single['sell_price'], 15000);
    await expectSame([a, b]);

    // Keluar lalu masuk lagi dengan "Gabungkan".
    await b.session.join(SyncJoin.merge);
    await settle([a, b]);
    for (final p in [a, b]) {
      expect(await p.n('sales'), 2);
      expect(await p.n('sale_items'), 2);
      expect(await p.n('products'), 2);
      expect(await p.stock('GULA'), 49);
      expect(await p.stock('GARAM'), 9);
    }
    await expectSame([a, b]);
  });

  test('kiriman terputus, daftar terlambat, dan perapian file tidak menghilangkan data', () async {
    final a = await phone('aaaaaaaa', compactAfter: 4), b = await phone('bbbbbbbb', compactAfter: 4);
    await product(a, 'ROTI');
    await a.session.join(SyncJoin.merge);
    await b.session.join(SyncJoin.replace);

    store.dropReply = true;
    await a.sell('ROTI', 1);
    await expectLater(a.sync(), throwsA(isA<SocketException>()));
    store.dropReply = false;
    await a.sync();
    await b.sync();
    expect(await b.stock('ROTI'), 99);
    expect(await b.n('sales'), 1);

    // File ke-n belum muncul di daftar, tetapi n+1 sudah.
    final before = store.files.keys.toSet();
    await a.sell('ROTI', 1);
    await a.sync();
    final late = store.files.keys.toSet().difference(before).where((n) => n.contains('_d_')).toList();
    store.hidden.addAll(late);
    await a.sell('ROTI', 1);
    await a.sync();
    await b.sync();
    store.hidden.clear();
    await b.sync();
    expect(await b.stock('ROTI'), 97);
    expect(await b.n('sales'), 3);

    for (var i = 0; i < 12; i++) {
      await (i.isEven ? a : b).sell('ROTI', 1);
      await a.sync();
      if (i % 3 == 0) await b.sync();
    }
    await settle([a, b]);
    expect(store.files.length, lessThan(12), reason: 'file lama dirapikan');
    final c = await phone('cccccccc', compactAfter: 4);
    await c.session.join(SyncJoin.replace);
    await settle([a, b, c]);
    expect(await c.stock('ROTI'), 85);
    expect(await c.n('sales'), 15);
    await expectSame([a, b, c]);
  });

  test('acak: tiga HP dengan ratusan aksi selalu berakhir sama', () async {
    for (var seed = 0; seed < 5; seed++) {
      store = MemoryStore();
      final r = Random(seed);
      final phones = [
        for (final id in ['a', 'b', 'c']) await phone('$id${seed}aaaaaa', compactAfter: 6),
      ];
      await product(phones[0], 'P0');
      await phones[0].session.join(SyncJoin.merge);
      await phones[1].session.join(SyncJoin.replace);
      await phones[2].session.join(SyncJoin.replace);
      var sold = 0.0;
      for (var i = 0; i < 90; i++) {
        final p = phones[r.nextInt(3)];
        switch (r.nextInt(8)) {
          case 0 || 1:
            final q = 1.0 + r.nextInt(3);
            await p.sell('P0', q);
            sold += q;
          case 2:
            await p.db.update('products', {'sell_price': 1000 + r.nextInt(9000)}, where: "sku = 'P0'");
          case 3:
            await product(p, 'N$seed-$i', category: (await p.db.query('categories', limit: 1)).firstOrNull?['id'] as int?);
          case 4:
            await p.db.insert('categories', {'name': 'K$seed-$i', 'color': 1, 'created_at': i});
          case 5:
            await p.db.rawDelete('DELETE FROM categories WHERE id = (SELECT MIN(id) FROM categories)');
          default:
            store.offline = r.nextInt(5) == 0;
            try {
              await p.sync();
            } on SocketException catch (_) {}
            store.offline = false;
        }
      }
      await settle(phones);
      await settle(phones);
      await expectSame(phones);
      expect(await phones[2].stock('P0'), 100 - sold, reason: 'seed $seed');
      expect(await phones[2].n('sync_parked'), 0);
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('data besar (data contoh lengkap) tersalin utuh', () async {
    SharedPreferences.setMockInitialValues({});
    final a = await phone('aaaaaaaa'), b = await phone('bbbbbbbb');
    await DemoSeeder(a.db, await SharedPreferences.getInstance()).seedIfFirstRun();
    await a.session.join(SyncJoin.merge);
    final w = Stopwatch()..start();
    await b.session.join(SyncJoin.replace);
    expect(w.elapsed.inSeconds, lessThan(20));
    for (final t in a.spec.tables) {
      expect(await b.n(t.name), await a.n(t.name), reason: t.name);
    }
    await expectSame([a, b]);
  });

  test('laundry: pembayaran di dua HP dijumlahkan, status ikut', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    Future<Phone> lp(String id) async {
      final db = (await laundry.AppDatabase.open(path: '${dir.path}/l$id.db')).db;
      open.add(db);
      await ChangeTracker.ensure(db, SyncSpecs.laundry, device: id);
      return Phone(id, db, SyncSpecs.laundry, store);
    }

    final a = await lp('aaaaaaaa'), b = await lp('bbbbbbbb');
    await laundry_seed.DemoSeeder(a.db, prefs).seedIfFirstRun(laundry_settings.SettingsRepository(prefs).load());
    await a.session.join(SyncJoin.merge);
    await b.session.join(SyncJoin.replace);
    await expectSame([a, b]);
    final order = (await a.db.query('orders', where: "status != 'cancelled'", limit: 1)).single;
    final paid = order['paid_amount'] as int;
    for (final (p, amount) in [(a, 1000), (b, 2000)]) {
      final id = (await p.db.query('orders', where: 'number = ?', whereArgs: [order['number']])).single['id'];
      await p.db.insert('payments', {'order_id': id, 'amount': amount, 'method': 'cash', 'created_at': 5});
      await p.db.rawUpdate('UPDATE orders SET paid_amount = paid_amount + ? WHERE id = ?', [amount, id]);
    }
    await b.db.update('orders', {'status': 'done'}, where: 'number = ?', whereArgs: [order['number']]);
    await settle([a, b]);
    for (final p in [a, b]) {
      final o = (await p.db.query('orders', where: 'number = ?', whereArgs: [order['number']])).single;
      expect(o['paid_amount'], paid + 3000);
      expect(o['status'], 'done');
    }
    await expectSame([a, b]);
  });

  test('nomor transaksi berkode HP berurutan sendiri', () async {
    final a = await phone('aaaaaaaa');
    final at = DateTime(2026, 12, 23);
    Future<void> add(String n) => a.db.insert('sales', {
          'number': n, 'created_at': 1, 'items_subtotal': 1, 'total': 1, 'cost_total': 0,
          'payment_method': 'cash', 'paid_amount': 1, 'change_amount': 0, 'item_qty': 1,
        });
    await add('TRX-261223-0004-abc'); // akhiran karena bentrok
    await add('TRX-261223-ZZ-0009');
    NumberCode.device = null;
    expect(await nextSaleNumber(a.db, at), 'TRX-261223-0005');
    NumberCode.device = 'KT';
    expect(await nextSaleNumber(a.db, at), 'TRX-261223-KT-0001');
  });

  test('Google Drive: kirim, daftar, unduh, hapus, dan arti kesalahannya', () async {
    final names = <String, List<int>>{};
    final client = MockClient((q) async {
      expect(q.headers['Authorization'], 'Bearer t');
      if (q.method == 'POST') {
        final body = latin1.decode(q.bodyBytes);
        names[RegExp(r'"name":"([^"]+)"').firstMatch(body)![1]!] = utf8.encode('isi');
        return http.Response('{"id":"1"}', 200);
      }
      if (q.method == 'DELETE') return http.Response('', 204);
      if (q.url.queryParameters['alt'] == 'media') return http.Response('isi', 200);
      expect(q.url.queryParameters['spaces'], 'appDataFolder');
      return http.Response(
          jsonEncode({'files': [for (final n in names.keys) {'id': n, 'name': n}]}), 200);
    });
    final drive = DriveClient({'Authorization': 'Bearer t'}, client: client);
    final name = SyncFile.nameFor('warung', 1766448000000, true, 'aaaaaaaa', 7);
    await drive.upload(name, [1, 2]);
    final f = SyncFile.parse((await drive.list('ks2_')).single)!;
    expect((f.business, f.device, f.seq, f.snapshot), ('warung', 'aaaaaaaa', 7, true));
    expect(utf8.decode(await drive.download(f.id)), 'isi');
    await drive.delete(f.id);
    expect(DriveException(403, '{"reason":"storageQuotaExceeded"}').unauthorized, isFalse);
    expect(DriveException(403, 'insufficientPermissions').unauthorized, isTrue);
  });
}
