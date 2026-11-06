import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/date_range.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/bar_chart.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/hero_surface.dart';
import '../../core/widgets/order_widgets.dart';
import '../../data/models/order.dart';
import '../../data/repositories/order_repository.dart';
import '../../data/repositories/report_repository.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  ReportPeriod _period = ReportPeriod.today;
  DayRange? _custom;

  DayRange get _range => _period == ReportPeriod.custom
      ? (_custom ?? ReportPeriod.today.rangeFor(DateTime.now())!)
      : _period.rangeFor(DateTime.now())!;

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: now,
      initialDateRange: DateTimeRange(start: _range.start, end: _range.lastDay),
    );
    if (picked != null) {
      setState(() {
        _period = ReportPeriod.custom;
        _custom = DayRange.dates(picked.start, picked.end);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final range = _range;
    final report = ref.watch(reportProvider(range));
    final outstanding = ref.watch(outstandingProvider).valueOrNull;
    final palette = context.palette;

    return Scaffold(
      appBar: AppBar(title: const Text('Laporan')),
      body: Column(children: [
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
                    label: Text(p == ReportPeriod.custom && _custom != null ? _custom!.label : p.label),
                    avatar: p == ReportPeriod.custom ? const Icon(Icons.date_range_rounded, size: 18) : null,
                    selected: _period == p,
                    onSelected: (_) => p == ReportPeriod.custom ? _pickRange() : setState(() => _period = p),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: report.when(
            loading: () => const LoadingState(),
            error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(reportProvider(range))),
            data: (r) => ListView(
              padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, Space.xxl),
              children: [
                Text(range.label, style: TextStyle(color: palette.muted, fontWeight: FontWeight.w600)),
                const SizedBox(height: Space.s),
                _MoneyCard(report: r),
                const SizedBox(height: Space.m),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: Space.s,
                  crossAxisSpacing: Space.s,
                  childAspectRatio: 1.25,
                  children: [
                    _Tile(label: 'Nota masuk', value: '${r.orderCount}'),
                    _Tile(label: 'Omzet nota', value: rupiahCompact(r.omzet)),
                    _Tile(label: 'Berat kiloan', value: '${qtyText(r.kg)} kg'),
                    _Tile(label: 'Rata-rata nota', value: rupiahCompact(r.averageOrder)),
                    _Tile(label: 'Diambil', value: '${r.pickedUp}'),
                    _Tile(label: 'Dibatalkan', value: '${r.cancelled}', color: r.cancelled > 0 ? palette.danger : null),
                  ],
                ),
                const SizedBox(height: Space.xl),
                const SectionHeader(title: 'Uang masuk'),
                AppCard(child: SalesBarChart(points: r.cashSeries, height: 160, emptyLabel: 'Belum ada uang masuk')),
                const SizedBox(height: Space.xl),
                const SectionHeader(title: 'Metode pembayaran'),
                AppCard(
                  child: Column(children: [
                    for (final m in PaymentMethod.values)
                      _BarRow(
                        icon: methodIcon(m),
                        label: m.label,
                        amount: r.byMethod[m] ?? 0,
                        total: r.cashIn,
                      ),
                  ]),
                ),
                const SizedBox(height: Space.xl),
                const SectionHeader(title: 'Layanan terlaris'),
                if (r.topServices.isEmpty)
                  const AppCard(
                    child: EmptyState(
                        compact: true,
                        icon: Icons.local_laundry_service_outlined,
                        title: 'Belum ada data',
                        message: 'Belum ada nota pada periode ini.'),
                  )
                else
                  AppCard(
                    padding: const EdgeInsets.symmetric(vertical: Space.s),
                    child: Column(children: [
                      for (final (i, s) in r.topServices.indexed)
                        ListTile(
                          leading: CircleAvatar(
                            radius: 16,
                            backgroundColor: i == 0 ? palette.warningSoft : context.colors.surfaceContainer,
                            child: Text('${i + 1}',
                                style: TextStyle(
                                    fontWeight: FontWeight.w800, color: i == 0 ? palette.warning : palette.muted)),
                          ),
                          title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text('${qtyText(s.qty)} ${s.unit.label} · ${s.orders} nota'),
                          trailing: Text(rupiahCompact(s.revenue), style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                    ]),
                  ),
                const SizedBox(height: Space.xl),
                SectionHeader(
                    title: 'Pengeluaran', actionLabel: 'Catat', onAction: () => context.push(Routes.expenses)),
                if (r.expenseByCategory.isEmpty)
                  AppCard(
                    onTap: () => context.push(Routes.expenses),
                    child: const EmptyState(
                      compact: true,
                      icon: Icons.receipt_long_outlined,
                      title: 'Belum ada pengeluaran',
                      message: 'Catat deterjen, listrik, gaji, dll. agar laba terlihat.',
                    ),
                  )
                else
                  AppCard(
                    child: Column(children: [
                      for (final e in r.expenseByCategory)
                        _BarRow(
                            icon: Icons.label_outline_rounded,
                            label: e.label,
                            amount: e.amount,
                            total: r.expenses,
                            danger: true),
                    ]),
                  ),
                if (outstanding != null && outstanding.amount > 0) ...[
                  const SizedBox(height: Space.xl),
                  AppCard(
                    color: palette.warningSoft,
                    onTap: () {
                      ref.read(ordersFilterProvider.notifier).set(OrderFilter.unpaid);
                      context.go(Routes.orders);
                    },
                    child: Row(children: [
                      Icon(Icons.account_balance_wallet_outlined, color: palette.warning),
                      const SizedBox(width: Space.m),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Belum dibayar', style: TextStyle(color: palette.warning, fontWeight: FontWeight.w700)),
                          Text('${outstanding.count} nota, termasuk yang dibayar saat ambil',
                              style: TextStyle(color: palette.warning, fontSize: 13)),
                        ]),
                      ),
                      Text(rupiah(outstanding.amount),
                          style: TextStyle(color: palette.warning, fontWeight: FontWeight.w800, fontSize: 16)),
                    ]),
                  ),
                ],
                const SizedBox(height: Space.l),
                Text(
                  'Uang masuk = pembayaran yang diterima pada periode ini (DP, pelunasan, dikurangi pengembalian). '
                  'Omzet nota = nilai cucian yang diterima pada periode ini, sudah dibayar atau belum. '
                  'Laba kas = uang masuk − pengeluaran.',
                  style: TextStyle(color: palette.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ),
      ]),
    );
  }
}

class _MoneyCard extends StatelessWidget {
  const _MoneyCard({required this.report});
  final ReportSummary report;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = report;
    final muted = p.onHero.withValues(alpha: 0.75);
    return HeroSurface(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Uang masuk', style: TextStyle(color: muted, fontWeight: FontWeight.w600)),
        AnimatedAmount(
            value: r.cashIn, format: rupiah, style: context.text.displaySmall?.copyWith(color: p.onHero, fontSize: 32)),
        const SizedBox(height: Space.m),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Pengeluaran', style: TextStyle(color: muted, fontSize: 12.5)),
              Text('−${rupiah(r.expenses)}',
                  style: TextStyle(color: p.onHero, fontWeight: FontWeight.w800, fontSize: 16)),
            ]),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Laba kas', style: TextStyle(color: muted, fontSize: 12.5)),
              Text(
                rupiah(r.cashProfit),
                style: TextStyle(
                  color: r.cashProfit < 0 ? const Color(0xFFFCA5A5) : const Color(0xFF86EFAC),
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
            ]),
          ),
        ]),
      ]),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.all(Space.s),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          FittedBox(child: Text(value, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: color))),
          const SizedBox(height: 2),
          Text(label, textAlign: TextAlign.center, style: TextStyle(color: context.palette.muted, fontSize: 12)),
        ]),
      );
}

class _BarRow extends StatelessWidget {
  const _BarRow(
      {required this.icon, required this.label, required this.amount, required this.total, this.danger = false});
  final IconData icon;
  final String label;
  final int amount;
  final int total;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final f = total <= 0 ? 0.0 : (amount / total).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs + 2),
      child: Column(children: [
        Row(children: [
          Icon(icon, size: 18, color: p.muted),
          const SizedBox(width: Space.s),
          Expanded(child: Text(label)),
          Text(rupiah(amount), style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: f),
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutCubic,
            builder: (_, v, __) => LinearProgressIndicator(
              value: v,
              minHeight: 6,
              backgroundColor: p.line,
              color: danger ? p.danger : context.colors.primary,
            ),
          ),
        ),
      ]),
    );
  }
}
