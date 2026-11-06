import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/business/business.dart';
import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/barcode_scanner.dart';
import '../../core/widgets/common.dart';
import '../../data/models/product.dart';

/// Daftar layanan & produk — fokus pada pencarian, filter, dan status stok.
class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  final _search = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _search.text = ref.read(productsFilterProvider).text;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _update(ProductQuery q) => ref.read(productsFilterProvider.notifier).set(q);

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(productsFilterProvider);
    final products = ref.watch(productListProvider(query));
    final categories = ref.watch(categoriesProvider);
    final minStock = ref.watch(settingsProvider.select((s) => s.defaultMinStock));
    final palette = context.palette;

    return Scaffold(
      appBar: AppBar(
        title: Text(biz.itemsTab),
        actions: [
          IconButton(
            tooltip: 'Riwayat stok',
            onPressed: () => context.push(Routes.stock),
            icon: const Icon(Icons.swap_vert_rounded),
          ),
          PopupMenuButton<ProductSort>(
            tooltip: 'Urutkan',
            icon: const Icon(Icons.sort_rounded),
            initialValue: query.sort,
            onSelected: (s) => _update(query.copyWith(sort: s)),
            itemBuilder: (_) => [
              for (final s in ProductSort.values)
                PopupMenuItem(
                  value: s,
                  child: Row(children: [
                    Icon(s == query.sort ? Icons.radio_button_checked : Icons.radio_button_off, size: 18),
                    const SizedBox(width: Space.m),
                    Text(s.label),
                  ]),
                ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(Routes.productNew),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.s),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Cari nama, kode, atau barcode',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: query.text.isEmpty
                    ? IconButton(
                        tooltip: 'Cari dengan barcode',
                        icon: const Icon(Icons.qr_code_scanner_rounded),
                        onPressed: () async {
                          final code = await scanBarcode(context, title: 'Cari ${biz.itemNoun}');
                          if (code == null || !mounted) return;
                          _search.text = code;
                          _update(ref.read(productsFilterProvider).copyWith(text: code));
                        },
                      )
                    : IconButton(
                        tooltip: 'Hapus pencarian',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _search.clear();
                          _update(query.copyWith(text: ''));
                        },
                      ),
              ),
              onChanged: (t) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 250),
                    () => _update(ref.read(productsFilterProvider).copyWith(text: t)));
              },
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: Space.page),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: Space.s),
                  child: FilterChip(
                    avatar: Icon(Icons.warning_amber_rounded, size: 18, color: palette.warning),
                    label: const Text('Stok menipis'),
                    selected: query.lowStockOnly,
                    onSelected: (v) => _update(query.copyWith(lowStockOnly: v)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: Space.s),
                  child: ChoiceChip(
                    label: const Text('Semua kategori'),
                    selected: query.categoryId == null,
                    onSelected: (_) => _update(query.copyWith(clearCategory: true)),
                  ),
                ),
                ...categories.maybeWhen<List<Widget>>(
                  data: (cats) => [
                    for (final c in cats)
                      Padding(
                        padding: const EdgeInsets.only(right: Space.s),
                        child: ChoiceChip(
                          avatar: CircleAvatar(radius: 5, backgroundColor: Color(c.color)),
                          label: Text(c.name),
                          selected: query.categoryId == c.id,
                          onSelected: (_) => _update(query.copyWith(categoryId: c.id)),
                        ),
                      ),
                  ],
                  orElse: () => const <Widget>[],
                ),
              ],
            ),
          ),
          Expanded(
            child: products.when(
              loading: () => const LoadingState(),
              error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(productListProvider(query))),
              data: (list) {
                if (list.isEmpty) {
                  final filtered = query.text.isNotEmpty || query.categoryId != null || query.lowStockOnly;
                  return filtered
                      ? EmptyState(
                          icon: query.lowStockOnly ? Icons.verified_rounded : Icons.search_off_rounded,
                          title: query.lowStockOnly ? 'Semua stok aman' : 'Tidak ada yang cocok',
                          message: query.lowStockOnly
                              ? 'Tidak ada ${biz.itemNoun} di bawah batas minimum.'
                              : 'Ubah kata kunci atau hapus filter.',
                          actionLabel: 'Hapus filter',
                          onAction: () {
                            _search.clear();
                            _update(ProductQuery(sort: query.sort));
                          },
                        )
                      : EmptyState(
                          icon: Icons.inventory_2_outlined,
                          title: 'Katalog masih kosong',
                          message: 'Tambahkan ${biz.itemNoun} beserta harga modal dan harga jualnya.',
                          actionLabel: 'Tambah ${biz.itemNoun} pertama',
                          onAction: () => context.push(Routes.productNew),
                        );
                }
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.page, Space.xs, Space.page, Space.s),
                      child: Row(children: [
                        Text('${list.length} item', style: TextStyle(color: palette.muted, fontSize: 13)),
                        const Spacer(),
                        Text(query.sort.label, style: TextStyle(color: palette.muted, fontSize: 13)),
                      ]),
                    ),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 96),
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const SizedBox(height: Space.s),
                        itemBuilder: (_, i) => _ProductRow(product: list[i], minStock: minStock),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductRow extends StatelessWidget {
  const _ProductRow({required this.product, required this.minStock});

  final Product product;
  final double minStock;

  @override
  Widget build(BuildContext context) {
    final p = product;
    final palette = context.palette;
    final (status, color) = !p.trackStock
        ? ('Tanpa stok', palette.muted)
        : p.isOutOfStock
            ? ('Habis', palette.danger)
            : p.isLowStock(minStock)
                ? ('Sisa ${qtyText(p.stock)} ${p.unit}', palette.warning)
                : ('Stok ${qtyText(p.stock)} ${p.unit}', palette.success);

    return AppCard(
      padding: const EdgeInsets.fromLTRB(Space.m, Space.m, Space.l, Space.m),
      onTap: () => context.push(Routes.product(p.id!)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ProductAvatar(name: p.name, color: p.categoryColor, imagePath: p.imagePath, size: 48),
          const SizedBox(width: Space.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.name,
                    style: context.text.bodyLarge?.copyWith(fontWeight: FontWeight.w700, height: 1.25),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(p.categoryName ?? 'Tanpa kategori',
                    style: TextStyle(color: palette.muted, fontSize: 12.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 6),
                Text(
                  p.margin < 0
                      ? 'Rugi ${rupiah(-p.margin)}'
                      : 'Untung ${rupiah(p.margin)}${p.sellPrice > 0 ? ' (${(p.margin * 100 / p.sellPrice).round()}%)' : ''}',
                  style: TextStyle(color: p.margin < 0 ? palette.danger : palette.muted, fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.m),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(rupiah(p.sellPrice), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
              const SizedBox(height: 6),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                const SizedBox(width: 5),
                Text(status, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
              ]),
            ],
          ),
        ],
      ),
    );
  }
}
