import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ads/ads.dart';
import '../../core/business/business.dart';
import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/date_range.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/bar_chart.dart';
import '../../core/widgets/common.dart';
import '../../data/models/sale.dart';
import '../../data/models/staff.dart';
import '../../data/repositories/report_repository.dart';
import '../sales/sale_tile.dart';

/// Laporan — menonjolkan metrik dan tren.
/// Omzet, laba kotor, dan laba bersih dibedakan dengan jelas.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  ReportPeriod _period = ReportPeriod.last7;
  DayRange? _custom;

  DayRange get _range => _period == ReportPeriod.custom
      ? (_custom ?? ReportPeriod.last7.rangeFor(DateTime.now())!)
      : _period.rangeFor(DateTime.now())!;

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: now,
      initialDateRange: DateTimeRange(start: _range.start, end: _range.lastDay),
      helpText: 'Pilih rentang tanggal',
      saveText: 'Terapkan',
    );
    if (picked == null) return;
    setState(() {
      _period = ReportPeriod.custom;
      _custom = DayRange.dates(picked.start, picked.end);
    });
  }

  @override
  Widget build(BuildContext context) {
    final range = _range;
    final report = ref.watch(reportProvider(range));

    return Scaffold(
      appBar: AppBar(title: const Text('Laporan')),
      body: RefreshIndicator(
        onRefresh: () async => ref.read(dataVersionProvider.notifier).bump(),
        child: ListView(
          padding: const EdgeInsets.only(bottom: Space.xxl),
          children: [
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: Space.page),
                children: [
                  for (final p in ReportPeriod.values)
                    Padding(
                      padding: const EdgeInsets.only(right: Space.s),
                      child: ChoiceChip(
                        avatar: p == ReportPeriod.custom ? const Icon(Icons.date_range_rounded, size: 18) : null,
                        label: Text(p.label),
                        selected: _period == p,
                        onSelected: (_) => p == ReportPeriod.custom ? _pickRange() : setState(() => _period = p),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, 0),
              child: Text(range.label, style: TextStyle(color: context.palette.muted, fontWeight: FontWeight.w600)),
            ),
            report.when(
              loading: () => const Padding(padding: EdgeInsets.all(Space.xxl * 2), child: LoadingState()),
              error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(reportProvider(range))),
              data: (r) => _ReportBody(report: r),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportBody extends ConsumerWidget {
  const _ReportBody({required this.report});
  final ReportSummary report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = report;
    final palette = context.palette;
    final sales = ref.watch(salesListProvider(SaleQuery(start: r.range.start, end: r.range.end)));
    final commissions =
        biz.hasStaff ? ref.watch(commissionProvider(r.range)) : const AsyncValue.data(<StaffCommission>[]);

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.page, Space.m, Space.page, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Metrik utama: omzet dibuat paling menonjol
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Omzet', style: TextStyle(color: palette.muted, fontWeight: FontWeight.w600)),
                AnimatedAmount(value: r.revenue, format: rupiah, style: context.text.headlineMedium),
                Text('Total uang penjualan setelah diskon', style: TextStyle(color: palette.muted, fontSize: 12.5)),
                const SizedBox(height: Space.l),
                SalesBarChart(points: r.series, highlightLast: r.range.dayCount > 1),
              ],
            ),
          ),
          const SizedBox(height: Space.s),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: Space.s,
            crossAxisSpacing: Space.s,
            childAspectRatio: 1.9,
            children: [
              _MetricTile(
                icon: Icons.savings_outlined,
                label: 'Laba kotor (estimasi)',
                value: rupiah(r.grossProfit),
                sub: 'Margin ${r.grossMarginPercent.toStringAsFixed(1)}%',
                color: r.grossProfit < 0 ? palette.danger : palette.success,
              ),
              _MetricTile(
                icon: Icons.receipt_long_outlined,
                label: 'Transaksi',
                value: '${r.transactionCount}',
                sub: 'Rata-rata ${rupiahCompact(r.averagePerTransaction)}',
              ),
              _MetricTile(
                icon: Icons.shopping_bag_outlined,
                label: 'Item terjual',
                value: qtyText(r.itemsSold),
                sub: 'semua ${biz.itemNoun}',
              ),
              _MetricTile(
                icon: Icons.sell_outlined,
                label: 'Total diskon',
                value: rupiah(r.discountTotal),
                sub: r.voidedCount > 0 ? '${r.voidedCount} transaksi dibatalkan' : 'tidak ada pembatalan',
              ),
            ],
          ),
          const SizedBox(height: Space.s),
          Container(
            padding: const EdgeInsets.all(Space.m),
            decoration: BoxDecoration(color: palette.infoSoft, borderRadius: BorderRadius.circular(Radii.md)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 18, color: palette.info),
                const SizedBox(width: Space.s),
                Expanded(
                  child: Text(
                    'Laba kotor = omzet − pajak (${rupiah(r.taxTotal)}) − harga modal ${biz.itemNoun} (${rupiah(r.costOfGoods)}). '
                    '${r.serviceTotal > 0 ? 'Biaya layanan terkumpul ${rupiah(r.serviceTotal)} sudah termasuk di omzet. ' : ''}'
                    'Ini BELUM laba bersih, karena biaya operasional seperti listrik, sewa, dan gaji belum dicatat.',
                    style: TextStyle(color: palette.info, fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
          if (biz.hasStaff) ...[
            const SizedBox(height: Space.xl),
            SectionHeader(title: 'Komisi ${biz.staffLower}'),
            commissions.when(
              loading: () => const Padding(padding: EdgeInsets.all(Space.l), child: LoadingState()),
              error: (e, _) => ErrorState(error: e),
              data: (list) => list.isEmpty
                  ? AppCard(
                      child: EmptyState(
                        compact: true,
                        icon: Icons.groups_outlined,
                        title: 'Belum ada komisi',
                        message: 'Pilih ${biz.staffLower} saat transaksi agar komisi tercatat.',
                      ),
                    )
                  : AppCard(
                      padding: const EdgeInsets.symmetric(vertical: Space.s),
                      child: Column(
                        children: [
                          for (final c in list)
                            ListTile(
                              leading: CircleAvatar(
                                backgroundColor: context.colors.primaryContainer,
                                foregroundColor: context.colors.onPrimaryContainer,
                                child: Text(c.name.characters.first.toUpperCase(),
                                    style: const TextStyle(fontWeight: FontWeight.w800)),
                              ),
                              title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text('${qtyText(c.itemCount)} item · ${rupiah(c.revenue)}'),
                              trailing: Text(rupiah(c.commission),
                                  style: TextStyle(fontWeight: FontWeight.w800, color: palette.success)),
                            ),
                          const Divider(height: 1),
                          ListTile(
                            title: const Text('Total komisi', style: TextStyle(fontWeight: FontWeight.w700)),
                            trailing: Text(rupiah(list.fold<int>(0, (a, c) => a + c.commission)),
                                style: const TextStyle(fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
          const SizedBox(height: Space.xl),
          const SectionHeader(title: 'Metode pembayaran'),
          AppCard(
            child: Column(
              children: [
                for (final m in r.byMethod) _MethodBar(item: m, total: r.revenue),
              ],
            ),
          ),
          const SizedBox(height: Space.xl),
          SectionHeader(title: '${biz.itemNoun.capitalized} terlaris'),
          if (r.topProducts.isEmpty)
            const AppCard(
              child: EmptyState(
                compact: true,
                icon: Icons.local_fire_department_outlined,
                title: 'Belum ada penjualan',
                message: 'Pilih periode lain atau mulai transaksi di Kasir.',
              ),
            )
          else
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: Space.s),
              child: Column(
                children: [
                  for (var i = 0; i < r.topProducts.length; i++)
                    _TopProductRow(rank: i + 1, item: r.topProducts[i], max: r.topProducts.first.revenue),
                ],
              ),
            ),
          const SizedBox(height: Space.xl),
          SectionHeader(
            title: 'Transaksi periode ini',
            actionLabel: 'Semua riwayat',
            onAction: () => context.push(Routes.sales),
          ),
          sales.when(
            loading: () => const LoadingState(),
            error: (e, _) => ErrorState(error: e),
            data: (list) => list.isEmpty
                ? const AppCard(
                    child: EmptyState(
                      compact: true,
                      icon: Icons.receipt_long_outlined,
                      title: 'Tidak ada transaksi',
                      message: 'Belum ada transaksi pada periode ini.',
                    ),
                  )
                : AppCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < list.length && i < 15; i++) ...[
                          if (i > 0) const Divider(indent: 72),
                          SaleTile(sale: list[i], showDate: r.range.dayCount > 1),
                        ],
                        if (list.length > 15)
                          Padding(
                            padding: const EdgeInsets.all(Space.m),
                            child: Text('+${list.length - 15} transaksi lainnya di Riwayat',
                                style: TextStyle(color: palette.muted)),
                          ),
                      ],
                    ),
                  ),
          ),
          const AdNativeCard(padding: EdgeInsets.only(top: Space.xl)),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.icon, required this.label, required this.value, required this.sub, this.color});
  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AppCard(
      padding: const EdgeInsets.all(Space.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(children: [
            Icon(icon, size: 16, color: palette.muted),
            const SizedBox(width: 6),
            Expanded(
              child: Text(label,
                  style: TextStyle(color: palette.muted, fontSize: 12.5), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ]),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19, color: color)),
          ),
          Text(sub,
              style: TextStyle(color: palette.muted, fontSize: 11.5), maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
  }
}

class _MethodBar extends StatelessWidget {
  const _MethodBar({required this.item, required this.total});
  final MethodBreakdown item;
  final int total;

  @override
  Widget build(BuildContext context) {
    final share = total == 0 ? 0.0 : item.total / total;
    final palette = context.palette;
    final color = switch (item.method) {
      PaymentMethod.cash => context.colors.primary,
      PaymentMethod.qris => palette.warning,
      PaymentMethod.transfer => palette.info,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(paymentIcon(item.method), size: 18, color: color),
              const SizedBox(width: Space.s),
              Text(item.method.label, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('  ${item.count}×', style: TextStyle(color: palette.muted)),
              const Spacer(),
              Text(rupiah(item.total), style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: share),
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => LinearProgressIndicator(
                value: v,
                minHeight: 8,
                color: color,
                backgroundColor: context.colors.surfaceContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopProductRow extends StatelessWidget {
  const _TopProductRow({required this.rank, required this.item, required this.max});
  final int rank;
  final TopProduct item;
  final int max;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.s),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text('$rank',
                style: TextStyle(
                    fontWeight: FontWeight.w800, color: rank == 1 ? palette.warning : palette.muted, fontSize: 16)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                    child: Text(item.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ),
                  Text(rupiah(item.revenue), style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 4),
                Row(children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: max == 0 ? 0 : item.revenue / max,
                        minHeight: 5,
                        color: context.colors.primary.withValues(alpha: 0.7),
                        backgroundColor: context.colors.surfaceContainer,
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.s),
                  Text('${qtyText(item.qty)} ${item.unit}', style: TextStyle(color: palette.muted, fontSize: 12)),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
