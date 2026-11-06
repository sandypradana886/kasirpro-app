import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/business/business.dart';
import '../../app/providers.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/order.dart';
import 'cart_controller.dart';

/// Daftar antrian pelanggan. Ketuk untuk membuka ke keranjang,
/// tambah layanan, lalu simpan lagi atau langsung bayar.
Future<void> showOpenOrdersSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scroll) => _OpenOrdersSheet(scroll: scroll),
    ),
  );
}

class _OpenOrdersSheet extends ConsumerWidget {
  const _OpenOrdersSheet({required this.scroll});
  final ScrollController scroll;

  Future<void> _open(BuildContext context, WidgetRef ref, OpenOrder order) async {
    final cart = ref.read(cartProvider);
    if (!cart.isEmpty && cart.openOrderId != order.id) {
      final ok = await confirmAction(
        context,
        title: 'Ganti isi keranjang?',
        message: cart.openOrderId == null
            ? 'Keranjang berisi ${cart.lineCount} item yang belum disimpan dan akan dibuang.'
            : 'Perubahan pada transaksi yang sedang dibuka belum disimpan dan akan dibuang.',
        confirmLabel: 'Buka ${order.info.title}',
        destructive: true,
      );
      if (!ok) return;
    }
    final missing = await ref.read(cartProvider.notifier).loadOpenOrder(order);
    if (!context.mounted) return;
    Navigator.pop(context);
    if (missing.isNotEmpty) {
      showSnack(context, 'Item tidak tersedia lagi & dilewati: ${missing.join(', ')}', error: true);
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, OpenOrder order) async {
    final ok = await confirmAction(
      context,
      title: 'Hapus ${order.info.title} dari ${biz.openOrdersTitle.toLowerCase()}?',
      message: 'Transaksi belum dibayar. Hapus hanya bila pelanggan batal.',
      confirmLabel: 'Hapus',
      destructive: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!ok) return;
    await ref.read(openOrderRepositoryProvider).delete(order.id);
    if (ref.read(cartProvider).openOrderId == order.id) ref.read(cartProvider.notifier).clear();
    ref.read(dataVersionProvider.notifier).bump();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(openOrdersProvider);
    final openId = ref.watch(cartProvider.select((c) => c.openOrderId));
    final palette = context.palette;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.l, Space.s),
          child: Row(
            children: [
              Text(biz.openOrdersTitle, style: context.text.titleLarge),
              const SizedBox(width: Space.s),
              if (orders.valueOrNull?.isNotEmpty ?? false) StatusPill(label: '${orders.value!.length} belum dibayar'),
            ],
          ),
        ),
        Expanded(
          child: orders.when(
            loading: () => const LoadingState(),
            error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(openOrdersProvider)),
            data: (list) {
              if (list.isEmpty) {
                return EmptyState(
                  icon: biz.openOrdersIcon,
                  title: 'Belum ada ${biz.openOrdersTitle.toLowerCase()}',
                  message:
                      'Saat HP dititipkan, isi tipe, kelengkapan & keluhan, pilih jasa/part, lalu tekan "Simpan servis". Bayar saat diambil.',
                );
              }
              return ListView.separated(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.xl),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: Space.s),
                itemBuilder: (_, i) {
                  final o = list[i];
                  final active = o.id == openId;
                  final waited = DateTime.now().difference(o.createdAt);
                  return AppCard(
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      contentPadding: const EdgeInsets.fromLTRB(Space.l, Space.xs, Space.xs, Space.xs),
                      onTap: () => _open(context, ref, o),
                      leading: CircleAvatar(
                        backgroundColor: active ? context.colors.primary : context.colors.primaryContainer,
                        foregroundColor: active ? context.colors.onPrimary : context.colors.onPrimaryContainer,
                        child: Text('${i + 1}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                      title: Text(
                        [o.info.title, if (o.info.staffName != null) o.info.staffName!].join(' · '),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${o.lines.length} item · ${o.lines.map((l) => l.name).take(2).join(', ')} · ${_waited(waited)}'
                        '${active ? '\nSedang dibuka di keranjang' : ''}',
                        style: TextStyle(color: active ? context.colors.primary : palette.muted),
                      ),
                      isThreeLine: active,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(rupiah(o.total), style: const TextStyle(fontWeight: FontWeight.w800)),
                          IconButton(
                            tooltip: 'Hapus',
                            onPressed: () => _delete(context, ref, o),
                            icon: Icon(Icons.delete_outline_rounded, color: palette.muted),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  static String _waited(Duration d) {
    if (d.inMinutes < 1) return 'baru saja';
    if (d.inMinutes < 60) return '${d.inMinutes} menit lalu';
    if (d.inHours < 24) return '${d.inHours} jam lalu';
    return '${d.inDays} hari lalu';
  }
}
