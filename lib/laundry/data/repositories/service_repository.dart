import 'package:sqflite/sqflite.dart';

import '../../core/utils/business_exception.dart';
import '../models/service.dart';

class ServiceRepository {
  ServiceRepository(this.db);

  final Database db;

  Future<List<LaundryService>> list({bool activeOnly = true}) async {
    final rows = await db.query(
      'services',
      where: activeOnly ? 'is_active = 1' : null,
      orderBy: 'is_active DESC, sort_order, name COLLATE NOCASE',
    );
    return rows.map(LaundryService.fromMap).toList();
  }

  Future<LaundryService?> get(int id) async {
    final rows = await db.query('services', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : LaundryService.fromMap(rows.first);
  }

  Future<int> save(LaundryService s) async {
    if (s.name.trim().isEmpty) throw const BusinessException('Nama layanan wajib diisi.');
    if (s.price <= 0) throw const BusinessException('Harga harus lebih dari Rp0.');
    if (s.durationHours <= 0) throw const BusinessException('Lama pengerjaan minimal 1 jam.');
    final now = DateTime.now().millisecondsSinceEpoch;
    final map = {...s.toMap(), 'name': s.name.trim(), 'updated_at': now};
    if (s.id == null) {
      final maxRow = await db.rawQuery('SELECT COALESCE(MAX(sort_order), 0) + 1 AS n FROM services');
      return db.insert('services', {...map, 'sort_order': maxRow.first['n'], 'created_at': now});
    }
    await db.update('services', map, where: 'id = ?', whereArgs: [s.id]);
    return s.id!;
  }

  /// Layanan tidak dihapus permanen agar nota lama tetap utuh; cukup dinonaktifkan.
  Future<void> setActive(int id, bool active) => db.update(
        'services',
        {'is_active': active ? 1 : 0, 'updated_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [id],
      );

  Future<void> reorder(List<int> idsInOrder) async {
    await db.transaction((txn) async {
      for (var i = 0; i < idsInOrder.length; i++) {
        await txn.update('services', {'sort_order': i + 1}, where: 'id = ?', whereArgs: [idsInOrder[i]]);
      }
    });
  }
}
