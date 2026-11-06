import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/utils/business_exception.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/phone.dart';
import '../../core/widgets/common.dart';
import '../../data/models/order.dart';
import '../../domain/wa_messages.dart';
import 'payment_sheet.dart';
import 'wa_sheet.dart';

/// Memajukan status satu langkah dengan perilaku yang paling membantu kasir:
/// - Antrian → Diproses: langsung, bisa diurungkan.
/// - Diproses → Siap: langsung, lalu menawarkan kabar WhatsApp ke pelanggan.
/// - Siap → Diambil: pelunasan dulu bila masih ada sisa, lalu konfirmasi jumlah potong.
Future<void> advanceOrder(BuildContext context, WidgetRef ref, LaundryOrder o) async {
  final repo = ref.read(orderRepositoryProvider);
  final next = o.status.next;
  if (next == null) return;

  try {
    if (next == OrderStatus.done) {
      await _pickUp(context, ref, o);
      return;
    }
    await repo.advance(o.id);
    HapticFeedback.mediumImpact();
    ref.read(dataVersionProvider.notifier).bump();
    if (!context.mounted) return;

    if (next == OrderStatus.ready && waNumber(o.customerPhone) != null) {
      final updated = await repo.get(o.id);
      if (updated != null && context.mounted) {
        showSnack(context, '${o.number} siap diambil');
        await showWaSheet(context, updated, ref.read(settingsProvider), initial: WaMessageKind.ready);
      }
      return;
    }
    showSnack(
      context,
      '${o.number} → ${next.label}',
      action: SnackBarAction(label: 'Urungkan', onPressed: () => revertOrder(context, ref, o.id)),
    );
  } catch (e) {
    if (context.mounted) showSnack(context, friendlyError(e), error: true);
  }
}

Future<void> _pickUp(BuildContext context, WidgetRef ref, LaundryOrder o) async {
  final repo = ref.read(orderRepositoryProvider);
  PaySheetResult? pay;
  if (o.remaining > 0) {
    pay = await showPaySheet(
      context,
      mode: PaySheetMode.pickup,
      total: o.total,
      remaining: o.remaining,
    );
    if (pay == null) return;
  } else {
    final pieces = o.pieceCount != null && o.pieceCount! > 0 ? '\n\nCocokkan jumlahnya: ${o.pieceCount} potong.' : '';
    final ok = await confirmAction(
      context,
      title: 'Serahkan cucian?',
      message: '${o.number} untuk ${o.customerName} sudah lunas.$pieces',
      confirmLabel: 'Serahkan',
      icon: Icons.shopping_bag_rounded,
    );
    if (!ok) return;
  }
  await repo.pickUp(o.id, payment: pay?.payment, allowDebt: pay?.allowDebt ?? false);
  HapticFeedback.mediumImpact();
  ref.read(dataVersionProvider.notifier).bump();
  if (!context.mounted) return;
  final paidNow = pay?.payment?.amount ?? 0;
  final debt = o.remaining - paidNow;
  showSnack(
    context,
    debt > 0
        ? 'Cucian diserahkan · piutang ${rupiah(debt)}'
        : (paidNow > 0 ? 'Lunas ${rupiah(paidNow)} · cucian diserahkan' : 'Cucian diserahkan'),
    action: SnackBarAction(label: 'Urungkan', onPressed: () => revertOrder(context, ref, o.id)),
  );
}

Future<void> revertOrder(BuildContext context, WidgetRef ref, int id) async {
  try {
    await ref.read(orderRepositoryProvider).revert(id);
    ref.read(dataVersionProvider.notifier).bump();
  } catch (e) {
    if (context.mounted) showSnack(context, friendlyError(e), error: true);
  }
}
