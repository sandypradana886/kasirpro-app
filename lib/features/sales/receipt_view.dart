import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/common.dart';
import '../../data/models/sale.dart';
import '../../data/models/store_settings.dart';
import '../../domain/receipt.dart';

/// Pratinjau struk ala kertas thermal.
class ReceiptPaper extends StatelessWidget {
  const ReceiptPaper({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.l),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF232A27) : const Color(0xFFFFFEFA),
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: context.palette.line),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.topCenter,
        child: Text(
          text,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 13,
            height: 1.35,
            color: dark ? const Color(0xFFE7ECE9) : const Color(0xFF27302B),
          ),
        ),
      ),
    );
  }
}

Future<void> shareReceipt(BuildContext context, Sale sale, StoreSettings store) async {
  final text = ReceiptBuilder.build(sale, store);
  await Share.share(text, subject: 'Struk ${sale.number}');
}

Future<void> copyReceipt(BuildContext context, Sale sale, StoreSettings store) async {
  await Clipboard.setData(ClipboardData(text: ReceiptBuilder.build(sale, store)));
  if (context.mounted) showSnack(context, 'Struk disalin');
}
