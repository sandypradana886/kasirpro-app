import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/business/business.dart';
import '../../app/providers.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/business_exception.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/order.dart';
import '../../data/models/store_settings.dart';
import '../../domain/cart.dart';
import '../../domain/receipt.dart';
import '../sales/receipt_actions.dart';
import 'cart_controller.dart';
import 'discount_sheet.dart';
import 'line_edit_sheet.dart';
import 'order_info_sheet.dart';
import 'payment_sheet.dart';
import 'qty_sheet.dart';

/// Bilah ringkasan di bawah layar kasir: total selalu terlihat,
/// ketuk untuk membuka keranjang, tombol Bayar langsung ke pembayaran.
class CartSummaryBar extends ConsumerWidget {
  const CartSummaryBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    return Material(
      color: context.colors.surface,
      elevation: 8,
      shadowColor: Colors.black26,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.page, Space.m, Space.page, Space.m),
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(Radii.md),
                  onTap: () => showCartSheet(context),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                    child: Row(
                      children: [
                        Badge(
                          label: Text('${cart.lineCount}'),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: context.colors.primaryContainer,
                              borderRadius: BorderRadius.circular(Radii.md),
                            ),
                            child: Icon(Icons.receipt_long_rounded, color: context.colors.onPrimaryContainer),
                          ),
                        ),
                        const SizedBox(width: Space.m),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${cart.info.title} · lihat ›',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: context.palette.muted),
                              ),
                              AnimatedAmount(
                                value: cart.total,
                                format: rupiah,
                                style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: Space.m),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(120, TouchSize.hero)),
                onPressed: () => showPaymentSheet(context),
                icon: const Icon(Icons.payments_rounded),
                label: const Text('Bayar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Hasil lembar keranjang: lanjut bayar, atau baru saja dimasukkan ke antrian.
sealed class _CartResult {}

class _GoPay extends _CartResult {}

class _Saved extends _CartResult {
  _Saved(this.message);
  final String message;
}

/// Keranjang. "Lanjut ke pembayaran" menutup lembar ini lalu membuka
/// lembar pembayaran dari context pemanggil.
Future<void> showCartSheet(BuildContext context) async {
  final result = await showModalBottomSheet<_CartResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      // ScaffoldMessenger sendiri agar snackbar (mis. "Urungkan") tampil
      // di atas lembar, bukan tertutup di belakangnya.
      builder: (context, scroll) => ScaffoldMessenger(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: _CartSheet(scroll: scroll),
        ),
      ),
    ),
  );
  if (!context.mounted) return;
  switch (result) {
    case _GoPay():
      await showPaymentSheet(context);
    case _Saved(:final message):
      showSnack(context, message);
    case null:
      break;
  }
}

/// Membagikan SPK (surat perintah kerja + estimasi biaya) ke WhatsApp/printer.
Future<void> shareTicket(CartState cart, StoreSettings store) async {
  final text = ReceiptBuilder.ticket(cart, store);
  if (text != null) await Share.share(text, subject: '${biz.ticketTitle} ${cart.info.title}');
}

/// Ubah info HP, pelanggan & teknisi utama.
Future<void> editOrderInfo(BuildContext context, WidgetRef ref) async {
  final r = await showOrderInfoSheet(context, ref.read(cartProvider).info);
  if (r != null) ref.read(cartProvider.notifier).setInfo(r.info, staff: r.staff);
}

class _CartSheet extends ConsumerWidget {
  const _CartSheet({required this.scroll});
  final ScrollController scroll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final notifier = ref.read(cartProvider.notifier);

    if (cart.isEmpty) {
      return Column(
        children: [
          Expanded(
            child: EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Belum ada item',
              message: 'Ketuk ${biz.itemNoun} di layar kasir untuk menambahkannya.',
            ),
          ),
          if (cart.openOrderId != null)
            Padding(
              padding: const EdgeInsets.all(Space.xl),
              child: Text(
                'Semua item ${cart.info.title} sudah dihapus. Hapus transaksinya lewat daftar "${biz.openOrdersButton}".',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.palette.muted),
              ),
            ),
        ],
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.l, Space.s),
          child: Row(
            children: [
              Text('Transaksi', style: context.text.titleLarge),
              const SizedBox(width: Space.s),
              StatusPill(label: '${cart.lineCount} item · ${qtyText(cart.totalQty)} qty'),
              const Spacer(),
              if (biz.ticketTitle != null)
                PopupMenuButton<bool>(
                  tooltip: biz.ticketTitle!,
                  icon: Icon(biz.type == BusinessType.kafe ? Icons.soup_kitchen_outlined : Icons.assignment_outlined),
                  onSelected: (print) {
                    final store = ref.read(settingsProvider);
                    if (print) {
                      printPlainText(
                          context, (w) => ReceiptBuilder.withWidth(w, () => ReceiptBuilder.ticket(cart, store) ?? ''));
                    } else {
                      shareTicket(cart, store);
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                        value: true,
                        child: ListTile(
                            leading: const Icon(Icons.print_rounded),
                            title: Text('Cetak ${biz.ticketTitle!.toLowerCase()}'))),
                    PopupMenuItem(
                        value: false,
                        child: ListTile(
                            leading: const Icon(Icons.share_rounded),
                            title: Text('Bagikan ${biz.ticketTitle!.toLowerCase()}'))),
                  ],
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.s),
          child: _OrderInfoTile(info: cart.info, saved: cart.openOrderId != null),
        ),
        Expanded(
          child: ListView.separated(
            controller: scroll,
            padding: const EdgeInsets.symmetric(horizontal: Space.l),
            itemCount: cart.lines.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final line = cart.lines[i];
              return Dismissible(
                key: ValueKey(line.productId),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: Space.xl),
                  color: context.palette.dangerSoft,
                  child: Icon(Icons.delete_outline_rounded, color: context.palette.danger),
                ),
                onDismissed: (_) {
                  final removed = line;
                  notifier.remove(line.productId);
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(SnackBar(
                      content: Text('${removed.product.name} dihapus'),
                      action: SnackBarAction(label: 'Urungkan', onPressed: () => notifier.restoreLine(removed, i)),
                    ));
                },
                child: _CartLineTile(line: line),
              );
            },
          ),
        ),
        _CartFooter(cart: cart),
      ],
    );
  }
}

class _OrderInfoTile extends ConsumerWidget {
  const _OrderInfoTile({required this.info, required this.saved});
  final OrderInfo info;
  final bool saved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    return Material(
      color: context.colors.surfaceContainer,
      borderRadius: BorderRadius.circular(Radii.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.md),
        onTap: () => editOrderInfo(context, ref),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.m, vertical: Space.m - 2),
          child: Row(
            children: [
              Icon(
                biz.icon,
                color: context.colors.primary,
              ),
              const SizedBox(width: Space.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(info.describe(), style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(
                      saved
                          ? '${biz.openOrdersTitle} · perubahan perlu disimpan ulang'
                          : (info.hasIdentity ? 'Ketuk untuk mengubah' : 'Ketuk untuk mengisi identitas transaksi'),
                      style: TextStyle(color: palette.muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              Icon(Icons.edit_outlined, size: 18, color: palette.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _CartLineTile extends ConsumerWidget {
  const _CartLineTile({required this.line});
  final CartLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(cartProvider.notifier);
    final palette = context.palette;
    void report(String? err) {
      if (err != null) {
        HapticFeedback.heavyImpact();
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(err)));
      }
    }

    return InkWell(
      onTap: () => showLineEditSheet(context, line),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.m),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(line.product.name,
                      style: context.text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(children: [
                      if (line.priceOverridden)
                        TextSpan(
                          text: '${rupiah(line.product.sellPrice)} ',
                          style: const TextStyle(decoration: TextDecoration.lineThrough),
                        ),
                      TextSpan(text: '${rupiah(line.unitPrice)} / ${line.product.unit}'),
                    ]),
                    style: TextStyle(color: palette.muted, fontSize: 13),
                  ),
                  if (line.staffName != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(children: [
                        Icon(Icons.build_rounded, size: 14, color: context.colors.primary),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '${line.staffName}${line.commissionAmount > 0 ? ' · komisi ${rupiah(line.commissionAmount)}' : ''}',
                            style: TextStyle(color: context.colors.primary, fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ]),
                    )
                  else if (biz.hasStaff && !line.product.trackStock)
                    Text('+ pilih ${biz.staffLower}', style: TextStyle(color: context.colors.primary, fontSize: 12.5)),
                  if (line.hasNote)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(children: [
                        Icon(Icons.sticky_note_2_outlined, size: 14, color: palette.warning),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(line.note!,
                              style: TextStyle(
                                  color: palette.warning,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  fontStyle: FontStyle.italic)),
                        ),
                      ]),
                    ),
                  if (!line.discount.isNone || line.belowCost)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Wrap(spacing: 6, children: [
                        if (!line.discount.isNone)
                          StatusPill(
                              label: 'Diskon ${line.discount.describe()}', tone: Tone.info, icon: Icons.sell_outlined),
                        if (line.belowCost) const StatusPill(label: 'Di bawah modal', tone: Tone.warning),
                      ]),
                    ),
                ],
              ),
            ),
            const SizedBox(width: Space.s),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                QtyStepper(
                  label: qtyText(line.qty),
                  onMinus: () => report(notifier.decrement(line.productId)),
                  onPlus: () => report(notifier.increment(line.productId)),
                  onTapLabel: () async {
                    final q = await showQtySheet(context, product: line.product, initial: line.qty);
                    if (q != null) report(notifier.setQty(line.productId, q));
                  },
                ),
                const SizedBox(height: 4),
                Text(rupiah(line.net), style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CartFooter extends ConsumerStatefulWidget {
  const _CartFooter({required this.cart});
  final CartState cart;

  @override
  ConsumerState<_CartFooter> createState() => _CartFooterState();
}

class _CartFooterState extends ConsumerState<_CartFooter> {
  bool _saving = false;

  Future<void> _saveOrder() async {
    var cart = ref.read(cartProvider);
    if (!cart.info.hasIdentity) {
      final r = await showOrderInfoSheet(context, cart.info,
          requireReason: '${biz.openOrdersTitle} perlu identitas agar mudah dicari.');
      if (r == null || !mounted) return;
      ref.read(cartProvider.notifier).setInfo(r.info, staff: r.staff);
      cart = ref.read(cartProvider);
    }
    setState(() => _saving = true);
    try {
      await ref.read(openOrderRepositoryProvider).save(cart);
      HapticFeedback.mediumImpact();
      ref.read(cartProvider.notifier).clear();
      ref.read(dataVersionProvider.notifier).bump();
      if (mounted) {
        Navigator.pop(
            context,
            _Saved(
                '${cart.info.title} disimpan ke ${biz.openOrdersTitle.toLowerCase()}. Buka lagi lewat tombol "${biz.openOrdersButton}".'));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = widget.cart;
    final palette = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerLow,
        border: Border(top: BorderSide(color: palette.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.xl, Space.m, Space.xl, Space.l),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AmountRow(label: 'Subtotal', value: rupiah(cart.itemsSubtotal)),
              InkWell(
                borderRadius: BorderRadius.circular(Radii.sm),
                onTap: () async {
                  final d = await showDiscountSheet(context,
                      title: 'Diskon transaksi', base: cart.itemsSubtotal, initial: cart.discount);
                  if (d == null) return;
                  final err = ref.read(cartProvider.notifier).setDiscount(d);
                  if (err != null && context.mounted) showSnack(context, err, error: true);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(Icons.sell_outlined, size: 18, color: context.colors.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          cart.discount.isNone
                              ? 'Tambah diskon transaksi'
                              : 'Diskon transaksi (${cart.discount.describe()})',
                          style: TextStyle(color: context.colors.primary, fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (!cart.discount.isNone)
                        Text('-${rupiah(cart.transactionDiscount)}',
                            style: TextStyle(color: palette.info, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
              if (cart.serviceAmount > 0)
                AmountRow(
                    label: 'Biaya layanan ${qtyText(cart.charges.servicePercent)}%', value: rupiah(cart.serviceAmount)),
              if (cart.taxAmount > 0)
                AmountRow(label: 'Pajak ${qtyText(cart.charges.taxPercent)}%', value: rupiah(cart.taxAmount)),
              const Divider(height: Space.l),
              AmountRow(label: 'Total', value: rupiah(cart.total), emphasize: true),
              const SizedBox(height: Space.m),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, TouchSize.hero),
                        padding: const EdgeInsets.symmetric(horizontal: Space.s),
                      ),
                      onPressed: _saving ? null : _saveOrder,
                      icon: Icon(biz.openOrdersIcon, size: 20),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(cart.openOrderId == null ? biz.saveOpenOrderLabel : 'Simpan ulang', maxLines: 1),
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.s),
                  Expanded(
                    flex: 3,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, TouchSize.hero)),
                      onPressed: _saving ? null : () => Navigator.pop(context, _GoPay()),
                      icon: const Icon(Icons.payments_rounded),
                      label: const Text('Bayar'),
                    ),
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
