import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ads/ads.dart';
import '../../../core/sync/cloud_backup_card.dart';
import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/bar_chart.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/hero_surface.dart';
import '../../core/widgets/kasirpro_logo.dart';
import '../../data/repositories/order_repository.dart';
import '../orders/order_tile.dart';

/// Beranda menjawab tiga pertanyaan pemilik laundry setiap membuka HP:
/// 1. Berapa uang masuk hari ini?
/// 2. Cucian mana yang harus dikerjakan / sudah telat?
/// 3. Siapa yang belum mengambil cucian / belum bayar?
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(dashboardProvider);
    final settings = ref.watch(settingsProvider);
    final demo = ref.watch(demoActiveProvider);
    final now = DateTime.now();

    void openOrders(OrderFilter f) {
      ref.read(ordersFilterProvider.notifier).set(f);
      context.go(Routes.orders);
    }

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-home',
        onPressed: () => context.push(Routes.newOrder()),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Terima cucian'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async => ref.read(dataVersionProvider.notifier).bump(),
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Space.page, Space.l, Space.page, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const KasirProLockup(iconSize: 44, fontSize: 21),
                      const Spacer(),
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: context.colors.primaryContainer,
                          foregroundColor: context.colors.onPrimaryContainer,
                        ),
                        tooltip: 'Pengeluaran',
                        onPressed: () => context.push(Routes.expenses),
                        icon: const Icon(Icons.receipt_long_rounded),
                      ),
                    ]),
                    const SizedBox(height: Space.l),
                    Text(greeting(now), style: context.text.bodyMedium?.copyWith(color: context.palette.muted)),
                    Text(settings.storeName,
                        style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ]),
                ),
              ),
              const SliverToBoxAdapter(
                  child: CloudSyncBanner(padding: EdgeInsets.fromLTRB(Space.page, Space.m, Space.page, 0))),
              if (demo)
                const SliverPadding(
                  padding: EdgeInsets.fromLTRB(Space.page, Space.m, Space.page, 0),
                  sliver: SliverToBoxAdapter(child: _DemoBanner()),
                ),
              ...data.when<List<Widget>>(
                loading: () => [const SliverFillRemaining(child: LoadingState())],
                error: (e, _) => [
                  SliverFillRemaining(child: ErrorState(error: e, onRetry: () => ref.invalidate(dashboardProvider)))
                ],
                data: (d) => [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(Space.page, Space.l, Space.page, 100),
                    sliver: SliverList.list(children: [
                      _HeroCard(data: d, date: now),
                      const SizedBox(height: Space.m),
                      _StatusGrid(data: d, onOpen: openOrders),
                      if (d.counts.late > 0 || d.counts.waitingLong > 0) ...[
                        const SizedBox(height: Space.m),
                        _AlertCard(data: d, reminderDays: settings.reminderDays, onOpen: openOrders),
                      ],
                      const SizedBox(height: Space.xl),
                      SectionHeader(
                        title: 'Harus dikerjakan',
                        actionLabel: d.counts.received + d.counts.washing > d.urgent.length ? 'Semua' : null,
                        onAction: () => openOrders(OrderFilter.active),
                      ),
                      if (d.urgent.isEmpty)
                        const AppCard(
                          child: EmptyState(
                            compact: true,
                            icon: Icons.task_alt_rounded,
                            title: 'Semua beres',
                            message: 'Tidak ada cucian dalam antrian atau proses.',
                          ),
                        )
                      else
                        for (final o in d.urgent) ...[OrderTile(order: o, now: now), const SizedBox(height: Space.s)],
                      const SizedBox(height: Space.l),
                      SectionHeader(
                        title: 'Menunggu diambil',
                        trailing:
                            d.counts.ready > 0 ? StatusPill(label: '${d.counts.ready} nota', tone: Tone.success) : null,
                        actionLabel: d.counts.ready > d.waiting.length ? 'Semua' : null,
                        onAction: () => openOrders(OrderFilter.ready),
                      ),
                      if (d.waiting.isEmpty)
                        const AppCard(
                          child: EmptyState(
                            compact: true,
                            icon: Icons.inventory_2_outlined,
                            title: 'Rak kosong',
                            message: 'Cucian yang ditandai siap akan muncul di sini.',
                          ),
                        )
                      else
                        for (final o in d.waiting) ...[OrderTile(order: o, now: now), const SizedBox(height: Space.s)],
                      const SizedBox(height: Space.l),
                      SectionHeader(
                          title: 'Uang masuk 7 hari',
                          actionLabel: 'Laporan',
                          onAction: () => context.go(Routes.reports)),
                      AppCard(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Text(rupiah(d.week.cashIn), style: context.text.titleLarge),
                            const Spacer(),
                            Text('${d.week.orderCount} nota · ${qtyText(d.week.kg)} kg',
                                style: TextStyle(color: context.palette.muted)),
                          ]),
                          const SizedBox(height: Space.s),
                          SalesBarChart(points: d.week.cashSeries, height: 140, emptyLabel: 'Belum ada uang masuk'),
                        ]),
                      ),
                      const AdNativeCard(padding: EdgeInsets.only(top: Space.l)),
                    ]),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.data, required this.date});
  final DashboardData data;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = data.today;
    final muted = p.onHero.withValues(alpha: 0.78);

    Widget stat(IconData icon, String label, String value) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: Space.m, vertical: Space.s + 2),
            decoration: BoxDecoration(
              color: p.onHero.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, size: 16, color: muted),
              const SizedBox(height: 4),
              Text(value, style: TextStyle(color: p.onHero, fontWeight: FontWeight.w800, fontSize: 16)),
              Text(label, style: TextStyle(color: muted, fontSize: 11.5)),
            ]),
          ),
        );

    return HeroSurface(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: p.onHero.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(99)),
            child: Text('Hari ini · ${dateShort(date)}',
                style: TextStyle(color: p.onHero, fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ]),
        const SizedBox(height: Space.m),
        Text('Uang masuk', style: TextStyle(color: muted, fontWeight: FontWeight.w600)),
        AnimatedAmount(
          value: t.cashIn,
          format: rupiah,
          style: context.text.displaySmall?.copyWith(color: p.onHero, fontSize: 36),
        ),
        const SizedBox(height: Space.l),
        Row(children: [
          stat(Icons.receipt_long_rounded, 'Nota masuk', '${t.orderCount}'),
          const SizedBox(width: Space.s),
          stat(Icons.scale_rounded, 'Ditimbang', '${qtyText(t.kg)} kg'),
          const SizedBox(width: Space.s),
          stat(Icons.shopping_bag_rounded, 'Diambil', '${t.pickedUp}'),
        ]),
        if (data.outstanding > 0) ...[
          const SizedBox(height: Space.m),
          Row(children: [
            Icon(Icons.account_balance_wallet_outlined, size: 17, color: muted),
            const SizedBox(width: Space.s),
            Expanded(
              child:
                  Text('Belum dibayar · ${data.outstandingCount} nota', style: TextStyle(color: muted, fontSize: 13)),
            ),
            Text(rupiah(data.outstanding), style: TextStyle(color: p.onHero, fontWeight: FontWeight.w800)),
          ]),
        ],
      ]),
    );
  }
}

class _StatusGrid extends StatelessWidget {
  const _StatusGrid({required this.data, required this.onOpen});
  final DashboardData data;
  final void Function(OrderFilter) onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = data.counts;
    Widget box(String label, int n, IconData icon, Color fg, Color bg, OrderFilter f) => Expanded(
          child: AppCard(
            padding: const EdgeInsets.fromLTRB(Space.m, Space.m, Space.s, Space.m),
            onTap: () => onOpen(f),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.sm + 2)),
                child: Icon(icon, color: fg, size: 20),
              ),
              const SizedBox(height: Space.m),
              Text('$n', style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, height: 1)),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(color: p.muted, fontSize: 12.5, fontWeight: FontWeight.w600)),
            ]),
          ),
        );
    return Row(children: [
      box('Antrian', c.received, Icons.inbox_rounded, p.muted, context.colors.surfaceContainerHigh,
          OrderFilter.received),
      const SizedBox(width: Space.s),
      box('Diproses', c.washing, Icons.local_laundry_service_rounded, p.info, p.infoSoft, OrderFilter.washing),
      const SizedBox(width: Space.s),
      box('Siap ambil', c.ready, Icons.check_circle_rounded, p.success, p.successSoft, OrderFilter.ready),
    ]);
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({required this.data, required this.reminderDays, required this.onOpen});
  final DashboardData data;
  final int reminderDays;
  final void Function(OrderFilter) onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final c = data.counts;
    return Container(
      decoration: BoxDecoration(color: p.dangerSoft, borderRadius: BorderRadius.circular(Radii.lg)),
      child: Column(children: [
        if (c.late > 0)
          ListTile(
            leading: Icon(Icons.warning_amber_rounded, color: p.danger),
            title: Text('${c.late} cucian melewati estimasi',
                style: TextStyle(color: p.danger, fontWeight: FontWeight.w700)),
            subtitle: Text('Segera kerjakan atau kabari pelanggan', style: TextStyle(color: p.danger)),
            trailing: Icon(Icons.chevron_right_rounded, color: p.danger),
            onTap: () => onOpen(OrderFilter.late),
          ),
        if (c.waitingLong > 0)
          ListTile(
            leading: Icon(Icons.notifications_active_outlined, color: p.warning),
            title: Text('${c.waitingLong} cucian belum diambil > $reminderDays hari',
                style: TextStyle(color: p.warning, fontWeight: FontWeight.w700)),
            subtitle: Text('Kirim pengingat lewat WhatsApp', style: TextStyle(color: p.warning)),
            trailing: Icon(Icons.chevron_right_rounded, color: p.warning),
            onTap: () => onOpen(OrderFilter.ready),
          ),
      ]),
    );
  }
}

class _DemoBanner extends ConsumerWidget {
  const _DemoBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.fromLTRB(Space.m, Space.s, Space.xs, Space.s),
      decoration: BoxDecoration(color: p.warningSoft, borderRadius: BorderRadius.circular(Radii.md)),
      child: Row(children: [
        Icon(Icons.science_outlined, color: p.warning, size: 20),
        const SizedBox(width: Space.s),
        Expanded(
          child: Text('Ini data contoh. Hapus saat siap dipakai sungguhan.',
              style: TextStyle(color: p.warning, fontWeight: FontWeight.w600, fontSize: 13)),
        ),
        TextButton(onPressed: () => context.push(Routes.backup), child: const Text('Hapus')),
      ]),
    );
  }
}
