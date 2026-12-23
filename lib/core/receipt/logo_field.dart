import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'receipt_doc.dart';

/// Pilih logo toko untuk struk. Disimpan kecil (PNG base64) di pengaturan
/// supaya ikut terbawa saat backup dan pindah HP.
class LogoField extends StatefulWidget {
  const LogoField({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<LogoField> createState() => _LogoFieldState();
}

class _LogoFieldState extends State<LogoField> {
  bool _busy = false;

  Future<void> _pick() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (file == null) return;
      final buffer = await ui.ImmutableBuffer.fromUint8List(await file.readAsBytes());
      final desc = await ui.ImageDescriptor.encoded(buffer);
      final scale = [400 / desc.width, 220 / desc.height, 1.0].reduce((a, b) => a < b ? a : b);
      final codec = await desc.instantiateCodec(
        targetWidth: (desc.width * scale).ceil(),
        targetHeight: (desc.height * scale).ceil(),
      );
      final image = (await codec.getNextFrame()).image;
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      widget.onChanged(base64Encode(png!.buffer.asUint8List()));
    } catch (_) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Gambar tidak bisa dibaca. Pilih gambar JPG atau PNG lain.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bytes = ReceiptDoc.decodeLogo(widget.value);
    return Row(children: [
      Container(
        width: 72,
        height: 72,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: bytes == null
            ? const Icon(Icons.add_photo_alternate_outlined, color: Color(0xFF5B6763))
            : Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Logo di struk', style: TextStyle(fontWeight: FontWeight.w600)),
          Text('Tampil di struk cetak dan gambar WhatsApp.',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
          Wrap(spacing: 4, children: [
            TextButton(onPressed: _busy ? null : _pick, child: Text(bytes == null ? 'Pilih logo' : 'Ganti logo')),
            if (bytes != null) TextButton(onPressed: () => widget.onChanged(''), child: const Text('Hapus logo')),
          ]),
        ]),
      ),
    ]);
  }
}
