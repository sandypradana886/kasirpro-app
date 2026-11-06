import 'dart:convert';
import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/utils/business_exception.dart';
import '../../core/business/business.dart';
import '../db/app_database.dart';
import '../models/store_settings.dart';

/// Backup & restore dalam satu file JSON.
///
/// Catatan: foto produk tidak ikut dibackup (hanya path-nya). Setelah restore
/// di HP lain, produk akan tampil dengan placeholder.
class BackupRepository {
  BackupRepository(this.db);

  final Database db;

  static const String appId = 'kasirpro';
  static const int formatVersion = 1;

  /// Urutan induk dulu untuk insert.
  static const List<String> _tablesParentFirst = [
    'categories',
    'products',
    'staff',
    'sales',
    'sale_items',
    'stock_movements',
    'open_orders',
  ];

  Future<File> export(StoreSettings settings) async {
    final data = <String, Object?>{
      'app': appId,
      'format': formatVersion,
      'schema': AppDatabase.schemaVersion,
      'business': Biz.current.type.name,
      'exportedAt': DateTime.now().toIso8601String(),
      'settings': settings.toJson(),
    };
    for (final table in _tablesParentFirst) {
      data[table] = await db.query(table);
    }
    final dir = await getTemporaryDirectory();
    final name = 'kasirpro-${Biz.current.type.name}-backup-${DateFormat('yyyyMMdd-HHmm').format(DateTime.now())}.json';
    final file = File(p.join(dir.path, name));
    await file.writeAsString(jsonEncode(data));
    return file;
  }

  /// Membaca & memvalidasi file backup tanpa mengubah data.
  Future<BackupPreview> inspect(File file) async {
    final Map<String, Object?> json;
    try {
      json = jsonDecode(await file.readAsString()) as Map<String, Object?>;
    } catch (_) {
      throw const BusinessException('File tidak bisa dibaca. Pastikan memilih file backup KasirPro Cell (.json).');
    }
    if (json['app'] != appId) {
      throw const BusinessException('File ini bukan backup KasirPro Cell.');
    }
    final business = json['business'] as String?;
    if (business != null && business != Biz.current.type.name) {
      final from = Businesses.all.where((b) => b.type.name == business).firstOrNull?.title ?? business;
      throw BusinessException(
          'Backup ini dari usaha "$from". Pindah ke jenis usaha itu dulu (Lainnya → Ganti jenis usaha), lalu pulihkan.');
    }
    if ((json['schema'] as num? ?? 0) > AppDatabase.schemaVersion) {
      throw const BusinessException('Backup dibuat oleh versi aplikasi yang lebih baru. Perbarui aplikasi dulu.');
    }
    for (final t in _tablesParentFirst) {
      if (t == 'open_orders' || t == 'staff') continue; // opsional
      if (json[t] is! List) throw BusinessException('Backup tidak lengkap (tabel $t tidak ada).');
    }
    return BackupPreview(
      json: json,
      exportedAt: DateTime.tryParse(json['exportedAt'] as String? ?? ''),
      productCount: (json['products'] as List).length,
      saleCount: (json['sales'] as List).length,
    );
  }

  /// Mengganti SELURUH data dengan isi backup (atomik — gagal = data lama utuh).
  Future<StoreSettings> restore(BackupPreview preview) async {
    final json = preview.json;
    await db.transaction((txn) async {
      await AppDatabase.wipe(txn);
      for (final table in _tablesParentFirst) {
        final batch = txn.batch();
        for (final row in (json[table] as List? ?? const [])) {
          batch.insert(table, Map<String, Object?>.from(row as Map));
        }
        await batch.commit(noResult: true);
      }
    });
    final s = json['settings'];
    return s is Map ? StoreSettings.fromJson(Map<String, Object?>.from(s)) : const StoreSettings();
  }
}

class BackupPreview {
  const BackupPreview(
      {required this.json, required this.exportedAt, required this.productCount, required this.saleCount});
  final Map<String, Object?> json;
  final DateTime? exportedAt;
  final int productCount;
  final int saleCount;
}
