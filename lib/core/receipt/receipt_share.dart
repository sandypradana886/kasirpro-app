import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../laundry/core/utils/phone.dart';
import 'receipt_card.dart';
import 'receipt_doc.dart';

/// Membagikan struk sebagai gambar.
abstract final class ReceiptShare {
  static const _channel = MethodChannel('kasirpro/share');

  static Future<File> _file(ReceiptDoc doc, Color accent) async {
    final png = await renderReceiptPng(doc, accent);
    // Nama folder ini terdaftar di res/xml/receipt_paths.xml.
    final dir = Directory(p.join((await getTemporaryDirectory()).path, 'struk'));
    await dir.create(recursive: true);
    // Berkas lama dibuang, kecuali yang mungkin masih dibaca WhatsApp.
    final limit = DateTime.now().subtract(const Duration(hours: 6));
    await for (final f in dir.list()) {
      if (f is File && (await f.lastModified()).isBefore(limit)) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
    final name = '${doc.title}-${doc.number}'.replaceAll(RegExp(r'[^A-Za-z0-9-]'), '-');
    return File(p.join(dir.path, '$name.png'))..writeAsBytesSync(png);
  }

  /// Lembar berbagi Android (semua aplikasi).
  static Future<void> image(ReceiptDoc doc, Color accent) async {
    final file = await _file(doc, accent);
    await Share.shareXFiles([XFile(file.path, mimeType: 'image/png')], subject: '${doc.title} ${doc.number}');
  }

  /// Membuka chat WhatsApp [phone] dengan gambar struk dan [caption] siap
  /// dikirim. Bila WhatsApp tidak ada, memakai lembar berbagi biasa.
  /// Mengembalikan false bila pengguna batal memilih aplikasi.
  static Future<bool> whatsApp(BuildContext context, ReceiptDoc doc, Color accent,
      {required String phone, required String caption}) async {
    var apps = const <String>[];
    try {
      apps = await _channel.invokeListMethod<String>('whatsappApps') ?? const [];
    } catch (_) {}
    String? app = apps.firstOrNull;
    if (apps.length > 1) {
      if (!context.mounted) return false;
      app = await _pickApp(context, apps);
      if (app == null) return false;
    }
    final file = await _file(doc, accent);
    if (app != null) {
      try {
        final ok = await _channel.invokeMethod<bool>('whatsappImage', {
          'package': app,
          'path': file.path,
          'phone': waNumber(phone),
          'text': caption,
        });
        if (ok == true) return true;
      } catch (_) {}
    }
    await Share.shareXFiles([XFile(file.path, mimeType: 'image/png')], text: caption);
    return true;
  }

  static Future<String?> _pickApp(BuildContext context, List<String> apps) => showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        useRootNavigator: true,
        builder: (context) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final a in apps)
              ListTile(
                leading: const Icon(Icons.chat_rounded, color: Color(0xFF128C7E)),
                title: Text(a == 'com.whatsapp.w4b' ? 'WhatsApp Business' : 'WhatsApp'),
                onTap: () => Navigator.pop(context, a),
              ),
            const SizedBox(height: 12),
          ]),
        ),
      );
}
