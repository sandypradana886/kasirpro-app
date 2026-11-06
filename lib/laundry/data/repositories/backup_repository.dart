import 'dart:convert';
import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../core/utils/business_exception.dart';
import '../db/app_database.dart';
import '../models/store_settings.dart';

/// Backup & restore seluruh data (termasuk daftar layanan) dalam satu file JSON.
class BackupRepository {
  BackupRepository(this.db);

  final Database db;

  static const String appId = 'laundryku_pos';
  static const int formatVersion = 1;

  /// Induk dulu untuk insert.
  static const List<String> _tablesParentFirst = [
    'services',
    'customers',
    'orders',
    'order_items',
    'payments',
    'expenses',
  ];

  Future<File> export(StoreSettings settings) async {
    final data = <String, Object?>{
      'app': appId,
      'format': formatVersion,
      'schema': AppDatabase.schemaVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'settings': settings.toJson(),
    };
    for (final table in _tablesParentFirst) {
      data[table] = await db.query(table);
    }
    final dir = await getTemporaryDirectory();
    final name = 'kasirpro-laundry-backup-${DateFormat('yyyyMMdd-HHmm').format(DateTime.now())}.json';
    final file = File(p.join(dir.path, name));
    await file.writeAsString(jsonEncode(data));
    return file;
  }

  Future<BackupPreview> inspect(File file) async {
    final Map<String, Object?> json;
    try {
      json = jsonDecode(await file.readAsString()) as Map<String, Object?>;
    } catch (_) {
      throw const BusinessException('File tidak bisa dibaca. Pastikan memilih file backup KasirPro Laundry (.json).');
    }
    if (json['app'] != appId) throw const BusinessException('File ini bukan backup KasirPro Laundry.');
    if ((json['schema'] as num? ?? 0) > AppDatabase.schemaVersion) {
      throw const BusinessException('Backup dibuat oleh versi aplikasi yang lebih baru. Perbarui aplikasi dulu.');
    }
    for (final t in _tablesParentFirst) {
      if (json[t] is! List) throw BusinessException('Backup tidak lengkap (tabel $t tidak ada).');
    }
    return BackupPreview(
      json: json,
      exportedAt: DateTime.tryParse(json['exportedAt'] as String? ?? ''),
      customerCount: (json['customers'] as List).length,
      orderCount: (json['orders'] as List).length,
    );
  }

  /// Mengganti SELURUH data dengan isi backup (atomik — gagal = data lama utuh).
  Future<StoreSettings> restore(BackupPreview preview) async {
    final json = preview.json;
    await db.transaction((txn) async {
      await AppDatabase.wipeTransactions(txn);
      await txn.delete('services');
      await txn.rawDelete("DELETE FROM sqlite_sequence WHERE name = 'services'");
      for (final table in _tablesParentFirst) {
        final batch = txn.batch();
        for (final row in (json[table] as List)) {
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
      {required this.json, required this.exportedAt, required this.customerCount, required this.orderCount});
  final Map<String, Object?> json;
  final DateTime? exportedAt;
  final int customerCount;
  final int orderCount;
}
