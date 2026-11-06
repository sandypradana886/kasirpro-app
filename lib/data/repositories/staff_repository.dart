import 'package:sqflite/sqflite.dart';

import '../../core/business/business.dart';
import '../../core/utils/business_exception.dart';
import '../../core/utils/date_range.dart';
import '../models/staff.dart';

class StaffRepository {
  StaffRepository(this.db);

  final Database db;

  Future<List<Staff>> list({bool activeOnly = false}) async {
    final rows = await db.query(
      'staff',
      where: activeOnly ? 'is_active = 1' : null,
      orderBy: 'is_active DESC, name COLLATE NOCASE',
    );
    return rows.map(Staff.fromMap).toList();
  }

  void _validate(Staff s) {
    if (s.name.trim().isEmpty) throw BusinessException('Nama ${biz.staffLower} wajib diisi.');
    if (s.commissionPercent < 0 || s.commissionPercent > 100) {
      throw const BusinessException('Komisi harus 0–100%.');
    }
  }

  Future<int> create(Staff s) async {
    _validate(s);
    return db.insert('staff', s.toMap());
  }

  Future<void> update(Staff s) async {
    if (s.id == null) throw BusinessException('${biz.staffTitle ?? 'Karyawan'} tidak ditemukan.');
    _validate(s);
    await db.update('staff', s.toMap()..remove('created_at'), where: 'id = ?', whereArgs: [s.id]);
  }

  /// Karyawan tidak dihapus agar riwayat komisinya tetap utuh — cukup dinonaktifkan.
  Future<void> setActive(int id, bool active) =>
      db.update('staff', {'is_active': active ? 1 : 0}, where: 'id = ?', whereArgs: [id]);

  /// Rekap komisi per karyawan untuk transaksi selesai dalam [range].
  Future<List<StaffCommission>> commissions(DayRange range) async {
    final rows = await db.rawQuery('''
      SELECT si.staff_id, MAX(si.staff_name) AS name, SUM(si.qty) AS qty,
             SUM(si.line_total) AS revenue, SUM(si.commission_amount) AS commission
      FROM sale_items si JOIN sales s ON s.id = si.sale_id
      WHERE s.status = 'completed' AND si.staff_id IS NOT NULL AND s.created_at >= ? AND s.created_at < ?
      GROUP BY si.staff_id
      ORDER BY commission DESC, revenue DESC
    ''', [range.start.millisecondsSinceEpoch, range.end.millisecondsSinceEpoch]);
    return rows
        .map((r) => StaffCommission(
              staffId: (r['staff_id'] as num?)?.toInt(),
              name: r['name'] as String? ?? '-',
              itemCount: (r['qty'] as num).toDouble(),
              revenue: (r['revenue'] as num).toInt(),
              commission: (r['commission'] as num).toInt(),
            ))
        .toList();
  }
}
