import 'package:flutter/material.dart';

import '../../data/models/order.dart';
import '../theme/app_palette.dart';
import '../utils/formatters.dart';
import 'common.dart';

Tone statusTone(OrderStatus s) => switch (s) {
      OrderStatus.received => Tone.neutral,
      OrderStatus.washing => Tone.info,
      OrderStatus.ready => Tone.success,
      OrderStatus.done => Tone.neutral,
      OrderStatus.cancelled => Tone.danger,
    };

IconData statusIcon(OrderStatus s) => switch (s) {
      OrderStatus.received => Icons.inbox_rounded,
      OrderStatus.washing => Icons.local_laundry_service_rounded,
      OrderStatus.ready => Icons.check_circle_rounded,
      OrderStatus.done => Icons.shopping_bag_rounded,
      OrderStatus.cancelled => Icons.block_rounded,
    };

IconData methodIcon(PaymentMethod m) => switch (m) {
      PaymentMethod.cash => Icons.payments_outlined,
      PaymentMethod.transfer => Icons.account_balance_outlined,
      PaymentMethod.qris => Icons.qr_code_2_rounded,
    };

class OrderStatusPill extends StatelessWidget {
  const OrderStatusPill({super.key, required this.status});
  final OrderStatus status;

  @override
  Widget build(BuildContext context) =>
      StatusPill(label: status.label, tone: statusTone(status), icon: statusIcon(status));
}

class PaymentPill extends StatelessWidget {
  const PaymentPill({super.key, required this.order});
  final LaundryOrder order;

  @override
  Widget build(BuildContext context) {
    if (order.status == OrderStatus.cancelled) return const SizedBox.shrink();
    return switch (order.paymentStatus) {
      PaymentStatus.paid => const StatusPill(label: 'Lunas', tone: Tone.success),
      PaymentStatus.partial => StatusPill(label: 'DP · sisa ${rupiahCompact(order.remaining)}', tone: Tone.warning),
      PaymentStatus.unpaid => const StatusPill(label: 'Belum bayar', tone: Tone.warning),
    };
  }
}

/// Teks tenggat yang berwarna sesuai urgensi:
/// "Terlambat 5 jam" · "Hari ini 16.00" · "Besok 10.00" · "Kam, 17 Okt 14.00"
class DueLabel extends StatelessWidget {
  const DueLabel({super.key, required this.order, required this.now, this.style});

  final LaundryOrder order;
  final DateTime now;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (text, color, icon) = describe(order, now, p);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: (style ?? const TextStyle(fontSize: 13)).copyWith(color: color, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  static (String, Color, IconData) describe(LaundryOrder o, DateTime now, AppPalette p) {
    switch (o.status) {
      case OrderStatus.cancelled:
        return ('Dibatalkan', p.danger, Icons.block_rounded);
      case OrderStatus.done:
        return (
          'Diambil ${o.pickedUpAt == null ? '' : relativeDay(o.pickedUpAt!, now)}',
          p.muted,
          Icons.shopping_bag_outlined
        );
      case OrderStatus.ready:
        final d = o.waitingDays(now);
        return (
          d <= 0 ? 'Siap sejak ${timeText(o.readyAt ?? now)}' : 'Menunggu diambil $d hari',
          d >= 3 ? p.warning : p.success,
          Icons.inventory_2_outlined,
        );
      case OrderStatus.received:
      case OrderStatus.washing:
        if (o.dueAt.isBefore(now)) {
          return ('Terlambat ${durationShort(now.difference(o.dueAt))}', p.danger, Icons.warning_amber_rounded);
        }
        final soon = o.dueAt.difference(now).inHours < 6;
        return ('Selesai ${relativeDay(o.dueAt, now)}', soon ? p.warning : p.muted, Icons.schedule_rounded);
    }
  }
}

/// "hari ini 16.00" · "besok 10.00" · "kemarin 09.30" · "Kam, 17 Okt 14.00"
String relativeDay(DateTime d, DateTime now) {
  final day = DateTime(d.year, d.month, d.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = day.difference(today).inDays;
  final t = timeText(d);
  return switch (diff) {
    0 => 'hari ini $t',
    1 => 'besok $t',
    -1 => 'kemarin $t',
    _ => '${weekdayShort(d)}, ${dayMonth(d)} $t',
  };
}

/// 45 mnt · 5 jam · 2 hari
String durationShort(Duration d) {
  if (d.inMinutes < 60) return '${d.inMinutes} mnt';
  if (d.inHours < 24) return '${d.inHours} jam';
  return '${d.inDays} hari';
}

/// "5,2 kg Cuci Kering Setrika · Bed Cover Besar ×1"
String itemsSummary(LaundryOrder o) => o.items.map((i) {
      final qty = qtyText(i.qty);
      return i.unit.decimal ? '$qty ${i.unit.label} ${i.serviceName}' : '${i.serviceName} ×$qty';
    }).join(' · ');
