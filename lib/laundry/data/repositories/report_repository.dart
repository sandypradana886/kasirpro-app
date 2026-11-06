import 'package:sqflite/sqflite.dart';

import '../../core/utils/date_range.dart';
import '../../core/utils/formatters.dart';
import '../models/order.dart';
import '../models/service.dart';

/// Satu titik data grafik.
class SeriesPoint {
  const SeriesPoint({required this.label, required this.detail, required this.value});

  /// Label sumbu pendek (mis. "Sen", "12").
  final String label;

  /// Label lengkap saat batang dipilih (mis. "Senin, 12 Okt").
  final String detail;
  final int value;
}

class ServiceStat {
  const ServiceStat(
      {required this.name, required this.unit, required this.qty, required this.revenue, required this.orders});
  final String name;
  final ServiceUnit unit;
  final double qty;
  final int revenue;
  final int orders;
}

class AmountByLabel {
  const AmountByLabel(this.label, this.amount);
  final String label;
  final int amount;
}

/// Ringkasan laporan untuk satu rentang tanggal.
///
/// Dua sudut pandang uang yang sengaja dipisah:
/// - **Omzet**: nilai nota yang DITERIMA pada periode ini (tanpa yang dibatalkan),
///   dibayar atau belum.
/// - **Uang masuk**: pembayaran yang benar-benar DITERIMA pada periode ini
///   (DP, pelunasan, dikurangi pengembalian dana), apa pun tanggal notanya.
/// Laba kas = uang masuk − pengeluaran.
class ReportSummary {
  const ReportSummary({
    required this.range,
    required this.orderCount,
    required this.omzet,
    required this.cashIn,
    required this.expenses,
    required this.kg,
    required this.pickedUp,
    required this.cancelled,
    required this.byMethod,
    required this.expenseByCategory,
    required this.topServices,
    required this.cashSeries,
    required this.omzetSeries,
  });

  final DayRange range;
  final int orderCount;
  final int omzet;
  final int cashIn;
  final int expenses;
  final double kg;
  final int pickedUp;
  final int cancelled;
  final Map<PaymentMethod, int> byMethod;
  final List<AmountByLabel> expenseByCategory;
  final List<ServiceStat> topServices;
  final List<SeriesPoint> cashSeries;
  final List<SeriesPoint> omzetSeries;

  int get cashProfit => cashIn - expenses;
  int get averageOrder => orderCount == 0 ? 0 : omzet ~/ orderCount;
}

class ReportRepository {
  ReportRepository(this.db);

  final Database db;

  Future<ReportSummary> summary(DayRange range, {int topLimit = 5}) async {
    final s = range.start.millisecondsSinceEpoch;
    final e = range.end.millisecondsSinceEpoch;

    final orders = await db.rawQuery('''
      SELECT
        SUM(CASE WHEN status != 'cancelled' THEN 1 ELSE 0 END) AS n,
        SUM(CASE WHEN status != 'cancelled' THEN total ELSE 0 END) AS omzet,
        SUM(CASE WHEN status = 'cancelled' THEN 1 ELSE 0 END) AS cancelled
      FROM orders WHERE created_at >= ? AND created_at < ?
    ''', [s, e]);
    final picked = await db.rawQuery(
      "SELECT COUNT(*) AS n FROM orders WHERE status = 'done' AND picked_up_at >= ? AND picked_up_at < ?",
      [s, e],
    );
    final kgRow = await db.rawQuery('''
      SELECT SUM(i.qty) AS kg FROM order_items i JOIN orders o ON o.id = i.order_id
      WHERE o.status != 'cancelled' AND i.unit = 'kg' AND o.created_at >= ? AND o.created_at < ?
    ''', [s, e]);
    final methods = await db.rawQuery(
      'SELECT method, SUM(amount) AS amount FROM payments WHERE created_at >= ? AND created_at < ? GROUP BY method',
      [s, e],
    );
    final exp = await db.rawQuery(
      'SELECT category, SUM(amount) AS amount FROM expenses WHERE spent_at >= ? AND spent_at < ? '
      'GROUP BY category ORDER BY amount DESC',
      [s, e],
    );
    final top = topLimit <= 0 ? const <Map<String, Object?>>[] : await db.rawQuery('''
      SELECT i.service_name AS name, i.unit AS unit, SUM(i.qty) AS qty, SUM(i.line_total) AS revenue,
             COUNT(DISTINCT i.order_id) AS orders
      FROM order_items i JOIN orders o ON o.id = i.order_id
      WHERE o.status != 'cancelled' AND o.created_at >= ? AND o.created_at < ?
      GROUP BY i.service_name, i.unit ORDER BY revenue DESC LIMIT ?
    ''', [s, e, topLimit]);

    final payRows = await db.rawQuery(
      'SELECT created_at AS at, amount FROM payments WHERE created_at >= ? AND created_at < ?',
      [s, e],
    );
    final omzetRows = await db.rawQuery(
      "SELECT created_at AS at, total AS amount FROM orders WHERE status != 'cancelled' AND created_at >= ? AND created_at < ?",
      [s, e],
    );

    final byMethod = <PaymentMethod, int>{};
    var cashIn = 0;
    for (final r in methods) {
      final amount = (r['amount'] as int?) ?? 0;
      byMethod[PaymentMethod.fromCode(r['method'] as String?)] = amount;
      cashIn += amount;
    }
    final expenseList = exp.map((r) => AmountByLabel(r['category'] as String, (r['amount'] as int?) ?? 0)).toList();
    final o = orders.first;

    return ReportSummary(
      range: range,
      orderCount: (o['n'] as int?) ?? 0,
      omzet: (o['omzet'] as int?) ?? 0,
      cancelled: (o['cancelled'] as int?) ?? 0,
      pickedUp: (picked.first['n'] as int?) ?? 0,
      kg: (kgRow.first['kg'] as num?)?.toDouble() ?? 0,
      cashIn: cashIn,
      expenses: expenseList.fold(0, (a, x) => a + x.amount),
      byMethod: byMethod,
      expenseByCategory: expenseList,
      topServices: top
          .map((r) => ServiceStat(
                name: r['name'] as String,
                unit: ServiceUnit.fromCode(r['unit'] as String?),
                qty: (r['qty'] as num?)?.toDouble() ?? 0,
                revenue: (r['revenue'] as int?) ?? 0,
                orders: (r['orders'] as int?) ?? 0,
              ))
          .toList(),
      cashSeries: _bucket(range, payRows),
      omzetSeries: _bucket(range, omzetRows),
    );
  }

  /// Total piutang saat ini (semua nota yang belum lunas).
  Future<({int amount, int count})> outstanding() async {
    final rows = await db.rawQuery(
      "SELECT SUM(total - paid_amount) AS amount, COUNT(*) AS n FROM orders "
      "WHERE status != 'cancelled' AND paid_amount < total",
    );
    return (amount: (rows.first['amount'] as int?) ?? 0, count: (rows.first['n'] as int?) ?? 0);
  }

  /// Per jam untuk satu hari, per hari untuk ≤ 62 hari, selain itu per bulan.
  List<SeriesPoint> _bucket(DayRange range, List<Map<String, Object?>> rows) {
    final days = range.dayCount;
    if (days <= 1) {
      final values = List<int>.filled(24, 0);
      for (final r in rows) {
        values[DateTime.fromMillisecondsSinceEpoch(r['at'] as int).hour] += (r['amount'] as int?) ?? 0;
      }
      // Jam operasional umum 06–22 agar grafik tidak terlalu rapat.
      return [
        for (var h = 6; h <= 22; h++)
          SeriesPoint(
              label: h.toString().padLeft(2, '0'),
              detail: 'Pukul ${h.toString().padLeft(2, '0')}.00',
              value: values[h]),
      ];
    }
    if (days <= 62) {
      final values = <DateTime, int>{};
      for (final r in rows) {
        final d = startOfDay(DateTime.fromMillisecondsSinceEpoch(r['at'] as int));
        values[d] = (values[d] ?? 0) + ((r['amount'] as int?) ?? 0);
      }
      final out = <SeriesPoint>[];
      var d = range.start;
      while (d.isBefore(range.end)) {
        out.add(SeriesPoint(
          label: days <= 7 ? weekdayShort(d) : '${d.day}',
          detail: dateLong(d),
          value: values[d] ?? 0,
        ));
        d = DateTime(d.year, d.month, d.day + 1);
      }
      return out;
    }
    final values = <DateTime, int>{};
    for (final r in rows) {
      final t = DateTime.fromMillisecondsSinceEpoch(r['at'] as int);
      final m = DateTime(t.year, t.month);
      values[m] = (values[m] ?? 0) + ((r['amount'] as int?) ?? 0);
    }
    final out = <SeriesPoint>[];
    var m = DateTime(range.start.year, range.start.month);
    while (m.isBefore(range.end)) {
      out.add(SeriesPoint(label: monthShort(m), detail: monthShort(m), value: values[m] ?? 0));
      m = DateTime(m.year, m.month + 1);
    }
    return out;
  }
}
