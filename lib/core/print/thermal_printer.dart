import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  static Future<void> printText(String Function(int columns) build, {PrinterConfig? using}) async {
    final c = using ?? await load();
    final mac = c.mac;
    if (mac == null) throw PrintException('Belum ada printer. Pilih printer di Lainnya → Printer struk.');
    final bytes = <int>[];
    for (var i = 0; i < c.copies.clamp(1, 3); i++) {
      bytes.addAll(EscPos.document(build(c.columns)));
    }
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
  static const _init = [0x1B, 0x40];
  static const _codepage = [0x1B, 0x74, 0x00]; // PC437
  static const _boldOn = [0x1B, 0x45, 0x01], _boldOff = [0x1B, 0x45, 0x00];
  static const _feed = [0x1B, 0x64, 0x04];
  static const _cut = [0x1D, 0x56, 0x42, 0x00];

  /// Baris pertama (nama toko) dan TOTAL dicetak tebal.
  static List<int> document(String text) {
    final out = <int>[..._init, ..._codepage];
    for (final raw in text.split('\n')) {
      final line = ascii(raw);
      final bold = _isEmphasis(line);
      if (bold) out.addAll(_boldOn);
      out
        ..addAll(latin1.encode(line))
        ..add(0x0A);
      if (bold) out.addAll(_boldOff);
    }
    out
      ..addAll(_feed)
      ..addAll(_cut);
    return out;
  }

  static bool _isEmphasis(String l) {
    final t = l.trim();
    return t.startsWith('TOTAL') || t.startsWith('SISA BAYAR') || t.startsWith('ESTIMASI') || t.startsWith('***');
  }

  /// Printer thermal tidak punya huruf Unicode: ganti ke padanan ASCII.
  static String ascii(String s) {
    const map = {
      '·': '-', '—': '-', '–': '-', '•': '*', '…': '...', '’': "'", '‘': "'", '“': '"', '”': '"',
      '×': 'x', '≈': '~', '→': '->', '✓': 'v', ' ': ' ',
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
