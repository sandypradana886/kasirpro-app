import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/order_widgets.dart';
import '../../data/models/order.dart';
import 'order_actions.dart';

/// Kartu cucian di daftar. Tombol aksi di kanan bawah memajukan status
/// tanpa perlu membuka detail — inti kecepatan kerja di meja kasir.
class OrderTile extends ConsumerWidget {
  const OrderTile({super.key, required this.order, required this.now, this.showAction = true});

  final LaundryOrder order;
  final DateTime now;
  final bool showAction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final o = order;
    final palette = context.palette;
    final late = o.isLate(now);
    final next = o.status.next;

    final tone = statusTone(o.status);
    final (fg, bg) = switch (tone) {
      Tone.info => (palette.info, palette.infoSoft),
      Tone.success => (palette.success, palette.successSoft),
      Tone.danger => (palette.danger, palette.dangerSoft),
      _ => (palette.muted, context.colors.surfaceContainerHigh),
    };

    return AppCard(
      padding: EdgeInsets.zero,
      onTap: () => context.push(Routes.order(o.id)),
      color: late ? palette.dangerSoft.withValues(alpha: 0.45) : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Space.m, Space.m, Space.m, Space.m),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.md)),
              child: Icon(statusIcon(o.status), color: fg, size: 22),
            ),
            const SizedBox(width: Space.m),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text(o.customerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  if (o.speed != OrderSpeed.regular) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.bolt_rounded, size: 18, color: palette.warning),
                    Text(o.speed.label,
                        style: TextStyle(color: palette.warning, fontSize: 12, fontWeight: FontWeight.w800)),
                  ],
                ]),
                const SizedBox(height: 2),
                Text(
                  '${o.number}  ·  ${itemsSummary(o)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: palette.muted, fontSize: 13, height: 1.35),
                ),
              ]),
            ),
            const SizedBox(width: Space.s),
            Text(rupiah(o.total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          ]),
          const SizedBox(height: Space.m),
          Row(children: [
            Expanded(
              child: Wrap(
                spacing: Space.s,
                runSpacing: Space.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  DueLabel(order: o, now: now),
                  PaymentPill(order: o),
                ],
              ),
            ),
            if (showAction && next != null) ...[
              const SizedBox(width: Space.s),
              _NextButton(order: o, next: next),
            ] else if (!o.status.isActive)
              OrderStatusPill(status: o.status),
          ]),
        ]),
      ),
    );
  }
}

class _NextButton extends ConsumerWidget {
  const _NextButton({required this.order, required this.next});

  final LaundryOrder order;
  final OrderStatus next;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (label, icon) = switch (next) {
      OrderStatus.washing => ('Proses', Icons.play_arrow_rounded),
      OrderStatus.ready => ('Siap', Icons.check_rounded),
      OrderStatus.done => ('Ambil', Icons.shopping_bag_outlined),
      _ => (next.label, Icons.arrow_forward_rounded),
    };
    final filled = next == OrderStatus.done || next == OrderStatus.ready;
    const style = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(0, 40)),
      padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14)),
      visualDensity: VisualDensity.compact,
    );
    void onPressed() => advanceOrder(context, ref, order);
    return filled
        ? FilledButton.icon(style: style, onPressed: onPressed, icon: Icon(icon, size: 18), label: Text(label))
        : FilledButton.tonalIcon(style: style, onPressed: onPressed, icon: Icon(icon, size: 18), label: Text(label));
  }
}
