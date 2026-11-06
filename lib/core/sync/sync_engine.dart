import 'dart:convert';
import 'dart:io' show gzip;

import 'package:sqflite/sqflite.dart';

/// Apa yang disinkronkan untuk satu modul (aplikasi kasir per jenis usaha,
/// atau modul Laundry).
class SyncSpec {
  const SyncSpec({required this.key, required this.tablesParentFirst, required this.settingsPrefKey});

  /// Nama jenis usaha, mis. "kafe" — juga awalan nama file di Google Drive.
  final String key;

  /// Urutan induk dulu (untuk insert); hapus memakai urutan terbalik.
  final List<String> tablesParentFirst;

  /// Kunci SharedPreferences berisi pengaturan toko (JSON) yang ikut dibackup.
  final String settingsPrefKey;

  List<String> get tablesChildFirst => tablesParentFirst.reversed.toList();
}

/// Mencatat setiap baris yang berubah lewat trigger SQLite, sehingga backup
/// cukup mengirim baris yang berubah (delta), bukan seluruh database.
abstract final class ChangeTracker {
  /// Membuat tabel catatan & trigger bila belum ada. Aman dipanggil setiap
  /// kali database dibuka.
  static Future<void> ensure(DatabaseExecutor db, List<String> tables) async {
    await db.execute('CREATE TABLE IF NOT EXISTS change_log('
        'seq INTEGER PRIMARY KEY AUTOINCREMENT, tbl TEXT NOT NULL, row_id INTEGER NOT NULL, op TEXT NOT NULL)');
    await db.execute('CREATE TABLE IF NOT EXISTS sync_flags(k TEXT PRIMARY KEY, v INTEGER NOT NULL)');
    await db.execute("INSERT OR IGNORE INTO sync_flags(k, v) VALUES('muted', 0)");
    for (final t in tables) {
      for (final (event, ref, op) in [('INSERT', 'NEW', 'u'), ('UPDATE', 'NEW', 'u'), ('DELETE', 'OLD', 'd')]) {
        await db.execute('CREATE TRIGGER IF NOT EXISTS trk_${t}_${event.toLowerCase()} AFTER $event ON $t '
            "WHEN (SELECT v FROM sync_flags WHERE k = 'muted') = 0 "
            "BEGIN INSERT INTO change_log(tbl, row_id, op) VALUES('$t', $ref.id, '$op'); END");
      }
    }
  }

  static Future<int> pendingCount(DatabaseExecutor db) async {
    final r = await db.rawQuery('SELECT COUNT(*) AS n FROM change_log');
    return (r.first['n'] as num).toInt();
  }

  /// Saat memulihkan, perubahan tidak boleh tercatat sebagai perubahan lokal.
  static Future<void> setMuted(DatabaseExecutor db, bool muted) =>
      db.rawUpdate("UPDATE sync_flags SET v = ? WHERE k = 'muted'", [muted ? 1 : 0]);
}

/// Isi satu file backup: snapshot (semua data) atau delta (yang berubah saja).
class SyncPayload {
  SyncPayload({
    required this.kind,
    required this.business,
    required this.device,
    required this.createdAt,
    required this.tables,
    this.deletes = const {},
    this.settings,
  });

  static const int version = 1;

  final String kind; // 'snap' | 'delta'
  final String business;
  final String device;
  final DateTime createdAt;
  final Map<String, List<Map<String, Object?>>> tables;
  final Map<String, List<int>> deletes;
  final String? settings;

  bool get isSnapshot => kind == 'snap';
  int get rowCount =>
      tables.values.fold<int>(0, (a, l) => a + l.length) + deletes.values.fold<int>(0, (a, l) => a + l.length);

  List<int> encode() => gzip.encode(utf8.encode(jsonEncode({
        'v': version,
        'kind': kind,
        'business': business,
        'device': device,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'tables': tables,
        'deletes': deletes,
        if (settings != null) 'settings': settings,
      })));

  factory SyncPayload.decode(List<int> bytes) {
    final j = jsonDecode(utf8.decode(gzip.decode(bytes))) as Map<String, Object?>;
    return SyncPayload(
      kind: j['kind'] as String,
      business: j['business'] as String,
      device: j['device'] as String,
      createdAt: DateTime.fromMillisecondsSinceEpoch((j['createdAt'] as num).toInt()),
      tables: {
        for (final e in ((j['tables'] as Map?) ?? const {}).entries)
          e.key as String: [for (final r in e.value as List) Map<String, Object?>.from(r as Map)],
      },
      deletes: {
        for (final e in ((j['deletes'] as Map?) ?? const {}).entries)
          e.key as String: [for (final id in e.value as List) (id as num).toInt()],
      },
      settings: j['settings'] as String?,
    );
  }
}

/// Membaca perubahan lokal & menerapkan backup ke database.
class SyncEngine {
  SyncEngine(this.db, this.spec);

  final Database db;
  final SyncSpec spec;

  /// Seluruh isi tabel (untuk snapshot).
  Future<Map<String, List<Map<String, Object?>>>> readAll() async => {
        for (final t in spec.tablesParentFirst) t: await db.query(t, orderBy: 'id'),
      };

  /// Perubahan sejak backup terakhir: baris terbaru untuk yang diubah, id untuk
  /// yang dihapus. Mengembalikan juga seq terakhir yang sudah terbaca.
  Future<(Map<String, List<Map<String, Object?>>>, Map<String, List<int>>, int)> readChanges() async {
    final log = await db.rawQuery('SELECT seq, tbl, row_id, op FROM change_log ORDER BY seq');
    if (log.isEmpty) return (<String, List<Map<String, Object?>>>{}, <String, List<int>>{}, 0);
    final last = <String, Map<int, String>>{};
    var maxSeq = 0;
    for (final r in log) {
      maxSeq = (r['seq'] as num).toInt();
      last.putIfAbsent(r['tbl'] as String, () => {})[(r['row_id'] as num).toInt()] = r['op'] as String;
    }
    final upserts = <String, List<Map<String, Object?>>>{};
    final deletes = <String, List<int>>{};
    for (final t in spec.tablesParentFirst) {
      final ops = last[t];
      if (ops == null) continue;
      final ids = ops.keys.toList();
      final rows = <Map<String, Object?>>[];
      for (var i = 0; i < ids.length; i += 500) {
        final chunk = ids.sublist(i, i + 500 > ids.length ? ids.length : i + 500);
        rows.addAll(await db.query(t, where: 'id IN (${List.filled(chunk.length, '?').join(',')})', whereArgs: chunk));
      }
      final present = {for (final r in rows) (r['id'] as num).toInt()};
      if (rows.isNotEmpty) upserts[t] = rows;
      final gone = [for (final id in ids) if (!present.contains(id)) id];
      if (gone.isNotEmpty) deletes[t] = gone;
    }
    return (upserts, deletes, maxSeq);
  }

  /// Menghapus catatan yang sudah berhasil dibackup.
  Future<void> clearChanges(int upToSeq) => db.delete('change_log', where: 'seq <= ?', whereArgs: [upToSeq]);

  /// Memulihkan: snapshot menggantikan semua data, lalu delta-delta sesudahnya
  /// diterapkan berurutan. Dijalankan dalam satu transaksi — gagal = data lama utuh.
  Future<void> restore(SyncPayload snapshot, List<SyncPayload> deltas) async {
    await ChangeTracker.ensure(db, spec.tablesParentFirst);
    await db.transaction((txn) async {
      await txn.execute('PRAGMA defer_foreign_keys = ON');
      await ChangeTracker.setMuted(txn, true);
      for (final t in spec.tablesChildFirst) {
        await txn.delete(t);
      }
      await _apply(txn, snapshot);
      for (final d in deltas) {
        await _apply(txn, d);
      }
      await txn.delete('change_log');
      await ChangeTracker.setMuted(txn, false);
    });
  }

  Future<void> _apply(Transaction txn, SyncPayload p) async {
    for (final t in spec.tablesChildFirst) {
      final ids = p.deletes[t];
      if (ids == null) continue;
      for (final id in ids) {
        await txn.delete(t, where: 'id = ?', whereArgs: [id]);
      }
    }
    for (final t in spec.tablesParentFirst) {
      final rows = p.tables[t];
      if (rows == null) continue;
      for (final row in rows) {
        // UPDATE dulu, INSERT bila belum ada. Tidak memakai INSERT OR REPLACE
        // karena REPLACE menghapus baris lama dan ikut menghapus anaknya (cascade).
        final n = await txn.update(t, row, where: 'id = ?', whereArgs: [row['id']]);
        if (n == 0) await txn.insert(t, row);
      }
    }
  }
}
