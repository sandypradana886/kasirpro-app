import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ads/ads.dart';
import '../../core/sync/cloud_backup_card.dart';
import '../../core/business/business.dart';
import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/brand/brand_mark.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/bar_chart.dart';
import '../../core/widgets/common.dart';
import '../../data/models/order.dart';
import '../../data/models/product.dart';
import '../pos/open_orders_sheet.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(dashboardProvider);
    final settings = ref.watch(settingsProvider);
    final demo = ref.watch(demoActiveProvider);
    final openOrders = ref.watch(openOrdersProvider).valueOrNull ?? const <OpenOrder>[];
    final now = DateTime.now();

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async => ref.read(dataVersionProvider.notifier).bump(),
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Space.page, Space.l, Space.page, 0),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      const BrandMark(size: 46),
                      const SizedBox(width: Space.m),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${greeting(now)} 👋',
                                style: context.text.bodyMedium?.copyWith(color: context.palette.muted)),
                            const SizedBox(height: 2),
                            Text(settings.storeName,
                                style: context.text.headlineSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                            const SizedBox(height: 4),
                            _ModeChip(),
                          ],
                        ),
                      ),
                      IconButton.filledTonal(
                        tooltip: 'Riwayat transaksi',
                        onPressed: () => context.push(Routes.sales),
                        icon: const Icon(Icons.receipt_long_rounded),
                      ),
                    ],
                  ),
                ),
              ),
              if (demo)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(Space.page, Space.m, Space.page, 0),
                  sliver: SliverToBoxAdapter(child: _DemoBanner()),
                ),
              if (openOrders.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(Space.page, Space.m, Space.page, 0),
                  sliver: SliverToBoxAdapter(child: _OpenOrdersBanner(orders: openOrders)),
                ),
              ...data.when<List<Widget>>(
                loading: () => [const SliverFillRemaining(child: LoadingState())],
                error: (e, _) => [
                  SliverFillRemaining(
                    child: ErrorState(error: e, onRetry: () => ref.invalidate(dashboardProvider)),
                  ),
                ],
                data: (d) => [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(Space.page, Space.l, Space.page, Space.xl),
                    sliver: SliverList.list(children: [
                      const CloudSyncBanner(padding: EdgeInsets.only(bottom: Space.m)),
                      _HeroCard(data: d, date: now),
                      const SizedBox(height: Space.m),
                      _QuickActions(),
                      const SizedBox(height: Space.xl),
                      SectionHeader(
                        title: 'Penjualan 7 hari',
                        actionLabel: 'Laporan',
                        onAction: () => context.go(Routes.reports),
                      ),
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(rupiah(d.week.revenue), style: context.text.titleLarge),
                                const Spacer(),
                                Text('${d.week.transactionCount} transaksi',
                                    style: TextStyle(color: context.palette.muted)),
                              ],
                            ),
                            const SizedBox(height: Space.s),
                            SalesBarChart(points: d.week.series, height: 150),
                          ],
                        ),
                      ),
                      const SizedBox(height: Space.xl),
                      SectionHeader(
                        title: 'Stok perlu diisi',
                        trailing: d.lowStockCount > 0
                            ? StatusPill(label: '${d.lowStockCount} ${biz.itemNoun}', tone: Tone.warning)
                            : null,
                        actionLabel: d.lowStockCount > 0 ? 'Lihat' : null,
                        onAction: () {
                          ref
                              .read(productsFilterProvider.notifier)
                              .set(const ProductQuery(lowStockOnly: true, sort: ProductSort.stockLow));
                          context.go(Routes.products);
                        },
                      ),
                      if (d.lowStock.isEmpty)
                        AppCard(
                          child: EmptyState(
                            compact: true,
                            icon: Icons.verified_rounded,
                            title: 'Stok aman',
                            message: 'Belum ada ${biz.itemNoun} yang mendekati batas minimum.',
                          ),
                        )
                      else
                        AppCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (final p in d.lowStock)
                                _LowStockTile(product: p, fallbackMin: settings.defaultMinStock),
                            ],
                          ),
                        ),
                      const SizedBox(height: Space.xl),
                      const SectionHeader(title: 'Terlaris minggu ini'),
                      if (d.week.topProducts.isEmpty)
                        AppCard(
                          child: EmptyState(
                            compact: true,
                            icon: Icons.local_fire_department_rounded,
                            title: 'Belum ada data',
                            message: '${biz.itemNoun.capitalized} terlaris akan muncul setelah ada transaksi.',
                          ),
                        )
                      else
                        AppCard(
                          padding: const EdgeInsets.symmetric(vertical: Space.s),
                          child: Column(
                            children: [
                              for (var i = 0; i < d.week.topProducts.length; i++)
                                ListTile(
                                  leading: CircleAvatar(
                                    radius: 16,
                                    backgroundColor:
                                        i == 0 ? context.palette.warningSoft : context.colors.surfaceContainer,
                                    child: Text('${i + 1}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: i == 0 ? context.palette.warning : context.palette.muted,
                                        )),
                                  ),
                                  title: Text(d.week.topProducts[i].name, maxLines: 1, overflow: TextOverflow.ellipsis),
                                  subtitle: Text(
                                      'Terjual ${qtyText(d.week.topProducts[i].qty)} ${d.week.topProducts[i].unit}'),
                                  trailing: Text(rupiahCompact(d.week.topProducts[i].revenue),
                                      style: const TextStyle(fontWeight: FontWeight.w700)),
                                ),
                            ],
                          ),
                        ),
                      const AdNativeCard(padding: EdgeInsets.only(top: Space.xl)),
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
    final today = data.today;
    final change = data.changeVsYesterday;
    final onHeroMuted = p.onHero.withValues(alpha: 0.75);

    final brand = biz.brand;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.xl),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: Theme.of(context).brightness == Brightness.dark
              ? [p.hero, Color.lerp(p.hero, Colors.black, 0.25)!]
              : [brand.primary, brand.primaryDark],
        ),
        boxShadow: [
          BoxShadow(color: brand.primary.withValues(alpha: 0.25), blurRadius: 20, offset: const Offset(0, 8))
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -40,
            top: -50,
            child: Container(
              width: 160,
              height: 160,
              decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.08)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(Space.xl - 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('Penjualan hari ini', style: TextStyle(color: onHeroMuted, fontWeight: FontWeight.w600)),
                    const Spacer(),
                    Text(dateShort(date), style: TextStyle(color: onHeroMuted, fontSize: 13)),
                  ],
                ),
                const SizedBox(height: Space.s),
                AnimatedAmount(
                  value: today.revenue,
                  format: rupiah,
                  style: context.text.headlineMedium?.copyWith(color: p.onHero, fontSize: 32),
                ),
                const SizedBox(height: Space.xs),
                if (change != null)
                  Row(
                    children: [
                      Icon(change >= 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                          size: 18, color: change >= 0 ? const Color(0xFF6EE7B7) : const Color(0xFFFDBA74)),
                      const SizedBox(width: 4),
                      Text(
                        '${change >= 0 ? '+' : ''}${change.toStringAsFixed(0)}% dibanding kemarin',
                        style: TextStyle(color: onHeroMuted, fontSize: 13),
                      ),
                    ],
                  )
                else
                  Text('Kemarin belum ada penjualan', style: TextStyle(color: onHeroMuted, fontSize: 13)),
                const SizedBox(height: Space.l),
                Container(height: 1, color: p.onHero.withValues(alpha: 0.15)),
                const SizedBox(height: Space.l),
                Row(
                  children: [
                    Expanded(child: _HeroStat(label: 'Transaksi', value: '${today.transactionCount}')),
                    Expanded(
                      child: _HeroStat(
                        label: 'Est. laba kotor',
                        value: rupiahCompact(today.grossProfit),
                        hint: 'Omzet dikurangi pajak & harga modal. Belum dikurangi biaya operasional.',
                      ),
                    ),
                    Expanded(child: _HeroStat(label: 'Item terjual', value: qtyText(today.itemsSold))),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Label mode usaha aktif di header Beranda.
class _ModeChip extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = biz.brand.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(biz.icon, size: 13, color: c),
        const SizedBox(width: 4),
        Text(biz.title, style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.label, required this.value, this.hint});

  final String label;
  final String value;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final child = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value,
            style: TextStyle(color: p.onHero, fontSize: 18, fontWeight: FontWeight.w800),
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
        const SizedBox(height: 2),
        Row(
          children: [
            Flexible(
              child: Text(label,
                  style: TextStyle(color: p.onHero.withValues(alpha: 0.75), fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ),
            if (hint != null) ...[
              const SizedBox(width: 2),
              Icon(Icons.info_outline_rounded, size: 12, color: p.onHero.withValues(alpha: 0.75)),
            ],
          ],
        ),
      ],
    );
    if (hint == null) return child;
    return Tooltip(message: hint!, triggerMode: TooltipTriggerMode.tap, child: child);
  }
}

class _QuickActions extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    void openSaved() {
      context.go(Routes.pos);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = rootNavigatorKey.currentContext;
        if (ctx != null) showOpenOrdersSheet(ctx);
      });
    }

    return Row(
      children: [
        Expanded(
          child: _ActionTile(
            icon: Icons.point_of_sale_rounded,
            label: 'Transaksi baru',
            primary: true,
            onTap: () => context.go(Routes.pos),
          ),
        ),
        const SizedBox(width: Space.s),
        Expanded(
          child: _ActionTile(
            icon: Icons.add_box_outlined,
            label: 'Tambah ${biz.itemNoun}',
            onTap: () => context.push(Routes.productNew),
          ),
        ),
        const SizedBox(width: Space.s),
        Expanded(child: _ActionTile(icon: biz.openOrdersIcon, label: biz.openOrdersButton, onTap: openSaved)),
        const SizedBox(width: Space.s),
        Expanded(
          child: _ActionTile(
            icon: Icons.insights_rounded,
            label: 'Laporan',
            onTap: () => context.go(Routes.reports),
          ),
        ),
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.icon, required this.label, required this.onTap, this.primary = false});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final bg = primary ? scheme.primary : scheme.surface;
    final fg = primary ? scheme.onPrimary : scheme.onSurface;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(Radii.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.lg),
        onTap: onTap,
        child: Container(
          height: 92,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: Space.s),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.lg),
            border: primary ? null : Border.all(color: context.palette.line),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: primary ? Colors.white.withValues(alpha: 0.18) : scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 22, color: primary ? fg : scheme.onPrimaryContainer),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700, height: 1.15),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LowStockTile extends StatelessWidget {
  const _LowStockTile({required this.product, required this.fallbackMin});

  final Product product;
  final double fallbackMin;

  @override
  Widget build(BuildContext context) {
    final out = product.isOutOfStock;
    return ListTile(
      onTap: () => context.push(Routes.product(product.id!)),
      leading: ProductAvatar(name: product.name, color: product.categoryColor, imagePath: product.imagePath, size: 40),
      title: Text(product.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text('Minimum ${qtyText(product.effectiveMinStock(fallbackMin))} ${product.unit}'),
      trailing: StatusPill(
        label: out ? 'Habis' : 'Sisa ${qtyText(product.stock)}',
        tone: out ? Tone.danger : Tone.warning,
      ),
    );
  }
}

/// Pengingat antrian yang belum membayar; ketuk untuk membuka daftar di layar Kasir.
class _OpenOrdersBanner extends StatelessWidget {
  const _OpenOrdersBanner({required this.orders});
  final List<OpenOrder> orders;

  @override
  Widget build(BuildContext context) {
    final total = orders.fold<int>(0, (a, o) => a + o.total);
    return AppCard(
      color: context.palette.warningSoft,
      padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.s, Space.m),
      onTap: () {
        context.go(Routes.pos);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final ctx = rootNavigatorKey.currentContext;
          if (ctx != null) showOpenOrdersSheet(ctx);
        });
      },
      child: Row(
        children: [
          Icon(biz.openOrdersIcon, color: context.palette.warning),
          const SizedBox(width: Space.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${orders.length} ${biz.openOrdersTitle.toLowerCase()} · ${rupiah(total)}',
                    style: TextStyle(fontWeight: FontWeight.w700, color: context.palette.warning)),
                Text(orders.map((o) => o.info.title).join(', '),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: context.palette.warning),
        ],
      ),
    );
  }
}

class _DemoBanner extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppCard(
      color: context.palette.infoSoft,
      padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.s, Space.m),
      child: Row(
        children: [
          Icon(Icons.science_outlined, color: context.palette.info),
          const SizedBox(width: Space.m),
          const Expanded(
            child: Text('Ini data contoh. Hapus lewat Lainnya → Backup & data saat siap dipakai.',
                style: TextStyle(fontSize: 13)),
          ),
          IconButton(
            tooltip: 'Sembunyikan',
            onPressed: () => ref.read(demoActiveProvider.notifier).set(false),
            icon: const Icon(Icons.close_rounded, size: 20),
          ),
        ],
      ),
    );
  }
}
