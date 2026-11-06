import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/business/business.dart';
import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/product.dart';
import '../stock/stock_widgets.dart';

class ProductDetailScreen extends ConsumerWidget {
  const ProductDetailScreen({super.key, required this.productId});
  final int productId;

  Future<void> _archive(BuildContext context, WidgetRef ref, Product p) async {
    final ok = await confirmAction(
      context,
      title: 'Hapus ${p.name}?',
      message: '${biz.itemNoun.capitalized} tidak akan muncul lagi di kasir dan katalog. '
          'Riwayat transaksi yang memuatnya tetap tersimpan.',
      confirmLabel: 'Hapus',
      destructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!ok) return;
    await ref.read(productRepositoryProvider).archive(p.id!);
    ref.read(dataVersionProvider.notifier).bump();
    if (context.mounted) {
      showSnack(context, '${p.name} dihapus');
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final product = ref.watch(productByIdProvider(productId));
    final movements = ref.watch(movementsProvider(productId));
    final minStock = ref.watch(settingsProvider.select((s) => s.defaultMinStock));

    return Scaffold(
      appBar: AppBar(
        title: Text('Detail ${biz.itemNoun}'),
        actions: [
          if (product.valueOrNull != null) ...[
            IconButton(
              tooltip: 'Ubah',
              onPressed: () => context.push(Routes.productEdit(productId)),
              icon: const Icon(Icons.edit_outlined),
            ),
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'delete') _archive(context, ref, product.value!);
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'delete',
                  child: Row(children: [
                    Icon(Icons.delete_outline_rounded, color: context.palette.danger),
                    const SizedBox(width: Space.m),
                    Text('Hapus ${biz.itemNoun}', style: TextStyle(color: context.palette.danger)),
                  ]),
                ),
              ],
            ),
          ],
        ],
      ),
      body: product.when(
        loading: () => const LoadingState(),
        error: (e, _) => ErrorState(error: e),
        data: (p) {
          if (p == null || !p.isActive) {
            return EmptyState(
              icon: Icons.inventory_2_outlined,
              title: '${biz.itemNoun.capitalized} tidak ditemukan',
              message: 'Item ini mungkin sudah dihapus.',
            );
          }
          final palette = context.palette;
          final low = p.isLowStock(minStock);
          return ListView(
            padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, 120),
            children: [
              Row(
                children: [
                  ProductAvatar(name: p.name, color: p.categoryColor, imagePath: p.imagePath, size: 72),
                  const SizedBox(width: Space.l),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name, style: context.text.titleLarge),
                        const SizedBox(height: 2),
                        Text(
                          [p.sku, if (p.barcode != null) p.barcode!, p.categoryName ?? 'Tanpa kategori'].join(' · '),
                          style: TextStyle(color: palette.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.xl),
              if (!p.trackStock)
                AppCard(
                  child: Row(children: [
                    Icon(Icons.build_outlined, color: context.colors.primary),
                    const SizedBox(width: Space.m),
                    const Expanded(
                      child: Text(
                          'Tanpa stok (pulsa, paket data, atau jasa servis). Komisi dihitung bila ada teknisi yang mengerjakan. '
                          'Aktifkan "Lacak stok" di Ubah untuk aksesoris, voucher fisik, atau unit HP.'),
                    ),
                  ]),
                )
              else
                AppCard(
                  color: p.isOutOfStock ? palette.dangerSoft : (low ? palette.warningSoft : null),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Stok tersedia', style: TextStyle(color: palette.muted)),
                            Text('${qtyText(p.stock)} ${p.unit}', style: context.text.headlineMedium),
                            Text(
                                'Minimum ${qtyText(p.effectiveMinStock(minStock))} ${p.unit}'
                                '${p.minStock == null ? ' (pengaturan ${biz.storeNoun})' : ''}',
                                style: TextStyle(color: palette.muted, fontSize: 13)),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: () async {
                          final changed = await showStockAdjustSheet(context, p);
                          if (changed && context.mounted) showSnack(context, 'Stok diperbarui');
                        },
                        icon: const Icon(Icons.tune_rounded),
                        label: const Text('Sesuaikan'),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: Space.m),
              Row(
                children: [
                  Expanded(child: _Metric(label: 'Harga jual', value: rupiah(p.sellPrice))),
                  const SizedBox(width: Space.s),
                  Expanded(child: _Metric(label: 'Harga modal', value: rupiah(p.costPrice))),
                  const SizedBox(width: Space.s),
                  Expanded(
                    child: _Metric(
                      label: 'Untung/${p.unit}',
                      value: rupiah(p.margin),
                      color: p.margin < 0 ? palette.danger : palette.success,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.s),
              _Metric(
                label: 'Terjual 30 hari terakhir',
                value: '${qtyText(p.soldQty)} ${p.unit}',
                wide: true,
              ),
              if (p.trackStock) ...[
                const SizedBox(height: Space.xl),
                const SectionHeader(title: 'Riwayat stok'),
                movements.when(
                  loading: () => const Padding(padding: EdgeInsets.all(Space.xl), child: LoadingState()),
                  error: (e, _) => ErrorState(error: e),
                  data: (list) => list.isEmpty
                      ? const AppCard(
                          child: EmptyState(
                            compact: true,
                            icon: Icons.swap_vert_rounded,
                            title: 'Belum ada riwayat',
                            message: 'Perubahan stok item ini akan tercatat di sini.',
                          ),
                        )
                      : AppCard(
                          padding: EdgeInsets.zero,
                          child: Column(
                            children: [
                              for (var i = 0; i < list.length && i < 30; i++) ...[
                                if (i > 0) const Divider(indent: 72),
                                MovementTile(movement: list[i]),
                              ],
                            ],
                          ),
                        ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, this.color, this.wide = false});
  final String label;
  final String value;
  final Color? color;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final content = [
      Text(label, style: TextStyle(color: context.palette.muted, fontSize: 12.5)),
      Text(value,
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: color),
          maxLines: 1,
          overflow: TextOverflow.ellipsis),
    ];
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: Space.m, vertical: Space.m),
      child: wide
          ? Row(children: [Expanded(child: content[0]), content[1]])
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: content),
    );
  }
}
