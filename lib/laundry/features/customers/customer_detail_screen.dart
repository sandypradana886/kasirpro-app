import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/launcher.dart';
import '../../core/utils/phone.dart';
import '../../core/widgets/common.dart';
import '../../data/models/order.dart';
import '../../data/repositories/order_repository.dart';
import '../orders/order_tile.dart';
import 'customer_form_sheet.dart';

class CustomerDetailScreen extends ConsumerWidget {
  const CustomerDetailScreen({super.key, required this.customerId});
  final int customerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(customerSummaryProvider(customerId));
    final orders =
        ref.watch(orderListProvider(OrderQuery(filter: OrderFilter.all, customerId: customerId, limit: 100)));
    final store = ref.watch(settingsProvider);
    final palette = context.palette;
    final now = DateTime.now();

    return summary.when(
      loading: () => Scaffold(appBar: AppBar(), body: const LoadingState()),
      error: (e, _) => Scaffold(appBar: AppBar(), body: ErrorState(error: e)),
      data: (s) {
        if (s == null) return Scaffold(appBar: AppBar(), body: const ErrorState(error: 'Pelanggan tidak ditemukan'));
        final c = s.customer;
        final hasPhone = waNumber(c.phone) != null;
        final unpaid =
            orders.valueOrNull?.where((o) => o.status == OrderStatus.done && o.remaining > 0).toList() ?? const [];

        String billText() {
          final lines =
              unpaid.map((o) => '• ${o.number} (${dateShort(o.createdAt)}): ${rupiah(o.remaining)}').join('\n');
          final pay =
              store.paymentInfo.trim().isEmpty ? '' : '\n\nPembayaran bisa transfer ke:\n${store.paymentInfo.trim()}';
          return 'Halo ${c.name} 👋\nBerikut rincian tagihan laundry di *${store.storeName}*:\n\n$lines\n\n'
              'Total: *${rupiah(s.outstanding)}*$pay\n\nTerima kasih 🙏';
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(c.name),
            actions: [
              IconButton(
                tooltip: 'Ubah',
                onPressed: () => showCustomerForm(context, customer: c),
                icon: const Icon(Icons.edit_outlined),
              ),
              if (s.orderCount == 0)
                IconButton(
                  tooltip: 'Hapus',
                  onPressed: () async {
                    if (await deleteCustomer(context, ref, c) && context.mounted) context.pop();
                  },
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            heroTag: 'fab-customer',
            onPressed: () => context.push(Routes.newOrder(customerId: c.id)),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Terima cucian'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 100),
            children: [
              AppCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    InitialAvatar(name: c.name, color: colorForName(c.name), size: 52),
                    const SizedBox(width: Space.m),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c.name, style: context.text.titleLarge),
                        Text(hasPhone ? prettyPhone(c.phone) : 'Nomor HP belum diisi',
                            style: TextStyle(color: palette.muted)),
                      ]),
                    ),
                  ]),
                  if (c.address.isNotEmpty || c.note.isNotEmpty) ...[
                    const SizedBox(height: Space.m),
                    if (c.address.isNotEmpty)
                      Row(children: [
                        Icon(Icons.place_outlined, size: 18, color: palette.muted),
                        const SizedBox(width: Space.s),
                        Expanded(child: Text(c.address)),
                      ]),
                    if (c.note.isNotEmpty)
                      Row(children: [
                        Icon(Icons.sticky_note_2_outlined, size: 18, color: palette.muted),
                        const SizedBox(width: Space.s),
                        Expanded(child: Text(c.note)),
                      ]),
                  ],
                  if (hasPhone) ...[
                    const SizedBox(height: Space.m),
                    Row(children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => callPhone(context, c.phone),
                          icon: const Icon(Icons.call_outlined, size: 18),
                          label: const Text('Telepon'),
                        ),
                      ),
                      const SizedBox(width: Space.s),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => openWhatsApp(context, c.phone, 'Halo ${c.name} 👋\n'),
                          icon: const Icon(Icons.chat_outlined, size: 18),
                          label: const Text('WhatsApp'),
                        ),
                      ),
                    ]),
                  ],
                ]),
              ),
              const SizedBox(height: Space.m),
              Row(children: [
                _Stat(label: 'Laundry', value: '${s.orderCount}×'),
                const SizedBox(width: Space.s),
                _Stat(label: 'Total belanja', value: rupiahCompact(s.totalSpent)),
                const SizedBox(width: Space.s),
                _Stat(
                  label: 'Piutang',
                  value: s.outstanding > 0 ? rupiahCompact(s.outstanding) : '–',
                  color: s.outstanding > 0 ? palette.warning : null,
                ),
              ]),
              if (s.outstanding > 0 && hasPhone) ...[
                const SizedBox(height: Space.m),
                FilledButton.tonalIcon(
                  onPressed: () => openWhatsApp(context, c.phone, billText()),
                  icon: const Icon(Icons.request_quote_outlined),
                  label: Text('Kirim tagihan ${rupiah(s.outstanding)}'),
                ),
              ],
              const SizedBox(height: Space.xl),
              const SectionHeader(title: 'Riwayat nota'),
              ...orders.when(
                loading: () => [const LoadingState()],
                error: (e, _) => [ErrorState(error: e)],
                data: (list) => list.isEmpty
                    ? [
                        const AppCard(
                          child: EmptyState(
                            compact: true,
                            icon: Icons.receipt_long_outlined,
                            title: 'Belum ada nota',
                            message: 'Terima cucian pertama pelanggan ini.',
                          ),
                        ),
                      ]
                    : [
                        for (final o in list) ...[OrderTile(order: o, now: now), const SizedBox(height: Space.s)]
                      ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Expanded(
        child: AppCard(
          padding: const EdgeInsets.symmetric(vertical: Space.m, horizontal: Space.s),
          child: Column(children: [
            Text(value, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: color)),
            Text(label, style: TextStyle(color: context.palette.muted, fontSize: 12)),
          ]),
        ),
      );
}
