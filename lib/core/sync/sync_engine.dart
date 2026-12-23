import 'dart:convert';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

/// Aturan sinkron satu tabel.
class SyncTable {
  const SyncTable(
    this.name, {
    this.refs = const {},
    this.jsonRefs = const {},
    this.counter,
    this.derived = const {},
    this.localOnly = const {},
    this.unique,
    this.activeOnlyUnique = false,
    this.matchOn = const [],
  });

  final String name;

  /// Kolom yang menunjuk baris tabel lain, mis. {'sale_id': 'sales'}.
  final Map<String, String> refs;

  /// Kunci berisi id di dalam kolom `payload` (JSON berisi `lines`).
  final Map<String, String> jsonRefs;

  /// Kolom yang digabung dengan penjumlahan, bukan "yang terbaru menang" (stok).
  final String? counter;

  /// Kolom hasil hitungan: {kolom: SQL dengan satu parameter id}.
  final Map<String, String> derived;

  /// Kolom yang hanya bermakna di HP ini (path foto).
  final Set<String> localOnly;

  /// Kolom UNIQUE yang bisa bentrok antar-HP.
  final String? unique;
  final bool activeOnlyUnique;

  /// Saat "Gabungkan data": baris dianggap sama bila kolom-kolom ini sama.
  final List<String> matchOn;

  Set<String> get _skip => {'id', if (counter != null) counter!, ...derived.keys, ...localOnly};
}

/// Apa yang disinkronkan untuk satu modul (jenis usaha).
class SyncSpec {
  const SyncSpec({
    required this.key,
    required this.tables,
    required this.settingsPrefKey,
    required this.demoPrefKey,
    required this.contentTables,
  });

  /// Nama jenis usaha, mis. "kafe". Juga bagian nama file di Google Drive.
  final String key;

  /// Induk dulu, anak belakangan.
  final List<SyncTable> tables;

  /// Kunci SharedPreferences berisi pengaturan toko (JSON).
  final String settingsPrefKey;

  /// Kunci SharedPreferences: true selama data contoh masih terpasang.
  final String demoPrefKey;

  /// Bila semua tabel ini kosong, HP dianggap belum punya data usaha.
  final List<String> contentTables;

  SyncTable table(String name) => tables.firstWhere((t) => t.name == name);
}

abstract final class SyncSpecs {
  static SyncSpec pos(String business) => SyncSpec(
        key: business,
        settingsPrefKey: 'store_settings_v1_$business',
        demoPrefKey: 'demo_data_active_$business',
        contentTables: const ['products', 'sales'],
        tables: const [
          SyncTable('categories', unique: 'name', matchOn: ['name']),
          SyncTable('products',
              refs: {'category_id': 'categories'},
              counter: 'stock',
              localOnly: {'image_path'},
              unique: 'sku',
              activeOnlyUnique: true,
              matchOn: ['sku', 'name', 'is_active']),
          SyncTable('staff', matchOn: ['name']),
          SyncTable('sales', unique: 'number', matchOn: ['number', 'created_at', 'total']),
          SyncTable('sale_items',
              refs: {'sale_id': 'sales', 'product_id': 'products', 'staff_id': 'staff'},
              matchOn: ['sale_id', 'product_name', 'qty', 'line_total']),
          SyncTable('stock_movements',
              refs: {'product_id': 'products', 'sale_id': 'sales'},
              matchOn: ['product_id', 'created_at', 'type', 'qty_change']),
          SyncTable('open_orders',
              refs: {'staff_id': 'staff'},
              jsonRefs: {'productId': 'products', 'staffId': 'staff'},
              matchOn: ['created_at', 'total']),
        ],
      );

  static const laundry = SyncSpec(
    key: 'laundry',
    settingsPrefKey: 'laundry_settings_v1',
    demoPrefKey: 'laundry_demo_active',
    contentTables: ['customers', 'orders', 'expenses'],
    tables: [
      SyncTable('services', matchOn: ['name', 'unit']),
      SyncTable('customers', matchOn: ['name', 'phone']),
      SyncTable('orders',
          refs: {'customer_id': 'customers'},
          derived: {'paid_amount': 'SELECT COALESCE(SUM(amount), 0) FROM payments WHERE order_id = ?'},
          unique: 'number',
          matchOn: ['number', 'created_at', 'total']),
      SyncTable('order_items',
          refs: {'order_id': 'orders', 'service_id': 'services'},
          matchOn: ['order_id', 'service_name', 'qty', 'line_total']),
      SyncTable('payments', refs: {'order_id': 'orders'}, matchOn: ['order_id', 'created_at', 'amount']),
      SyncTable('expenses', matchOn: ['created_at', 'amount', 'category']),
    ],
  );
}

/// Mencatat perubahan lokal lewat trigger SQLite, jadi kode kasir tidak perlu
/// tahu apa pun tentang sinkron.
///
/// - `sync_ids`   : identitas global tiap baris (id angka berbeda di tiap HP).
/// - `sync_meta`  : versi terakhir tiap baris; versi tertinggi menang.
/// - `sync_stock` : perubahan stok bersih per HP. Stok = jumlah semua HP.
/// - `sync_dead`  : baris yang dihapus, supaya tidak hidup lagi.
/// - `sync_parked`: baris yang induknya belum tiba.
abstract final class ChangeTracker {
  static const _version = '3';

  static const _now = "CAST((julianday('now') - 2440587.5) * 86400000 AS INTEGER)";
  static const _live = "(SELECT v FROM sync_info WHERE k = 'muted') = '0'";
  static const _dev = "(SELECT v FROM sync_info WHERE k = 'dev')";

  static Future<void> ensure(Database db, SyncSpec spec, {required String device}) async {
    await db.transaction((txn) async {
      await txn.execute('CREATE TABLE IF NOT EXISTS sync_info(k TEXT PRIMARY KEY, v TEXT NOT NULL)');
      await txn.execute("INSERT OR IGNORE INTO sync_info(k, v) VALUES('muted', '1')");
      await setInfo(txn, 'dev', device);
      final cols = <String, List<String>>{
        for (final t in spec.tables)
          t.name: [for (final c in await txn.rawQuery('PRAGMA table_info(${t.name})')) c['name'] as String],
      };
      final signature = '$_version:${jsonEncode(cols)}';
      if (await info(txn, 'schema') == signature) return;

      // Catatan format lama (backup satu arah) tidak dipakai lagi.
      if (await info(txn, 'schema') == null) {
        await txn.execute('DROP TABLE IF EXISTS change_log');
        await txn.execute('DROP TABLE IF EXISTS sync_flags');
      }
      for (final s in const [
        'CREATE TABLE IF NOT EXISTS change_log(seq INTEGER PRIMARY KEY AUTOINCREMENT, tbl TEXT NOT NULL, row_id INTEGER NOT NULL, op TEXT NOT NULL)',
        'CREATE INDEX IF NOT EXISTS idx_change_log_row ON change_log(tbl, row_id)',
        'CREATE TABLE IF NOT EXISTS sync_ids(tbl TEXT NOT NULL, gid TEXT NOT NULL, row_id INTEGER NOT NULL, PRIMARY KEY(tbl, gid))',
        'CREATE UNIQUE INDEX IF NOT EXISTS idx_sync_ids_row ON sync_ids(tbl, row_id)',
        'CREATE TABLE IF NOT EXISTS sync_meta(tbl TEXT NOT NULL, row_id INTEGER NOT NULL, ver INTEGER NOT NULL, dev TEXT NOT NULL, PRIMARY KEY(tbl, row_id))',
        'CREATE TABLE IF NOT EXISTS sync_dead(tbl TEXT NOT NULL, gid TEXT NOT NULL, sent INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(tbl, gid))',
        'CREATE TABLE IF NOT EXISTS sync_stock(row_id INTEGER NOT NULL, dev TEXT NOT NULL, total REAL NOT NULL, ver INTEGER NOT NULL, PRIMARY KEY(row_id, dev))',
        'CREATE TABLE IF NOT EXISTS sync_parked(tbl TEXT NOT NULL, gid TEXT NOT NULL, body TEXT NOT NULL, PRIMARY KEY(tbl, gid))',
      ]) {
        await txn.execute(s);
      }
      for (final r in await txn.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'trigger' AND (name LIKE 'trk\\_%' ESCAPE '\\' OR name LIKE 'syn\\_%' ESCAPE '\\')")) {
        await txn.execute('DROP TRIGGER ${r['name']}');
      }
      for (final t in spec.tables) {
        await _triggers(txn, t, cols[t.name]!);
      }
      await setInfo(txn, 'schema', signature);
    });
  }

  static Future<void> _triggers(DatabaseExecutor db, SyncTable t, List<String> cols) async {
    final n = t.name;
    // UPDATE lalu INSERT (bukan UPSERT/REPLACE): SQLite di Android 7 belum
    // mengenal UPSERT, dan REPLACE bisa diubah oleh perintah pemicunya.
    final touch = "UPDATE sync_meta SET ver = MAX($_now, ver + 1), dev = $_dev WHERE tbl = '$n' AND row_id = NEW.id; "
        "INSERT INTO sync_meta(tbl, row_id, ver, dev) SELECT '$n', NEW.id, $_now, $_dev "
        "WHERE NOT EXISTS (SELECT 1 FROM sync_meta WHERE tbl = '$n' AND row_id = NEW.id); "
        "INSERT INTO change_log(tbl, row_id, op) VALUES('$n', NEW.id, 'u');";
    await db.execute('CREATE TRIGGER syn_${n}_ins AFTER INSERT ON $n WHEN $_live BEGIN $touch END');

    // Perubahan stok/kolom hitungan saja tidak dianggap mengedit barisnya,
    // supaya penjualan di satu HP tidak menimpa harga yang diubah di HP lain.
    final watched = cols.where((c) => !t._skip.contains(c) && c != 'updated_at');
    final changed = watched.map((c) => 'NEW.$c IS NOT OLD.$c').join(' OR ');
    await db.execute('CREATE TRIGGER syn_${n}_upd AFTER UPDATE ON $n WHEN $_live AND ($changed) BEGIN $touch END');

    await db.execute('CREATE TRIGGER syn_${n}_del AFTER DELETE ON $n BEGIN '
        "INSERT INTO sync_dead(tbl, gid) SELECT tbl, gid FROM sync_ids WHERE $_live AND tbl = '$n' AND row_id = OLD.id "
        "AND NOT EXISTS (SELECT 1 FROM sync_dead d WHERE d.tbl = sync_ids.tbl AND d.gid = sync_ids.gid); "
        "DELETE FROM sync_ids WHERE tbl = '$n' AND row_id = OLD.id; "
        "DELETE FROM sync_meta WHERE tbl = '$n' AND row_id = OLD.id; "
        "DELETE FROM change_log WHERE tbl = '$n' AND row_id = OLD.id; "
        "${t.counter == null ? '' : 'DELETE FROM sync_stock WHERE row_id = OLD.id; '}"
        'END');

    final c = t.counter;
    if (c == null) return;
    String add(String delta) =>
        'UPDATE sync_stock SET total = ROUND(total + ($delta), 4), ver = ver + 1 WHERE row_id = NEW.id AND dev = $_dev; '
        'INSERT INTO sync_stock(row_id, dev, total, ver) SELECT NEW.id, $_dev, $delta, 1 '
        'WHERE NOT EXISTS (SELECT 1 FROM sync_stock WHERE row_id = NEW.id AND dev = $_dev); '
        "INSERT INTO change_log(tbl, row_id, op) VALUES('$n', NEW.id, 's');";
    await db.execute('CREATE TRIGGER syn_${n}_cins AFTER INSERT ON $n WHEN $_live BEGIN ${add('NEW.$c')} END');
    await db.execute('CREATE TRIGGER syn_${n}_cupd AFTER UPDATE ON $n WHEN $_live AND NEW.$c IS NOT OLD.$c '
        'BEGIN ${add('NEW.$c - OLD.$c')} END');
  }

  static Future<String?> info(DatabaseExecutor db, String k) async {
    final r = await db.query('sync_info', columns: ['v'], where: 'k = ?', whereArgs: [k]);
    return r.isEmpty ? null : r.first['v'] as String;
  }

  static Future<void> setInfo(DatabaseExecutor db, String k, String? v) => v == null
      ? db.delete('sync_info', where: 'k = ?', whereArgs: [k])
      : db.insert('sync_info', {'k': k, 'v': v}, conflictAlgorithm: ConflictAlgorithm.replace);

  static Future<void> setMuted(DatabaseExecutor db, bool muted) => setInfo(db, 'muted', muted ? '1' : '0');

  static Future<int> pendingCount(DatabaseExecutor db) async {
    final r = await db.rawQuery('SELECT (SELECT COUNT(*) FROM (SELECT DISTINCT tbl, row_id FROM change_log)) '
        '+ (SELECT COUNT(*) FROM sync_dead WHERE sent = 0) AS n');
    return (r.first['n'] as num).toInt();
  }
}

/// Isi satu file sinkron. Bisa diterapkan berulang kali dan dalam urutan apa
/// pun dengan hasil akhir yang sama.
class SyncPayload {
  SyncPayload({
    required this.device,
    required this.deviceName,
    required this.rows,
    required this.dead,
    required this.stock,
    this.settings,
    this.settingsVer = 0,
    this.covers = const {},
    this.prev = 0,
  });

  static const version = 2;

  final String device;
  final String deviceName;

  /// {tabel: [ [gid, versi, hp, {kolom: nilai}] ]}
  final Map<String, List<List<Object?>>> rows;
  final Map<String, List<String>> dead;

  /// [gid produk, hp, total, versi]
  final List<List<Object?>> stock;
  final String? settings;
  final int settingsVer;

  /// Hanya snapshot: nomor file terakhir tiap HP yang sudah termuat di sini.
  final Map<String, int> covers;

  /// Nomor file sebelumnya dari HP yang sama; untuk tahu ada yang terlewat.
  final int prev;

  Map<String, Object?> toJson() => {
        'v': version,
        'device': device,
        'name': deviceName,
        'rows': rows,
        'dead': dead,
        'stock': stock,
        if (settings != null) 'settings': settings,
        if (settings != null) 'settingsVer': settingsVer,
        if (covers.isNotEmpty) 'covers': covers,
        'prev': prev,
      };

  factory SyncPayload.fromJson(Map<String, Object?> j) {
    if ((j['v'] as num) > version) throw StateError('Perbarui KasirPro di HP ini agar bisa sinkron lagi.');
    return SyncPayload(
      device: j['device'] as String,
      deviceName: j['name'] as String? ?? '',
      rows: {
        for (final e in (j['rows'] as Map).entries)
          e.key as String: [for (final r in e.value as List) List<Object?>.from(r as List)],
      },
      dead: {for (final e in (j['dead'] as Map).entries) e.key as String: List<String>.from(e.value as List)},
      stock: [for (final r in j['stock'] as List) List<Object?>.from(r as List)],
      settings: j['settings'] as String?,
      settingsVer: (j['settingsVer'] as num?)?.toInt() ?? 0,
      covers: {
        for (final e in ((j['covers'] as Map?) ?? const {}).entries) e.key as String: (e.value as num).toInt(),
      },
      prev: (j['prev'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Perubahan yang siap dikirim, beserta penanda untuk dibersihkan setelah terkirim.
class SyncExport {
  SyncExport(this.rows, this.dead, this.stock, this._maxSeq);
  final Map<String, List<List<Object?>>> rows;
  final Map<String, List<String>> dead;
  final List<List<Object?>> stock;
  final int _maxSeq;
}

/// Membaca perubahan lokal & menggabungkan perubahan HP lain ke database.
class SyncEngine {
  SyncEngine(this.db, this.spec, this.device);

  final Database db;
  final SyncSpec spec;
  final String device;

  static final _random = Random.secure();
  String _newGid() =>
      '$device.${List.generate(10, (_) => 'abcdefghijkmnpqrstuvwxyz23456789'[_random.nextInt(32)]).join()}';

  /// Menandai semua data yang ada sekarang sebagai milik akun ini dan mulai
  /// mencatat perubahan.
  Future<void> baseline() => db.transaction(_baseline);

  Future<void> _baseline(Transaction txn) async {
    await _clearState(txn);
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final t in spec.tables) {
      await txn.rawInsert('INSERT INTO sync_meta(tbl, row_id, ver, dev) SELECT ?, id, ?, ? FROM ${t.name}',
          [t.name, now, device]);
      await txn.rawInsert("INSERT INTO change_log(tbl, row_id, op) SELECT ?, id, 'u' FROM ${t.name}", [t.name]);
      if (t.counter != null) {
        await txn.rawInsert(
            'INSERT INTO sync_stock(row_id, dev, total, ver) SELECT id, ?, ${t.counter}, 1 FROM ${t.name}', [device]);
        await txn.rawInsert("INSERT INTO change_log(tbl, row_id, op) SELECT ?, id, 's' FROM ${t.name}", [t.name]);
      }
    }
    await ChangeTracker.setMuted(txn, false);
  }

  Future<void> _clearState(Transaction txn) async {
    for (final t in ['change_log', 'sync_ids', 'sync_meta', 'sync_dead', 'sync_stock', 'sync_parked']) {
      await txn.delete(t);
    }
    await txn.delete('sync_info', where: "k LIKE 'cur:%' OR k LIKE 'name:%' OR k LIKE 'set:%'");
  }

  // ---------------------------------------------------------------- kirim

  Future<SyncExport> export({bool all = false}) => db.transaction((txn) async {
        final seq = await txn.rawQuery('SELECT COALESCE(MAX(seq), 0) AS m FROM change_log');
        final look = _Lookup(txn, this, preload: all);
        final rows = <String, List<List<Object?>>>{};
        for (final t in spec.tables) {
          final data = await txn.rawQuery(all
              ? 'SELECT * FROM ${t.name} ORDER BY id'
              : "SELECT * FROM ${t.name} WHERE id IN (SELECT row_id FROM change_log WHERE tbl = '${t.name}' AND op = 'u') ORDER BY id");
          if (data.isEmpty) continue;
          final out = <List<Object?>>[];
          for (final r in data) {
            final id = r['id'] as int;
            final (ver, dev) = await look.meta(t.name, id) ?? (1, device);
            out.add([await look.gidOf(t.name, id), ver, dev, await _toGlobal(look, t, r)]);
          }
          rows[t.name] = out;
        }
        final stock = <List<Object?>>[];
        for (final t in spec.tables.where((t) => t.counter != null)) {
          final data = await txn.rawQuery(all
              ? 'SELECT * FROM sync_stock ORDER BY row_id'
              : "SELECT * FROM sync_stock WHERE dev = ? AND row_id IN (SELECT row_id FROM change_log WHERE tbl = '${t.name}' AND op = 's')",
              all ? null : [device]);
          for (final r in data) {
            stock.add([await look.gidOf(t.name, r['row_id'] as int), r['dev'], r['total'], r['ver']]);
          }
        }
        final dead = <String, List<String>>{};
        for (final r in await txn.query('sync_dead', where: all ? null : 'sent = 0')) {
          dead.putIfAbsent(r['tbl'] as String, () => []).add(r['gid'] as String);
        }
        if (all) {
          // Baris yang masih menunggu induknya ikut dibawa agar tidak hilang.
          for (final r in await txn.query('sync_parked')) {
            final body = List<Object?>.from(jsonDecode(r['body'] as String) as List);
            r['tbl'] == '~stock' ? stock.add(body) : rows.putIfAbsent(r['tbl'] as String, () => []).add(body);
          }
        }
        await look.flush();
        return SyncExport(rows, dead, stock, (seq.first['m'] as num).toInt());
      });

  /// Dipanggil setelah [e] benar-benar terkirim.
  Future<void> markSent(SyncExport e) => db.transaction((txn) async {
        await txn.delete('change_log', where: 'seq <= ?', whereArgs: [e._maxSeq]);
        final b = txn.batch();
        for (final d in e.dead.entries) {
          for (final gid in d.value) {
            b.rawUpdate('UPDATE sync_dead SET sent = 1 WHERE tbl = ? AND gid = ?', [d.key, gid]);
          }
        }
        await b.commit(noResult: true);
      });

  Future<Map<String, Object?>> _toGlobal(_Lookup look, SyncTable t, Map<String, Object?> row) async {
    final out = <String, Object?>{};
    for (final e in row.entries) {
      if (t._skip.contains(e.key)) continue;
      final parent = t.refs[e.key];
      if (parent != null && e.value != null) {
        out[e.key] = await look.gidOf(parent, (e.value as num).toInt());
      } else if (e.key == 'payload' && t.jsonRefs.isNotEmpty) {
        final j = jsonDecode(e.value as String) as Map<String, Object?>;
        for (final line in (j['lines'] as List? ?? const [])) {
          for (final k in t.jsonRefs.entries) {
            final v = (line as Map)[k.key];
            if (v is num) line[k.key] = await look.gidOf(k.value, v.toInt());
          }
        }
        out[e.key] = jsonEncode(j);
      } else {
        out[e.key] = e.value;
      }
    }
    return out;
  }

  // --------------------------------------------------------------- terima

  /// Menggabungkan [payloads] dalam satu transaksi: gagal = data lama utuh.
  ///
  /// [mode] normal: HP ini sudah tersambung. replace: data HP ini diganti isi
  /// akun. merge: data HP ini digabung ke akun.
  Future<void> apply(List<SyncPayload> payloads,
          {SyncJoin mode = SyncJoin.linked, Future<void> Function(Transaction txn)? also}) =>
      db.transaction((txn) async {
        await txn.execute('PRAGMA defer_foreign_keys = ON');
        if (mode == SyncJoin.merge) await _baseline(txn);
        await ChangeTracker.setMuted(txn, true);
        if (mode == SyncJoin.replace) {
          await _clearState(txn);
          for (final t in spec.tables.reversed) {
            await txn.delete(t.name);
          }
        }
        for (final p in payloads) {
          await _Merge(txn, this, match: mode == SyncJoin.merge).run(p);
        }
        await _retryParked(txn);
        await also?.call(txn);
        await ChangeTracker.setMuted(txn, false);
      });

  Future<void> _retryParked(Transaction txn) async {
    while (true) {
      final parked = await txn.query('sync_parked');
      if (parked.isEmpty) return;
      final rows = <String, List<List<Object?>>>{};
      final stock = <List<Object?>>[];
      for (final r in parked) {
        final body = List<Object?>.from(jsonDecode(r['body'] as String) as List);
        r['tbl'] == '~stock' ? stock.add(body) : rows.putIfAbsent(r['tbl'] as String, () => []).add(body);
      }
      await txn.delete('sync_parked');
      await _Merge(txn, this, match: false)
          .run(SyncPayload(device: device, deviceName: '', rows: rows, dead: const {}, stock: stock));
      final left = await txn.rawQuery('SELECT COUNT(*) AS n FROM sync_parked');
      if ((left.first['n'] as num).toInt() >= parked.length) return;
    }
  }
}

enum SyncJoin { linked, replace, merge }

/// Pencarian id ⇄ identitas global. Untuk data besar semuanya dimuat ke memori
/// sekali, sehingga ribuan baris tidak berarti ribuan query.
class _Lookup {
  _Lookup(this.txn, this.engine, {required this.preload}) : batch = txn.batch();

  final Transaction txn;
  final SyncEngine engine;
  final bool preload;

  /// Penulisan yang ditunda (mode muat-semua); lihat [write].
  final Batch batch;

  final _toId = <String, Map<String, int>>{};
  final _toGid = <String, Map<int, String>>{};
  final _meta = <String, Map<int, (int, String)>>{};
  final _loaded = <String>{};

  Future<void> _load(String t) async {
    if (!_loaded.add(t)) return;
    final toId = _toId.putIfAbsent(t, () => {}), toGid = _toGid.putIfAbsent(t, () => {});
    final meta = _meta.putIfAbsent(t, () => {});
    if (!preload) return;
    for (final r in await txn.query('sync_ids', where: 'tbl = ?', whereArgs: [t])) {
      toId[r['gid'] as String] = r['row_id'] as int;
      toGid[r['row_id'] as int] = r['gid'] as String;
    }
    for (final r in await txn.query('sync_meta', where: 'tbl = ?', whereArgs: [t])) {
      meta[r['row_id'] as int] = ((r['ver'] as num).toInt(), r['dev'] as String);
    }
  }

  Future<void> write(String sql, List<Object?> args) async {
    if (preload) {
      batch.rawInsert(sql, args);
    } else {
      await txn.rawInsert(sql, args);
    }
  }

  Future<void> flush() => preload ? batch.commit(noResult: true) : Future.value();

  void remember(String t, int id, String gid) {
    _toId.putIfAbsent(t, () => {})[gid] = id;
    _toGid.putIfAbsent(t, () => {})[id] = gid;
  }

  Future<void> bind(String t, int id, String gid) async {
    remember(t, id, gid);
    await write('INSERT INTO sync_ids(tbl, gid, row_id) VALUES(?, ?, ?)', [t, gid, id]);
  }

  Future<String?> gidIfAny(String t, int id) async {
    await _load(t);
    final hit = _toGid[t]![id];
    if (hit != null || preload) return hit;
    final r = await txn.query('sync_ids', columns: ['gid'], where: 'tbl = ? AND row_id = ?', whereArgs: [t, id]);
    if (r.isEmpty) return null;
    remember(t, id, r.first['gid'] as String);
    return r.first['gid'] as String;
  }

  Future<String> gidOf(String t, int id) async {
    final found = await gidIfAny(t, id);
    if (found != null) return found;
    final gid = engine._newGid();
    await bind(t, id, gid);
    return gid;
  }

  Future<int?> idOf(String t, String gid) async {
    await _load(t);
    final hit = _toId[t]![gid];
    if (hit != null || preload) return hit;
    final r = await txn.query('sync_ids', columns: ['row_id'], where: 'tbl = ? AND gid = ?', whereArgs: [t, gid]);
    if (r.isEmpty) return null;
    remember(t, r.first['row_id'] as int, gid);
    return r.first['row_id'] as int;
  }

  Future<(int, String)?> meta(String t, int id) async {
    await _load(t);
    final hit = _meta[t]![id];
    if (hit != null || preload) return hit;
    final r = await txn.query('sync_meta', where: 'tbl = ? AND row_id = ?', whereArgs: [t, id]);
    return r.isEmpty ? null : ((r.first['ver'] as num).toInt(), r.first['dev'] as String);
  }

  Future<void> setMeta(String t, int id, int ver, String dev) async {
    if (preload) _meta.putIfAbsent(t, () => {})[id] = (ver, dev);
    await write('INSERT OR REPLACE INTO sync_meta(tbl, row_id, ver, dev) VALUES(?, ?, ?, ?)', [t, id, ver, dev]);
  }
}

class _Merge {
  _Merge(this.txn, this.engine, {required this.match});

  final Transaction txn;
  final SyncEngine engine;
  final bool match;

  late final _Lookup look;
  late final bool _big;
  final _dead = <String, Set<String>>{};
  final _nextId = <String, int>{};
  final _columns = <String, Set<String>>{};
  final _taken = <String, Map<String, int>>{};
  final _recount = <int>{};
  final _derive = <String, Set<int>>{};

  Future<void> run(SyncPayload p) async {
    final count = p.rows.values.fold<int>(0, (a, l) => a + l.length);
    _big = count > 300;
    look = _Lookup(txn, engine, preload: _big);

    for (final t in engine.spec.tables.reversed) {
      for (final gid in p.dead[t.name] ?? const <String>[]) {
        final id = await look.idOf(t.name, gid);
        await txn.rawInsert('INSERT OR REPLACE INTO sync_dead(tbl, gid, sent) VALUES(?, ?, 1)', [t.name, gid]);
        await txn.delete('sync_parked', where: 'tbl = ? AND gid = ?', whereArgs: [t.name, gid]);
        if (id == null) continue;
        await _noteParent(t, id);
        await txn.delete(t.name, where: 'id = ?', whereArgs: [id]); // trigger ikut membersihkan catatan
        look._toId[t.name]?.remove(gid);
        look._toGid[t.name]?.remove(id);
        look._meta[t.name]?.remove(id);
      }
    }
    for (final t in engine.spec.tables) {
      for (final r in p.rows[t.name] ?? const <List<Object?>>[]) {
        await _row(t, r);
      }
    }
    for (final t in engine.spec.tables.where((t) => t.counter != null)) {
      for (final s in p.stock) {
        await _stock(t, s);
      }
    }
    await look.flush();
    for (final t in engine.spec.tables) {
      if (t.counter != null) {
        final b = txn.batch();
        for (final id in _recount) {
          b.rawUpdate('UPDATE ${t.name} SET ${t.counter} = ROUND(COALESCE('
              '(SELECT SUM(total) FROM sync_stock WHERE row_id = ?), 0), 3) WHERE id = ?', [id, id]);
        }
        await b.commit(noResult: true);
      }
      if (t.derived.isNotEmpty) {
        final b = txn.batch();
        for (final id in _derive[t.name] ?? const <int>{}) {
          for (final d in t.derived.entries) {
            b.rawUpdate('UPDATE ${t.name} SET ${d.key} = (${d.value}) WHERE id = ?', [id, id]);
          }
        }
        await b.commit(noResult: true);
      }
    }
  }

  /// Baris anak berubah → kolom hitungan induknya perlu dihitung ulang.
  Future<void> _noteParent(SyncTable t, int id) async {
    for (final ref in t.refs.entries) {
      if (engine.spec.table(ref.value).derived.isEmpty) continue;
      final r = await txn.query(t.name, columns: [ref.key], where: 'id = ?', whereArgs: [id]);
      final parent = r.firstOrNull?[ref.key] as int?;
      if (parent != null) _derive.putIfAbsent(ref.value, () => {}).add(parent);
    }
  }

  Future<bool> _isDead(String t, String gid) async {
    if (_big) {
      final all = _dead[t] ??= {
        for (final r in await txn.query('sync_dead', columns: ['gid'], where: 'tbl = ?', whereArgs: [t]))
          r['gid'] as String,
      };
      return all.contains(gid);
    }
    return (await txn.query('sync_dead', where: 'tbl = ? AND gid = ?', whereArgs: [t, gid])).isNotEmpty;
  }

  Future<void> _park(String t, String gid, List<Object?> body) async {
    // Bila sudah ada versi yang lebih baru menunggu, jangan ditimpa yang lama.
    final old = await txn.query('sync_parked', where: 'tbl = ? AND gid = ?', whereArgs: [t, gid]);
    if (old.isNotEmpty) {
      final o = jsonDecode(old.first['body'] as String) as List;
      final i = t == '~stock' ? 3 : 1;
      if ((o[i] as num) >= (body[i] as num)) return;
    }
    await txn.insert('sync_parked', {'tbl': t, 'gid': gid, 'body': jsonEncode(body)},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> _row(SyncTable t, List<Object?> r) async {
    final gid = r[0] as String, ver = (r[1] as num).toInt(), dev = r[2] as String;
    if (await _isDead(t.name, gid)) return;

    // Terjemahkan rujukan ke id di HP ini.
    final cols = _columns[t.name] ??= {
      for (final c in await txn.rawQuery('PRAGMA table_info(${t.name})')) c['name'] as String,
    };
    final row = <String, Object?>{};
    for (final e in (r[3] as Map).entries) {
      final col = e.key as String;
      if (!cols.contains(col) || t._skip.contains(col)) continue;
      final parent = t.refs[col];
      if (parent != null && e.value != null) {
        final id = await look.idOf(parent, e.value as String);
        if (id == null && !await _isDead(parent, e.value as String)) return _park(t.name, gid, r);
        row[col] = id; // induk sudah dihapus → null, atau baris dilewati di bawah
        if (id == null && _required.contains('${t.name}.$col')) return;
      } else if (col == 'payload' && t.jsonRefs.isNotEmpty) {
        final j = jsonDecode(e.value as String) as Map<String, Object?>;
        final kept = <Object?>[];
        for (final line in (j['lines'] as List? ?? const [])) {
          var ok = true;
          for (final k in t.jsonRefs.entries) {
            final v = (line as Map)[k.key];
            if (v is! String) continue;
            final id = await look.idOf(k.value, v);
            if (id == null && !await _isDead(k.value, v)) return _park(t.name, gid, r);
            if (id == null && k.key == 'productId') ok = false;
            line[k.key] = id;
          }
          if (ok) kept.add(line);
        }
        j['lines'] = kept;
        row[col] = jsonEncode(j);
      } else {
        row[col] = e.value;
      }
    }

    var id = await look.idOf(t.name, gid);
    var force = false;
    if (id == null && match && t.matchOn.isNotEmpty) {
      id = await _sameLocalRow(t, row);
      if (id != null) {
        force = true; // data akun yang dipakai
        await look.bind(t.name, id, gid);
        if (t.counter != null) {
          // Stok akun yang berlaku; stok lama HP ini tidak dijumlahkan.
          await txn.delete('sync_stock', where: 'row_id = ?', whereArgs: [id]);
          _recount.add(id);
        }
      }
    }
    if (id != null && !force) {
      final m = await look.meta(t.name, id);
      if (m != null && (m.$1 > ver || (m.$1 == ver && m.$2.compareTo(dev) >= 0))) return;
    }

    final isNew = id == null;
    id ??= await _allocate(t.name);
    await _resolveUnique(t, row, id, gid, isNew: isNew);
    if (isNew) {
      if (t.counter != null) row[t.counter!] = 0;
      await look.write(
          'INSERT INTO ${t.name}(id, ${row.keys.join(', ')}) VALUES(?${', ?' * row.length})', [id, ...row.values]);
      await look.bind(t.name, id, gid);
      if (t.counter != null) _recount.add(id);
    } else {
      await look.write(
          'UPDATE ${t.name} SET ${row.keys.map((k) => '$k = ?').join(', ')} WHERE id = ?', [...row.values, id]);
    }
    await look.setMeta(t.name, id, ver, dev);
    if (t.derived.isNotEmpty) _derive.putIfAbsent(t.name, () => {}).add(id);
    for (final ref in t.refs.entries) {
      final parent = row[ref.key];
      if (parent is int && engine.spec.table(ref.value).derived.isNotEmpty) {
        _derive.putIfAbsent(ref.value, () => {}).add(parent);
      }
    }
  }

  static const _required = {
    'sale_items.sale_id',
    'stock_movements.product_id',
    'order_items.order_id',
    'payments.order_id',
  };

  Future<int> _allocate(String t) async {
    final next = _nextId[t] ??
        ((await txn.rawQuery('SELECT MAX(COALESCE((SELECT MAX(id) FROM $t), 0), '
                    'COALESCE((SELECT seq FROM sqlite_sequence WHERE name = ?), 0)) AS m', [t]))
                .first['m'] as num)
                .toInt() +
            1;
    _nextId[t] = next + 1;
    return next;
  }

  Future<int?> _sameLocalRow(SyncTable t, Map<String, Object?> row) async {
    if (row[t.matchOn.first] == null) return null;
    if (_big) await look._load(t.name);
    final r = await txn.rawQuery(
        'SELECT id FROM ${t.name} WHERE ${t.matchOn.map((c) => c == 'number' ? 'number = ?' : '$c IS ?${c == 'name' ? ' COLLATE NOCASE' : ''}').join(' AND ')} ORDER BY id',
        [for (final c in t.matchOn) row[c]]);
    for (final m in r) {
      if (await look.gidIfAny(t.name, m['id'] as int) == null) return m['id'] as int;
    }
    return null;
  }

  /// Dua HP bisa membuat nomor/nama yang sama sebelum sempat sinkron. Aturan
  /// yang sama di semua HP: identitas terkecil memakai nilai aslinya, yang lain
  /// diberi akhiran, sehingga hasil akhirnya seragam.
  Future<void> _resolveUnique(SyncTable t, Map<String, Object?> row, int id, String gid, {required bool isNew}) async {
    final col = t.unique;
    final value = col == null ? null : row[col] as String?;
    if (value == null || (t.activeOnlyUnique && row['is_active'] != 1)) return;
    final key = value.toLowerCase();
    int? other;
    if (_big) {
      final taken = _taken[t.name] ??= {
        for (final r in await txn.rawQuery(
            'SELECT id, $col AS v FROM ${t.name}${t.activeOnlyUnique ? ' WHERE is_active = 1' : ''}'))
          (r['v'] as String).toLowerCase(): r['id'] as int,
      };
      if (!isNew) taken.removeWhere((k, v) => v == id && k != key);
      other = taken[key];
      if (other == id) return;
    } else {
      final r = await txn.rawQuery(
          'SELECT id FROM ${t.name} WHERE $col = ? COLLATE NOCASE AND id != ?'
          '${t.activeOnlyUnique ? ' AND is_active = 1' : ''} LIMIT 1',
          [value, id]);
      other = r.firstOrNull?['id'] as int?;
    }
    if (other == null) {
      _taken[t.name]?[key] = id;
      return;
    }
    String suffixed(String g) => '$value-${g.substring(g.length - 3)}';
    final otherGid = await look.gidOf(t.name, other);
    if (otherGid.compareTo(gid) < 0) {
      row[col!] = suffixed(gid);
      _taken[t.name]?[suffixed(gid).toLowerCase()] = id;
    } else {
      await look.write('UPDATE ${t.name} SET $col = ? WHERE id = ?', [suffixed(otherGid), other]);
      _taken[t.name]?[suffixed(otherGid).toLowerCase()] = other;
      _taken[t.name]?[key] = id;
    }
  }

  Future<void> _stock(SyncTable t, List<Object?> s) async {
    final gid = s[0] as String, dev = s[1] as String, ver = (s[3] as num).toInt();
    if (await _isDead(t.name, gid)) return;
    final id = await look.idOf(t.name, gid);
    if (id == null) return _park('~stock', '$gid|$dev', s);
    final old = await txn.query('sync_stock',
        columns: ['ver'], where: 'row_id = ? AND dev = ?', whereArgs: [id, dev]);
    if (old.isNotEmpty && (old.first['ver'] as num) >= ver) return;
    await look.write('INSERT OR REPLACE INTO sync_stock(row_id, dev, total, ver) VALUES(?, ?, ?, ?)',
        [id, dev, (s[2] as num).toDouble(), ver]);
    _recount.add(id);
  }
}
