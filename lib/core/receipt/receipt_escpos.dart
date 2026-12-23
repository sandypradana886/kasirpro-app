import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../print/thermal_printer.dart';
import 'receipt_doc.dart';

/// Gambar hitam-putih siap cetak (1 bit per titik, 1 = hitam).
class MonoImage {
  const MonoImage(this.widthBytes, this.height, this.bits);
  final int widthBytes;
  final int height;
  final Uint8List bits;

  /// RGBA → hitam-putih dengan dithering, latar transparan dianggap putih.
  factory MonoImage.fromRgba(Uint8List rgba, int width, int height) {
    final gray = Float64List(width * height);
    for (var i = 0; i < gray.length; i++) {
      final a = rgba[i * 4 + 3] / 255;
      final lum = 0.299 * rgba[i * 4] + 0.587 * rgba[i * 4 + 1] + 0.114 * rgba[i * 4 + 2];
      // Kontras dinaikkan: warna logo yang gelap jadi hitam pekat, bukan bintik.
      gray[i] = ((lum * a + 255 * (1 - a) - 128) * 1.9 + 128).clamp(0, 255);
    }
    final wb = (width + 7) ~/ 8;
    final bits = Uint8List(wb * height);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final i = y * width + x;
        final black = gray[i] < 128;
        if (black) bits[y * wb + (x >> 3)] |= 0x80 >> (x & 7);
        final err = gray[i] - (black ? 0 : 255);
        if (x + 1 < width) gray[i + 1] += err * 7 / 16;
        if (y + 1 < height) {
          if (x > 0) gray[i + width - 1] += err * 3 / 16;
          gray[i + width] += err * 5 / 16;
          if (x + 1 < width) gray[i + width + 1] += err / 16;
        }
      }
    }
    return MonoImage(wb, height, bits);
  }

  /// Membaca logo dan mengecilkannya agar pas di kertas.
  static Future<MonoImage?> logo(Uint8List? png, {required bool width58}) async {
    if (png == null) return null;
    try {
      final maxW = width58 ? 240 : 360, maxH = width58 ? 130 : 180;
      final buffer = await ui.ImmutableBuffer.fromUint8List(png);
      final desc = await ui.ImageDescriptor.encoded(buffer);
      final scale = [maxW / desc.width, maxH / desc.height].reduce((a, b) => a < b ? a : b);
      final codec = await desc.instantiateCodec(
        targetWidth: (desc.width * scale).round().clamp(1, maxW),
        targetHeight: (desc.height * scale).round().clamp(1, maxH),
      );
      final image = (await codec.getNextFrame()).image;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
      final mono = MonoImage.fromRgba(data!.buffer.asUint8List(), image.width, image.height);
      image.dispose();
      return mono;
    } catch (_) {
      return null; // logo rusak tidak boleh menggagalkan cetak struk
    }
  }
}

/// Menyusun struk thermal: nama toko & total dicetak besar, logo di atas.
/// Hanya memakai perintah ESC/POS dasar agar jalan di printer murah.
abstract final class ReceiptEscPos {
  static const _left = [0x1B, 0x61, 0x00], _center = [0x1B, 0x61, 0x01];
  static const _boldOn = [0x1B, 0x45, 0x01], _boldOff = [0x1B, 0x45, 0x00];

  /// GS ! n — 0x00 normal, 0x01 tinggi 2×, 0x11 tinggi & lebar 2×.
  static List<int> _size(int n) => [0x1D, 0x21, n];

  static List<int> build(ReceiptDoc d, {required int columns, MonoImage? logo}) {
    final t = TextColumns(columns);
    final out = <int>[...EscPos.start];
    void cmd(List<int> c) => out.addAll(c);
    void ln([String s = '']) => out
      ..addAll(latin1.encode(EscPos.ascii(s)))
      ..add(0x0A);
    void all(Iterable<String> lines) => lines.forEach(ln);
    void rule([String ch = '-']) => ln(ch * columns);
    void bold(void Function() f) {
      cmd(_boldOn);
      f();
      cmd(_boldOff);
    }

    void big(int size, void Function() f) {
      cmd(_size(size));
      bold(f);
      cmd(_size(0));
    }

    // Kepala
    cmd(_center);
    if (logo != null) {
      cmd([0x1D, 0x76, 0x30, 0x00, logo.widthBytes & 0xFF, logo.widthBytes >> 8, logo.height & 0xFF, logo.height >> 8]);
      cmd(logo.bits);
      ln();
    }
    final name = d.storeName.toUpperCase();
    final half = TextColumns(columns ~/ 2);
    final wide = half.wrap(name);
    // Dua kali lebar hanya bila tetap rapi (maks. 2 baris tanpa kata terpotong).
    final fits = wide.length <= 2 && name.split(RegExp(r'\s+')).every((w) => w.length <= half.width);
    big(fits ? 0x11 : 0x01, () => all(fits ? wide : t.wrap(name)));
    if (d.address.isNotEmpty) all(t.wrap(d.address));
    if (d.contact.isNotEmpty) all(t.wrap(d.contact));
    if (d.stamp != null && d.stampTone != StampTone.good) {
      ln();
      big(0x01, () => ln('*** ${d.stamp} ***'));
    }

    // Identitas transaksi
    cmd(_left);
    rule('=');
    all(t.row(d.title, d.number));
    all(t.row('Tanggal', d.date));
    for (final (k, v) in d.meta) {
      all(t.row(k, v));
    }
    rule('=');

    // Item
    for (final i in d.items) {
      bold(() => all(t.wrap(i.name)));
      all(t.row('  ${i.detail}', i.amount));
      if (i.discount != null) all(t.row('  Diskon', i.discount!));
      for (final n in i.notes) {
        all(t.wrap(n, indent: 2));
      }
    }
    rule();

    // Jumlah
    for (final (k, v) in d.sums) {
      all(t.row(k, v));
    }
    big(0x01, () => all(t.row('TOTAL', d.total)));
    for (final (k, v) in d.payments) {
      all(t.row(k, v));
    }
    if (d.highlight case (final k, final v)) bold(() => all(t.row(k, v)));
    if (d.paidOnPaper && d.stamp != null && d.stampTone == StampTone.good) bold(() => all(t.row('Status', d.stamp!)));
    rule();

    // Kaki
    if (d.extras.isNotEmpty) {
      for (final e in d.extras) {
        all(t.wrap(e));
      }
      rule();
    }
    cmd(_center);
    if (d.savings != null) bold(() => all(t.wrap('Anda hemat ${d.savings}')));
    if (d.footer.isNotEmpty) all(t.wrap(d.footer));
    cmd(_left);
    cmd(EscPos.end);
    return out;
  }
}
