import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../core/theme/app_palette.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/common.dart';
import '../../data/models/sale.dart';

IconData paymentIcon(PaymentMethod m) => switch (m) {
      PaymentMethod.cash => Icons.payments_outlined,
      PaymentMethod.transfer => Icons.account_balance_outlined,
      PaymentMethod.qris => Icons.qr_code_2_rounded,
    };

class SaleTile extends StatelessWidget {
  const SaleTile({super.key, required this.sale, this.showDate = false});

  final Sale sale;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final s = sale;
    final palette = context.palette;
    return ListTile(
      onTap: () => context.push(Routes.sale(s.id)),
      leading: CircleAvatar(
        backgroundColor: s.isVoided ? palette.dangerSoft : context.colors.primaryContainer,
        child: Icon(s.isVoided ? Icons.block_rounded : paymentIcon(s.paymentMethod),
            color: s.isVoided ? palette.danger : context.colors.onPrimaryContainer, size: 20),
      ),
      title: Text(s.info.hasIdentity ? '${s.number} · ${s.info.title}' : s.number,
          style: const TextStyle(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${showDate ? dateTimeText(s.createdAt) : timeText(s.createdAt)} · '
        '${s.paymentMethod.label} · ${qtyText(s.itemQty)} item',
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            rupiah(s.total),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 15,
              decoration: s.isVoided ? TextDecoration.lineThrough : null,
              color: s.isVoided ? palette.muted : null,
            ),
          ),
          if (s.isVoided) const StatusPill(label: 'Dibatalkan', tone: Tone.danger),
        ],
      ),
    );
  }
}
