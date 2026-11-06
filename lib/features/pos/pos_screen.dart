import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'cart_controller.dart';
import 'cart_sheet.dart';
import 'open_orders_sheet.dart';
import 'qty_sheet.dart';

/// Layar kasir: pilih layanan → keranjang → masuk antrian atau bayar.
/// Bilah ringkasan keranjang selalu terlihat di bawah agar total tidak
/// pernah tersembunyi, dan tombol "Bayar" ada di jangkauan jempol.
class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({super.key});

  @override
  ConsumerState<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends ConsumerState<PosScreen> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  Timer? _debounce;
  ProductQuery _query = const ProductQuery(sort: ProductSort.bestSelling);

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onSearchChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), () {
      if (mounted) setState(() => _query = _query.copyWith(text: text));
    });
  }

  /// Enter pada kolom cari: bila cocok persis dengan kode/barcode → langsung
  /// masuk keranjang (mendukung scanner barcode yang bekerja seperti keyboard).
  Future<void> _onSubmitted(String text) async {
    final code = text.trim();
    if (code.isEmpty) return;
    final product = await ref.read(productRepositoryProvider).findByCode(code);
    if (!mounted) return;
    if (product != null) {
      _add(product);
      _search.clear();
      setState(() => _query = _query.copyWith(text: ''));
      _searchFocus.requestFocus();
    }
  }

  /// Pindai beruntun dengan kamera: tiap barcode yang dikenal langsung
  /// masuk keranjang (+1), kamera tetap terbuka sampai kasir menekan Selesai.
  Future<void> _scanToCart() async {
    await scanBarcodesContinuous(context, onCode: (code) async {
      final product = await ref.read(productRepositoryProvider).findByCode(code);
      if (product == null) return ScanFeedback('Kode $code belum terdaftar', ok: false);
      final err = ref.read(cartProvider.notifier).add(product);
      if (err != null) return ScanFeedback(err, ok: false);
      final qty = ref.read(cartProvider).qtyOf(product.id!);
      return ScanFeedback('${product.name} · ${qtyText(qty)} ${product.unit}');
    });
  }

  Future<void> _add(Product p) async {
    final cart = ref.read(cartProvider.notifier);
    if (p.allowsDecimal) {
      final qty = await showQtySheet(context, product: p, initial: ref.read(cartProvider).qtyOf(p.id!));
      if (qty == null || !mounted) return;
      final current = ref.read(cartProvider).qtyOf(p.id!);
      final err = current > 0 ? cart.setQty(p.id!, qty) : cart.add(p, qty: qty);
      if (err != null) {
        showSnack(context, err, error: true);
      } else {
        HapticFeedback.lightImpact();
      }
      return;
    }
    final err = cart.add(p);
    if (err != null) {
      HapticFeedback.heavyImpact();
      showSnack(context, err, error: true);
    } else {
      HapticFeedback.lightImpact();
    }
  }

  Future<void> _customQty(Product p) async {
    final current = ref.read(cartProvider).qtyOf(p.id!);
    final qty = await showQtySheet(context, product: p, initial: current == 0 ? 1 : current);
    if (qty == null || !mounted) return;
    final cart = ref.read(cartProvider.notifier);
    final err = current > 0 ? cart.setQty(p.id!, qty) : cart.add(p, qty: qty);
    if (err != null) showSnack(context, err, error: true);
  }

  @override
  Widget build(BuildContext context) {
    final products = ref.watch(productListProvider(_query));
    final categories = ref.watch(categoriesProvider);
    final cart = ref.watch(cartProvider);
    final openCount = ref.watch(openOrdersProvider).valueOrNull?.length ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(cart.openOrderId != null ? 'Kasir · ${cart.info.title}' : 'Kasir'),
        actions: [
          if (!cart.isEmpty)
            IconButton(
              tooltip: cart.openOrderId != null ? 'Tutup (tanpa menyimpan)' : 'Kosongkan transaksi',
              onPressed: () async {
                final ok = await confirmAction(
                  context,
                  title: cart.openOrderId != null ? 'Tutup ${cart.info.title}?' : 'Kosongkan transaksi?',
                  message: cart.openOrderId != null
                      ? 'Perubahan yang belum disimpan dibuang. Transaksi tersimpannya tetap ada.'
                      : 'Semua ${cart.lineCount} item akan dihapus.',
                  confirmLabel: cart.openOrderId != null ? 'Tutup' : 'Kosongkan',
                  destructive: true,
                  icon: Icons.remove_shopping_cart_outlined,
                );
                if (ok) ref.read(cartProvider.notifier).clear();
              },
              icon: const Icon(Icons.delete_sweep_outlined),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 2),
            child: TextButton.icon(
              onPressed: () => showOpenOrdersSheet(context),
              icon: Badge(
                isLabelVisible: openCount > 0,
                label: Text('$openCount'),
                child: Icon(biz.openOrdersIcon),
              ),
              label: Text(biz.openOrdersButton),
            ),
          ),
          IconButton(
            tooltip: 'Riwayat transaksi',
            onPressed: () => context.push(Routes.sales),
            icon: const Icon(Icons.history_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.s),
            child: TextField(
              controller: _search,
              focusNode: _searchFocus,
              textInputAction: TextInputAction.search,
              onChanged: _onSearchChanged,
              onSubmitted: _onSubmitted,
              decoration: InputDecoration(
                hintText: biz.searchHint,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? !biz.barcode
                        ? null
                        : IconButton(
                            tooltip: 'Pindai barcode',
                            icon: const Icon(Icons.qr_code_scanner_rounded),
                            onPressed: _scanToCart,
                          )
                    : IconButton(
                        tooltip: 'Hapus pencarian',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _search.clear();
                          setState(() => _query = _query.copyWith(text: ''));
                        },
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 48,
            child: categories.maybeWhen(
              data: (cats) => ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: Space.page),
                children: [
                  _CatChip(
                    label: 'Semua',
                    selected: _query.categoryId == null,
                    onTap: () => setState(() => _query = _query.copyWith(clearCategory: true)),
                  ),
                  for (final c in cats)
                    _CatChip(
                      label: c.name,
                      color: Color(c.color),
                      selected: _query.categoryId == c.id,
                      onTap: () => setState(() => _query = _query.copyWith(categoryId: c.id)),
                    ),
                ],
              ),
              orElse: () => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(height: Space.xs),
          Expanded(
            child: products.when(
              loading: () => const LoadingState(),
              error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(productListProvider(_query))),
              data: (list) {
                if (list.isEmpty) {
                  return _query.text.isNotEmpty || _query.categoryId != null
                      ? const EmptyState(
                          icon: Icons.search_off_rounded,
                          title: 'Item tidak ditemukan',
                          message: 'Coba kata kunci lain atau pilih kategori "Semua".',
                        )
                      : EmptyState(
                          icon: Icons.inventory_2_outlined,
                          title: 'Belum ada item',
                          message: 'Tambahkan ${biz.itemNoun} dulu agar bisa mulai bertransaksi.',
                          actionLabel: 'Tambah ${biz.itemNoun}',
                          onAction: () => context.push(Routes.productNew),
                        );
                }
                final minStock = ref.watch(settingsProvider.select((s) => s.defaultMinStock));
                return LayoutBuilder(builder: (context, c) {
                  final columns = c.maxWidth >= 600 ? 4 : (c.maxWidth >= 420 ? 3 : 2);
                  return GridView.builder(
                    padding: EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, cart.isEmpty ? Space.xl : 110),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: Space.m - 2,
                      crossAxisSpacing: Space.m - 2,
                      mainAxisExtent: 118,
                    ),
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final p = list[i];
                      return _ProductTile(
                        product: p,
                        inCart: cart.qtyOf(p.id!),
                        lowStock: p.isLowStock(minStock),
                        onTap: () => _add(p),
                        onLongPress: () => _customQty(p),
                      );
                    },
                  );
                });
              },
            ),
          ),
        ],
      ),
      bottomSheet: cart.isEmpty ? null : const CartSummaryBar(),
    );
  }
}

class _CatChip extends StatelessWidget {
  const _CatChip({required this.label, required this.selected, required this.onTap, this.color});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: Space.s),
      child: ChoiceChip(
        avatar: color == null ? null : CircleAvatar(radius: 5, backgroundColor: color),
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
      ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({
    required this.product,
    required this.inCart,
    required this.lowStock,
    required this.onTap,
    required this.onLongPress,
  });

  final Product product;
  final double inCart;
  final bool lowStock;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final selected = inCart > 0;
    final out = product.isOutOfStock;
    final accent = product.categoryColor != null ? Color(product.categoryColor!) : context.colors.primary;
    final sub = !product.trackStock
        ? (product.categoryName ?? 'Siap dijual')
        : (out ? 'Stok habis' : 'Stok ${qtyText(product.stock)} ${product.unit}');

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: selected ? context.colors.primaryContainer.withValues(alpha: 0.5) : context.colors.surface,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: selected ? context.colors.primary : p.line, width: selected ? 2 : 1),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.lg),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Opacity(
            opacity: out ? 0.5 : 1,
            child: Stack(
              children: [
                // Garis warna kategori di kiri — pembeda cepat tanpa membaca.
                Positioned(
                  left: 0,
                  top: 14,
                  bottom: 14,
                  child: Container(
                    width: 4,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(Space.m + 4, Space.m, Space.m, Space.m - 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (product.imagePath != null) ...[
                            ProductAvatar(
                                name: product.name,
                                color: product.categoryColor,
                                imagePath: product.imagePath,
                                size: 34),
                            const SizedBox(width: Space.s),
                          ],
                          Expanded(
                            child: Text(
                              product.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w700, height: 1.25),
                            ),
                          ),
                          AnimatedScale(
                            scale: selected ? 1 : 0,
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeOutBack,
                            child: Container(
                              margin: const EdgeInsets.only(left: 4),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: context.colors.primary,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                '×${qtyText(inCart)}',
                                style: TextStyle(
                                    color: context.colors.onPrimary, fontWeight: FontWeight.w800, fontSize: 13),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(rupiah(product.sellPrice),
                                    style: context.text.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w800, color: context.colors.primary)),
                                Text(
                                  sub,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: lowStock || out ? FontWeight.w700 : FontWeight.w500,
                                    color: out ? p.danger : (lowStock ? p.warning : p.muted),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Tanda "tambah" agar jelas kartu bisa diketuk.
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: selected ? context.colors.primary : context.colors.primaryContainer,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.add_rounded,
                                size: 18,
                                color: selected ? context.colors.onPrimary : context.colors.onPrimaryContainer),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
