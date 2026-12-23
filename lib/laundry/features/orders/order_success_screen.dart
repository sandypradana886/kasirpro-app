import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/phone.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/order_widgets.dart';
import '../../domain/wa_messages.dart';
import 'order_detail_screen.dart' show printNota;
import 'wa_sheet.dart';

/// Setelah nota disimpan: nomor nota ditampilkan besar untuk ditulis di label
/// kantong cucian, lalu kirim nota ke WhatsApp pelanggan dalam satu ketukan.
class OrderSuccessScreen extends ConsumerWidget {
  const OrderSuccessScreen({super.key, required this.orderId});
  final int orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order = ref.watch(orderDetailProvider(orderId));
    final store = ref.watch(settingsProvider);

    void finish() => context.go(Routes.orders);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) finish();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          actions: [IconButton(tooltip: 'Tutup', onPressed: finish, icon: const Icon(Icons.close_rounded))],
        ),
        body: order.when(
          loading: () => const LoadingState(),
          error: (e, _) => ErrorState(error: e),
          data: (o) {
            if (o == null) return const ErrorState(error: 'Nota tidak ditemukan');
            final palette = context.palette;
            final hasPhone = waNumber(o.customerPhone) != null;
            return ListView(
              padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
              children: [
                Center(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 520),
                    curve: Curves.elasticOut,
                    builder: (_, v, child) => Transform.scale(scale: v, child: child),
                    child: CircleAvatar(
                      radius: 36,
                      backgroundColor: palette.successSoft,
                      child: Icon(Icons.check_rounded, size: 44, color: palette.success),
                    ),
                  ),
                ),
                const SizedBox(height: Space.m),
                Text('Cucian diterima', textAlign: TextAlign.center, style: context.text.headlineSmall),
                Text(o.customerName, textAlign: TextAlign.center, style: TextStyle(color: palette.muted)),
                const SizedBox(height: Space.l),
                InkWell(
                  borderRadius: BorderRadius.circular(Radii.lg),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: o.number));
                    showSnack(context, 'Nomor nota disalin');
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: Space.l),
                    decoration: BoxDecoration(
                      color: context.colors.primaryContainer,
                      borderRadius: BorderRadius.circular(Radii.lg),
                    ),
                    child: Column(children: [
                      Text('Tulis di label kantong',
                          style: TextStyle(color: context.colors.onPrimaryContainer, fontSize: 13)),
                      Text(
                        o.number,
                        style: context.text.headlineMedium?.copyWith(
                          color: context.colors.onPrimaryContainer,
                          letterSpacing: 1,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (o.pieceCount != null && o.pieceCount! > 0)
                        Text('${o.pieceCount} potong',
                            style: TextStyle(color: context.colors.onPrimaryContainer, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
                const SizedBox(height: Space.l),
                AppCard(
                  child: Column(children: [
                    AmountRow(label: 'Total', value: rupiah(o.total)),
                    AmountRow(label: 'Dibayar', value: rupiah(o.paidAmount)),
                    AmountRow(
                      label: o.remaining > 0 ? 'Sisa (bayar saat ambil)' : 'Status',
                      value: o.remaining > 0 ? rupiah(o.remaining) : 'LUNAS',
                      valueColor: o.remaining > 0 ? palette.warning : palette.success,
                    ),
                    const Divider(height: Space.l),
                    Row(children: [
                      Icon(Icons.event_available_rounded, size: 18, color: palette.muted),
                      const SizedBox(width: Space.s),
                      Text('Selesai', style: TextStyle(color: palette.muted)),
                      const Spacer(),
                      Text(relativeDay(o.dueAt, DateTime.now()), style: const TextStyle(fontWeight: FontWeight.w700)),
                    ]),
                  ]),
                ),
                const SizedBox(height: Space.xl),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF128C7E),
                    minimumSize: const Size(0, TouchSize.hero),
                  ),
                  onPressed: hasPhone ? () => showWaSheet(context, o, store, initial: WaMessageKind.nota) : null,
                  icon: const Icon(Icons.chat_rounded),
                  label: Text(hasPhone ? 'Kirim nota ke WhatsApp' : 'Nomor HP belum diisi'),
                ),
                const SizedBox(height: Space.s),
                Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => printNota(context, o, store),
                      icon: const Icon(Icons.print_outlined),
                      label: const Text('Cetak nota'),
                    ),
                  ),
                  const SizedBox(width: Space.s),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => shareNota(context, o, store),
                      icon: const Icon(Icons.share_rounded),
                      label: const Text('Bagikan'),
                    ),
                  ),
                ]),
                const SizedBox(height: Space.s),
                Row(children: [
                  Expanded(
                    child: TextButton.icon(
                      onPressed: () => context.pushReplacement(Routes.newOrder()),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Terima lagi'),
                    ),
                  ),
                  Expanded(
                    child: TextButton(onPressed: finish, child: const Text('Selesai')),
                  ),
                ]),
              ],
            );
          },
        ),
      ),
    );
  }
}
