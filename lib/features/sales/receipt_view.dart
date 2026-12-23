import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/business/business.dart';
import '../../core/receipt/receipt_card.dart';
import '../../core/receipt/receipt_share.dart';
import '../../core/widgets/common.dart';
import '../../data/models/sale.dart';
import '../../data/models/store_settings.dart';
import '../../domain/receipt.dart';

/// Pratinjau struk; sama persis dengan gambar yang dikirim ke pelanggan.
class SaleReceipt extends StatelessWidget {
  const SaleReceipt({super.key, required this.sale, required this.store});
  final Sale sale;
  final StoreSettings store;

  @override
  Widget build(BuildContext context) =>
      ReceiptPreview(doc: ReceiptBuilder.doc(sale, store), accent: biz.brand.primary);
}

Future<void> shareReceipt(BuildContext context, Sale sale, StoreSettings store) async {
  try {
    await ReceiptShare.image(ReceiptBuilder.doc(sale, store), biz.brand.primary);
  } catch (_) {
    if (context.mounted) showSnack(context, 'Gambar struk gagal dibuat. Coba lagi, atau pakai Salin teks.', error: true);
  }
}

Future<void> copyReceipt(BuildContext context, Sale sale, StoreSettings store) async {
  await Clipboard.setData(ClipboardData(text: ReceiptBuilder.build(sale, store)));
  if (context.mounted) showSnack(context, 'Struk disalin');
}
