import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/common.dart';
import 'phone.dart';

/// Membuka chat WhatsApp dengan pesan yang sudah terisi.
/// Kasir tinggal menekan kirim di WhatsApp — aplikasi tidak mengirim otomatis.
Future<bool> openWhatsApp(BuildContext context, String phone, String text) async {
  final number = waNumber(phone);
  if (number == null) {
    showSnack(context, 'Nomor WhatsApp pelanggan belum diisi atau tidak valid.', error: true);
    return false;
  }
  final uri = Uri.https('wa.me', '/$number', {'text': text});
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    showSnack(context, 'WhatsApp tidak bisa dibuka di HP ini.', error: true);
  }
  return ok;
}

Future<void> callPhone(BuildContext context, String phone) async {
  final digits = phone.replaceAll(RegExp(r'[^0-9+]'), '');
  if (digits.length < 8) {
    showSnack(context, 'Nomor telepon belum diisi.', error: true);
    return;
  }
  final ok = await launchUrl(Uri(scheme: 'tel', path: digits));
  if (!ok && context.mounted) showSnack(context, 'Tidak bisa membuka aplikasi telepon.', error: true);
}
