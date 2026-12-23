import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../receipt/receipt_doc.dart';
import '../receipt/receipt_escpos.dart';

class PrinterConfig {
  const PrinterConfig({this.mac, this.name, this.width58 = true, this.autoPrint = false, this.copies = 1});
  final String? mac;
  final String? name;
  final bool width58;
  final bool autoPrint;
  final int copies;

  bool get ready => mac != null;

  /// Jumlah karakter per baris untuk font standar.
  int get columns => width58 ? 32 : 48;

  PrinterConfig copyWith({String? mac, String? name, bool? width58, bool? autoPrint, int? copies}) => PrinterConfig(
        mac: mac ?? this.mac,
        name: name ?? this.name,
        width58: width58 ?? this.width58,
        autoPrint: autoPrint ?? this.autoPrint,
        copies: copies ?? this.copies,
      );
}

class PrintException implements Exception {
  PrintException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Cetak struk langsung ke printer thermal Bluetooth (ESC/POS, 58/80 mm).
/// Printer harus dipasangkan (pair) dulu di Pengaturan Bluetooth HP.
abstract final class ThermalPrinter {
  static const _kMac = 'printer_mac', _kName = 'printer_name', _kWidth = 'printer_58', _kAuto = 'printer_auto';
  static const _kCopies = 'printer_copies';

  static final config = ValueNotifier<PrinterConfig>(const PrinterConfig());
  static bool _loaded = false;

  static Future<PrinterConfig> load() async {
    if (_loaded) return config.value;
    final p = await SharedPreferences.getInstance();
    config.value = PrinterConfig(
      mac: p.getString(_kMac),
      name: p.getString(_kName),
      width58: p.getBool(_kWidth) ?? true,
      autoPrint: p.getBool(_kAuto) ?? false,
      copies: p.getInt(_kCopies) ?? 1,
    );
    _loaded = true;
    return config.value;
  }

  static Future<void> save(PrinterConfig c) async {
    final p = await SharedPreferences.getInstance();
    if (c.mac == null) {
      await p.remove(_kMac);
      await p.remove(_kName);
    } else {
      await p.setString(_kMac, c.mac!);
      await p.setString(_kName, c.name ?? c.mac!);
    }
    await p.setBool(_kWidth, c.width58);
    await p.setBool(_kAuto, c.autoPrint);
    await p.setInt(_kCopies, c.copies);
    config.value = c;
    _loaded = true;
  }

  /// Izin Bluetooth (Android 12+) & Bluetooth menyala.
  static Future<void> _ensureBluetooth() async {
    if (!await PrintBluetoothThermal.isPermissionBluetoothGranted) {
      throw PrintException('Izin "Perangkat di sekitar" diperlukan untuk mencetak lewat Bluetooth.');
    }
    if (!await PrintBluetoothThermal.bluetoothEnabled) {
      throw PrintException('Bluetooth HP mati. Nyalakan Bluetooth lalu coba lagi.');
    }
  }

  static Future<List<BluetoothInfo>> paired() async {
    await _ensureBluetooth();
    return PrintBluetoothThermal.pairedBluetooths;
  }

  static Future<void> _connect(String mac) async {
    if (await PrintBluetoothThermal.connectionStatus) return;
    final ok = await PrintBluetoothThermal.connect(macPrinterAddress: mac);
    if (!ok) {
      throw PrintException('Printer tidak tersambung. Pastikan printer menyala, kertas terpasang, dan dekat dengan HP.');
    }
  }

  static Future<void> _send(List<int> bytes, String mac) async {
    await _ensureBluetooth();
    await _connect(mac);
    var ok = await PrintBluetoothThermal.writeBytes(bytes);
    if (!ok) {
      // Sambungan lama sering putus diam-diam (printer dimatikan): sambung ulang sekali.
      await PrintBluetoothThermal.disconnect;
      await _connect(mac);
      ok = await PrintBluetoothThermal.writeBytes(bytes);
    }
    if (!ok) throw PrintException('Gagal mengirim ke printer. Coba matikan & nyalakan printer.');
  }

  /// Mencetak teks struk. [build] menerima lebar kolom printer.
  static Future<void> printText(String Function(int columns) build, {PrinterConfig? using}) =>
      printBytes((c) async => EscPos.document(build(c.columns)), using: using);

  /// Mencetak struk/nota bergaya beserta logonya.
  static Future<void> printReceipt(ReceiptDoc doc, {PrinterConfig? using}) => printBytes(
        (c) async => ReceiptEscPos.build(doc,
            columns: c.columns, logo: await MonoImage.logo(doc.logo, width58: c.width58)),
        using: using,
      );

  static Future<void> printBytes(Future<List<int>> Function(PrinterConfig c) build, {PrinterConfig? using}) async {
    final c = using ?? await load();
    final mac = c.mac;
    if (mac == null) throw PrintException('Belum ada printer. Pilih printer di Lainnya → Printer struk.');
    final one = await build(c);
    final bytes = [for (var i = 0; i < c.copies.clamp(1, 3); i++) ...one];
    await _send(bytes, mac);
  }

  static Future<void> testPage(PrinterConfig c) => printText(
        (w) => [
          'KasirPro'.padLeft((w + 8) ~/ 2),
          'Tes printer berhasil'.padLeft((w + 20) ~/ 2),
          '-' * w,
          'Lebar kertas: ${c.width58 ? '58' : '80'} mm ($w kolom)',
          '1234567890' * (w ~/ 10),
          '-' * w,
        ].join('\n'),
        using: c,
      );
}

/// Perintah ESC/POS dasar yang didukung hampir semua printer thermal murah.
abstract final class EscPos {
  /// Reset, lalu huruf PC437.
  static const start = [0x1B, 0x40, 0x1B, 0x74, 0x00];
  static const _boldOn = [0x1B, 0x45, 0x01], _boldOff = [0x1B, 0x45, 0x00];
  static const _tallOn = [0x1D, 0x21, 0x01], _tallOff = [0x1D, 0x21, 0x00];

  /// Dorong kertas, lalu potong (bila printer punya pemotong).
  static const end = [0x1B, 0x64, 0x04, 0x1D, 0x56, 0x42, 0x00];

  /// Tiket dapur, SPK, dan tes cetak. Judul (baris pertama), estimasi, dan
  /// menu di tiket dapur dicetak tinggi supaya terbaca dari jauh.
  static List<int> document(String text) {
    final out = <int>[...start];
    for (final (i, raw) in text.split('\n').indexed) {
      final line = ascii(raw);
      final bold = i == 0 || _isEmphasis(line);
      if (bold) out.addAll([..._tallOn, ..._boldOn]);
      out
        ..addAll(latin1.encode(line))
        ..add(0x0A);
      if (bold) out.addAll([..._boldOff, ..._tallOff]);
    }
    return out..addAll(end);
  }

  /// Baris menu tiket dapur, mis. "2x ES KOPI SUSU".
  static final _qtyLine = RegExp(r'^\d+([.,]\d+)?x ');

  static bool _isEmphasis(String l) {
    final t = l.trim();
    return t.startsWith('TOTAL') || t.startsWith('SISA BAYAR') || t.startsWith('ESTIMASI') || t.startsWith('***') || _qtyLine.hasMatch(l);
  }

  /// Printer thermal tidak punya huruf Unicode: ganti ke padanan ASCII.
  static String ascii(String s) {
    const map = {
      '·': '-', '—': '-', '–': '-', '•': '*', '…': '...', '’': "'", '‘': "'", '“': '"', '”': '"',
      '×': 'x', '²': '2', '≈': '~', '→': '->', '✓': 'v', ' ': ' ',
    };
    final b = StringBuffer();
    for (final r in s.runes) {
      final ch = String.fromCharCode(r);
      final m = map[ch];
      if (m != null) {
        b.write(m);
      } else if (r < 0x7F) {
        b.write(ch);
      } else {
        b.write('?');
      }
    }
    return b.toString();
  }
}
