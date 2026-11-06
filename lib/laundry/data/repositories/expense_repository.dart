import 'package:sqflite/sqflite.dart';

import '../../core/utils/business_exception.dart';
import '../../core/utils/date_range.dart';
import '../models/expense.dart';

class ExpenseRepository {
  ExpenseRepository(this.db);

  final Database db;

  Future<List<Expense>> list(DayRange range) async {
    final rows = await db.query(
      'expenses',
      where: 'spent_at >= ? AND spent_at < ?',
      whereArgs: [range.start.millisecondsSinceEpoch, range.end.millisecondsSinceEpoch],
      orderBy: 'spent_at DESC, id DESC',
    );
    return rows.map(Expense.fromMap).toList();
  }

  Future<int> save(Expense e) async {
    if (e.amount <= 0) throw const BusinessException('Nominal pengeluaran harus lebih dari Rp0.');
    if (e.category.trim().isEmpty) throw const BusinessException('Pilih kategori pengeluaran.');
    final map = e.toMap();
    if (e.id == null) {
      return db.insert('expenses', {...map, 'created_at': DateTime.now().millisecondsSinceEpoch});
    }
    await db.update('expenses', map, where: 'id = ?', whereArgs: [e.id]);
    return e.id!;
  }

  Future<void> delete(int id) => db.delete('expenses', where: 'id = ?', whereArgs: [id]);
}
