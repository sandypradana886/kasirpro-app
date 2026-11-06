import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/business/business.dart';
import '../../app/providers.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/business_exception.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/sale.dart';
import '../../domain/receipt.dart';
import 'receipt_actions.dart';
import 'receipt_view.dart';
import 'sale_tile.dart';

class SaleDetailScreen extends ConsumerWidget {
  const SaleDetailScreen({super.key, required this.saleId});
  final int saleId;

  Future<void> _void(BuildContext context, WidgetRef ref, Sale sale) async {
    final reason = await promptText(
      context,
      title: 'Batalkan ${sale.number}?',
      message: 'Transaksi tetap tersimpan dengan status "Dibatalkan", stok dikembalikan, '
          'dan omzet di laporan disesuaikan. Tindakan ini tidak bisa diurungkan.',
      hint: 'Alasan pembatalan',
      confirmLabel: 'Batalkan transaksi',
      destructive: true,
      suggestions: const ['Salah input', 'Pulsa gagal masuk', 'Barang dikembalikan'],
    );
    if (reason == null) return;
    try {
      await ref.read(saleRepositoryProvider).voidSale(sale.id, reason);
      ref.read(dataVersionProvider.notifier).bump();
      if (context.mounted) showSnack(context, 'Transaksi dibatalkan, stok dikembalikan');
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sale = ref.watch(saleDetailProvider(saleId));
    final store = ref.watch(settingsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail transaksi'),
        actions: [
          if (sale.valueOrNull != null)
            IconButton(
              tooltip: 'Bagikan struk',
              onPressed: () => shareReceipt(context, sale.value!, store),
              icon: const Icon(Icons.share_rounded),
            ),
        ],
      ),
      body: sale.when(
        loading: () => const LoadingState(),
        error: (e, _) => ErrorState(error: e),
        data: (s) {
          if (s == null) {
            return const EmptyState(
                icon: Icons.receipt_long_outlined,
                title: 'Transaksi tidak ditemukan',
                message: 'Data mungkin sudah dipulihkan dari backup lain.');
          }
          final palette = context.palette;
          return ListView(
            padding: const EdgeInsets.fromLTRB(Space.page, Space.s, Space.page, Space.xxl),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.number, style: context.text.titleLarge),
                        Text('${dateLong(s.createdAt)}, ${timeText(s.createdAt)}',
                            style: TextStyle(color: palette.muted)),
                        const SizedBox(height: 4),
                        Row(children: [
                          Icon(biz.icon, size: 16, color: palette.muted),
                          const SizedBox(width: 4),
                          Flexible(child: Text(s.info.describe(), style: const TextStyle(fontWeight: FontWeight.w600))),
                        ]),
                        if (s.info.odometer != null ||
                            s.info.imei != null ||
                            s.info.kelengkapan != null ||
                            s.info.keluhan != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              [
                                if (s.info.odometer != null) 'KM ${thousands(s.info.odometer!)}',
                                if (s.info.imei != null) 'IMEI ${s.info.imei}',
                                if (s.info.kelengkapan != null) 'Kelengkapan: ${s.info.kelengkapan}',
                                if (s.info.keluhan != null) 'Keluhan: ${s.info.keluhan}',
                              ].join(' · '),
                              style: TextStyle(color: palette.muted, fontSize: 13),
                            ),
                          ),
                      ],
                    ),
                  ),
                  StatusPill(
                    label: s.status.label,
                    tone: s.isVoided ? Tone.danger : Tone.success,
                    icon: s.isVoided ? Icons.block_rounded : Icons.check_rounded,
                  ),
                ],
              ),
              if (s.isVoided) ...[
                const SizedBox(height: Space.m),
                Container(
                  padding: const EdgeInsets.all(Space.m),
                  decoration: BoxDecoration(color: palette.dangerSoft, borderRadius: BorderRadius.circular(Radii.md)),
                  child: Text(
                    'Dibatalkan ${s.voidedAt == null ? '' : dateTimeText(s.voidedAt!)}\nAlasan: ${s.voidReason ?? '-'}',
                    style: TextStyle(color: palette.danger, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
              const SizedBox(height: Space.l),
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: Space.s),
                child: Column(
                  children: [
                    for (final item in s.items)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.s),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(item.productName, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  Text(
                                    '${qtyText(item.qty)} ${item.unit} × ${rupiah(item.unitPrice)}'
                                    '${item.priceOverridden ? ' (normal ${rupiah(item.originalPrice)})' : ''}',
                                    style: TextStyle(color: palette.muted, fontSize: 13),
                                  ),
                                  if (item.discountAmount > 0)
                                    Text('Diskon -${rupiah(item.discountAmount)}',
                                        style: TextStyle(color: palette.info, fontSize: 13)),
                                  if (item.staffName != null)
                                    Text(
                                        'Dikerjakan ${item.staffName}'
                                        '${item.commissionAmount > 0 ? ' · komisi ${rupiah(item.commissionAmount)}' : ''}',
                                        style: TextStyle(color: context.colors.primary, fontSize: 13)),
                                  if (item.note != null && item.note!.isNotEmpty)
                                    Text('Catatan: ${item.note}',
                                        style: TextStyle(
                                            color: palette.warning, fontSize: 13, fontStyle: FontStyle.italic)),
                                ],
                              ),
                            ),
                            Text(rupiah(item.lineTotal), style: const TextStyle(fontWeight: FontWeight.w700)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: Space.s),
              AppCard(
                child: Column(
                  children: [
                    AmountRow(label: 'Subtotal', value: rupiah(s.itemsSubtotal)),
                    if (s.discountAmount > 0)
                      AmountRow(
                          label: 'Diskon transaksi', value: '-${rupiah(s.discountAmount)}', valueColor: palette.info),
                    if (s.serviceAmount > 0) AmountRow(label: 'Biaya layanan', value: rupiah(s.serviceAmount)),
                    if (s.taxAmount > 0) AmountRow(label: 'Pajak', value: rupiah(s.taxAmount)),
                    const Divider(height: Space.l),
                    AmountRow(label: 'Total', value: rupiah(s.total), emphasize: true),
                    const SizedBox(height: Space.s),
                    Row(children: [
                      Icon(paymentIcon(s.paymentMethod), size: 18, color: palette.muted),
                      const SizedBox(width: Space.s),
                      Expanded(child: Text('Dibayar ${s.paymentMethod.label}', style: TextStyle(color: palette.muted))),
                      Text(rupiah(s.paidAmount), style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]),
                    if (s.paymentMethod == PaymentMethod.cash)
                      AmountRow(label: 'Kembalian', value: rupiah(s.changeAmount)),
                    const Divider(height: Space.l),
                    AmountRow(label: 'Harga modal', value: rupiah(s.costTotal)),
                    AmountRow(
                      label: 'Laba kotor',
                      value: rupiah(s.grossProfit),
                      valueColor: s.grossProfit < 0 ? palette.danger : palette.success,
                    ),
                  ],
                ),
              ),
              if (s.note != null) ...[
                const SizedBox(height: Space.s),
                AppCard(
                  child: Row(children: [
                    Icon(Icons.sticky_note_2_outlined, color: palette.muted),
                    const SizedBox(width: Space.m),
                    Expanded(child: Text(s.note!)),
                  ]),
                ),
              ],
              const SizedBox(height: Space.xl),
              const SectionHeader(title: 'Struk'),
              ReceiptPaper(text: ReceiptBuilder.build(s, store)),
              const SizedBox(height: Space.l),
              ReceiptActions(sale: s, store: store),
              if (!s.isVoided) ...[
                const SizedBox(height: Space.xl),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: palette.danger),
                  onPressed: () => _void(context, ref, s),
                  icon: const Icon(Icons.block_rounded),
                  label: const Text('Batalkan / retur transaksi'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
