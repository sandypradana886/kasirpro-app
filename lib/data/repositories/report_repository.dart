import 'package:sqflite/sqflite.dart';

import '../../core/utils/date_range.dart';
import '../../core/utils/formatters.dart';
import '../models/sale.dart';

class SeriesPoint {
  const SeriesPoint({required this.label, required this.detail, required this.value});

  /// Label sumbu pendek (mis. "Sen", "12", "08").
  final String label;

  /// Label lengkap saat batang dipilih (mis. "Senin, 12 Okt").
  final String detail;
  final int value;
}

class TopProduct {
  const TopProduct(
      {required this.productId, required this.name, required this.unit, required this.qty, required this.revenue});
  final int? productId;
  final String name;
  final String unit;
  final double qty;

  /// Pendapatan dari produk ini (setelah diskon item, sebelum diskon transaksi).
  final int revenue;
}

class MethodBreakdown {
  const MethodBreakdown({required this.method, required this.count, required this.total});
  final PaymentMethod method;
  final int count;
  final int total;
}

/// Ringkasan laporan. Hanya transaksi berstatus "completed" yang dihitung.
///
/// - Omzet       = Σ total transaksi (setelah diskon, termasuk layanan & pajak)
/// - Laba kotor  = Omzet − pajak − Σ harga modal menu terjual (snapshot saat transaksi)
/// - Laba bersih TIDAK dihitung karena biaya operasional belum dicatat.
class ReportSummary {
  const ReportSummary({
    required this.range,
    required this.revenue,
    required this.transactionCount,
    required this.itemsSold,
    required this.costOfGoods,
    required this.discountTotal,
    this.serviceTotal = 0,
    this.taxTotal = 0,
    required this.voidedCount,
    required this.series,
    required this.topProducts,
    required this.byMethod,
  });

  final DayRange range;
  final int revenue;
  final int transactionCount;
  final double itemsSold;
  final int costOfGoods;
  final int discountTotal;
  final int serviceTotal;

  /// Pajak (PB1) yang dipungut — milik negara, tidak dihitung sebagai laba.
  final int taxTotal;
  final int voidedCount;
  final List<SeriesPoint> series;
  final List<TopProduct> topProducts;
  final List<MethodBreakdown> byMethod;

  int get grossProfit => revenue - taxTotal - costOfGoods;
  int get averagePerTransaction => transactionCount == 0 ? 0 : revenue ~/ transactionCount;

  /// Margin laba kotor dalam persen (0–100).
  double get grossMarginPercent => revenue - taxTotal <= 0 ? 0 : grossProfit * 100 / (revenue - taxTotal);
}

class ReportRepository {
  ReportRepository(this.db);

  final Database db;

  Future<ReportSummary> summary(DayRange range, {int topLimit = 5}) async {
    final s = range.start.millisecondsSinceEpoch;
    final e = range.end.millisecondsSinceEpoch;

    final totals = (await db.rawQuery('''
      SELECT COUNT(*) AS cnt, COALESCE(SUM(total), 0) AS revenue, COALESCE(SUM(cost_total), 0) AS cost,
             COALESCE(SUM(item_qty), 0) AS qty,
             COALESCE(SUM(discount_amount), 0) AS tx_disc,
             COALESCE(SUM(service_amount), 0) AS service, COALESCE(SUM(tax_amount), 0) AS tax
      FROM sales WHERE status = 'completed' AND created_at >= ? AND created_at < ?
    ''', [s, e])).first;

    final lineDisc = (await db.rawQuery('''
      SELECT COALESCE(SUM(si.discount_amount), 0) AS d
      FROM sale_items si JOIN sales s ON s.id = si.sale_id
      WHERE s.status = 'completed' AND s.created_at >= ? AND s.created_at < ?
    ''', [s, e])).first;

    final voided = (await db.rawQuery(
      "SELECT COUNT(*) AS n FROM sales WHERE status = 'voided' AND created_at >= ? AND created_at < ?",
      [s, e],
    ))
        .first;

    final methodRows = await db.rawQuery('''
      SELECT payment_method, COUNT(*) AS cnt, COALESCE(SUM(total), 0) AS total
      FROM sales WHERE status = 'completed' AND created_at >= ? AND created_at < ?
      GROUP BY payment_method
    ''', [s, e]);
    final byMethodMap = {
      for (final r in methodRows)
        PaymentMethod.fromCode(r['payment_method'] as String): MethodBreakdown(
          method: PaymentMethod.fromCode(r['payment_method'] as String),
          count: (r['cnt'] as num).toInt(),
          total: (r['total'] as num).toInt(),
        ),
    };
    final byMethod = [
      for (final m in PaymentMethod.values) byMethodMap[m] ?? MethodBreakdown(method: m, count: 0, total: 0),
    ];

    final top = await topProducts(range, limit: topLimit);

    final saleRows = await db.rawQuery(
      "SELECT created_at, total FROM sales WHERE status = 'completed' AND created_at >= ? AND created_at < ?",
      [s, e],
    );

    return ReportSummary(
      range: range,
      revenue: (totals['revenue'] as num).toInt(),
      transactionCount: (totals['cnt'] as num).toInt(),
      itemsSold: (totals['qty'] as num).toDouble(),
      costOfGoods: (totals['cost'] as num).toInt(),
      discountTotal: (totals['tx_disc'] as num).toInt() + (lineDisc['d'] as num).toInt(),
      serviceTotal: (totals['service'] as num).toInt(),
      taxTotal: (totals['tax'] as num).toInt(),
      voidedCount: (voided['n'] as num).toInt(),
      series: _bucket(range, saleRows),
      topProducts: top,
      byMethod: byMethod,
    );
  }

  Future<List<TopProduct>> topProducts(DayRange range, {int limit = 5}) async {
    final rows = await db.rawQuery('''
      SELECT si.product_id, MAX(si.product_name) AS name, MAX(si.unit) AS unit,
             SUM(si.qty) AS qty, SUM(si.line_total) AS revenue
      FROM sale_items si JOIN sales s ON s.id = si.sale_id
      WHERE s.status = 'completed' AND s.created_at >= ? AND s.created_at < ?
      GROUP BY si.product_id
      ORDER BY revenue DESC
      LIMIT ?
    ''', [range.start.millisecondsSinceEpoch, range.end.millisecondsSinceEpoch, limit]);
    return rows
        .map((r) => TopProduct(
              productId: r['product_id'] as int?,
              name: r['name'] as String,
              unit: r['unit'] as String,
              qty: (r['qty'] as num).toDouble(),
              revenue: (r['revenue'] as num).toInt(),
            ))
        .toList();
  }

  /// Menyusun data grafik:
  /// - 1 hari     → per 2 jam (12 batang)
  /// - ≤ 31 hari  → per hari
  /// - lebih lama → per bulan
  List<SeriesPoint> _bucket(DayRange range, List<Map<String, Object?>> rows) {
    final points = <DateTime, int>{};
    final days = range.dayCount;

    DateTime keyOf(DateTime t) {
      if (days <= 1) return DateTime(t.year, t.month, t.day, (t.hour ~/ 2) * 2);
      if (days <= 31) return DateTime(t.year, t.month, t.day);
      return DateTime(t.year, t.month);
    }

    final keys = <DateTime>[];
    if (days <= 1) {
      for (var h = 0; h < 24; h += 2) {
        keys.add(DateTime(range.start.year, range.start.month, range.start.day, h));
      }
    } else if (days <= 31) {
      var d = range.start;
      while (d.isBefore(range.end)) {
        keys.add(d);
        d = DateTime(d.year, d.month, d.day + 1);
      }
    } else {
      var m = DateTime(range.start.year, range.start.month);
      while (m.isBefore(range.end)) {
        keys.add(m);
        m = DateTime(m.year, m.month + 1);
      }
    }
    for (final k in keys) {
      points[k] = 0;
    }
    for (final r in rows) {
      final t = DateTime.fromMillisecondsSinceEpoch((r['created_at'] as num).toInt());
      final k = keyOf(t);
      points[k] = (points[k] ?? 0) + (r['total'] as num).toInt();
    }

    return [
      for (final k in keys)
        SeriesPoint(
          label: days <= 1
              ? k.hour.toString().padLeft(2, '0')
              : days <= 7
                  ? weekdayShort(k)
                  : days <= 31
                      ? '${k.day}'
                      : monthShort(k),
          detail: days <= 1
              ? 'Pukul ${k.hour.toString().padLeft(2, '0')}.00–${(k.hour + 1).toString().padLeft(2, '0')}.59'
              : days <= 31
                  ? dateLong(k)
                  : monthShort(k),
          value: points[k] ?? 0,
        ),
    ];
  }
}
