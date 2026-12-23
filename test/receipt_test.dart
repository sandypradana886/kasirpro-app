import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasirpro/core/business/business.dart';
import 'package:kasirpro/core/receipt/receipt_card.dart';
import 'package:kasirpro/core/receipt/receipt_doc.dart';
import 'package:kasirpro/core/receipt/receipt_escpos.dart';
import 'package:kasirpro/data/models/sale.dart';
import 'package:kasirpro/data/models/store_settings.dart';
import 'package:kasirpro/domain/receipt.dart';

ReceiptDoc _doc({String name = 'Warung Berkah', String logo = ''}) => ReceiptBuilder.doc(
    ReceiptBuilder.sample(at: DateTime(2026, 12, 23, 10)),
    StoreSettings(storeName: name, address: 'Jl. Melati No. 5, Bandung', phone: '0812', logo: logo));

/// Membaca lagi byte ESC/POS: baris teks beserta ukuran huruf saat itu.
List<(String, int)> _lines(List<int> b) {
  final out = <(String, int)>[];
  var size = 0;
  final line = StringBuffer();
  for (var i = 0; i < b.length; i++) {
    if (b[i] == 0x1B) {
      i += b[i + 1] == 0x40 ? 1 : 2;
    } else if (b[i] == 0x1D && b[i + 1] == 0x21) {
      size = b[i + 2];
      i += 2;
    } else if (b[i] == 0x1D && b[i + 1] == 0x76) {
      i += 7 + (b[i + 4] | b[i + 5] << 8) * (b[i + 6] | b[i + 7] << 8);
    } else if (b[i] == 0x1D) {
      i += 3;
    } else if (b[i] == 0x0A) {
      out.add((line.toString(), size));
      line.clear();
    } else {
      line.writeCharCode(b[i]);
    }
  }
  return out;
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));
  setUp(() => Biz.current = Businesses.warung);

  test('cetak: tidak ada baris melebihi kertas, nama toko & total besar', () {
    for (final columns in [32, 48]) {
      for (final name in ['Warung Berkah', 'Toko Kelontong Sumber Rejeki Makmur Abadi', 'X' * 60]) {
        final lines = _lines(ReceiptEscPos.build(_doc(name: name), columns: columns));
        for (final (text, size) in lines) {
          final width = text.length * (size == 0x11 ? 2 : 1);
          expect(width, lessThanOrEqualTo(columns), reason: '"$text"');
        }
      }
      final lines = _lines(ReceiptEscPos.build(_doc(), columns: columns));
      expect(lines.first, ('WARUNG BERKAH', 0x11));
      final total = lines.singleWhere((l) => l.$1.startsWith('TOTAL'));
      expect(total.$1, endsWith('Rp50.000'));
      expect(total.$2, 0x01);
    }
  });

  test('item di struk mengikuti urutan input', () {
    final sale = ReceiptBuilder.sample();
    final names = sale.items.map((i) => i.productName).toList();
    final doc = _doc();
    final printed = _lines(ReceiptEscPos.build(doc, columns: 32)).map((l) => l.$1).toList();
    for (final text in [doc.plain(32), doc.whatsApp(), printed.join('\n')]) {
      expect(text.indexOf(names[0]), greaterThan(-1));
      expect(text.indexOf(names[1]), greaterThan(text.indexOf(names[0])));
    }
  });

  test('teks WhatsApp: tanpa blok kode, format tidak rusak oleh nama toko', () {
    final text = _doc(name: 'Toko *Jaya*').whatsApp();
    expect(text, contains('*Toko Jaya*'));
    expect(text, contains('*TOTAL: Rp50.000*'));
    expect(text, contains('*Kembali: 50.000*'));
    expect(text, contains('Anda hemat Rp5.000'));
    expect(text, isNot(contains('```')));
  });

  test('struk batal ditandai jelas', () {
    final s = ReceiptBuilder.sample();
    final voided = Sale(
        id: 1, number: s.number, createdAt: s.createdAt, itemsSubtotal: s.itemsSubtotal, discountAmount: 0,
        total: s.total, costTotal: 0, paymentMethod: s.paymentMethod, paidAmount: s.paidAmount,
        changeAmount: s.changeAmount, status: SaleStatus.voided, itemQty: 3, items: s.items);
    final doc = ReceiptBuilder.doc(voided, const StoreSettings());
    expect(doc.plain(32), contains('*** DIBATALKAN ***'));
    expect(_lines(ReceiptEscPos.build(doc, columns: 32)).map((l) => l.$1), contains('*** DIBATALKAN ***'));
  });

  test('logo: hitam tercetak, transparan & putih tidak', () {
    final rgba = Uint8List.fromList([0, 0, 0, 255, 255, 255, 255, 255, 0, 0, 0, 0, 0, 0, 0, 255]);
    final m = MonoImage.fromRgba(rgba, 4, 1);
    expect((m.widthBytes, m.height), (1, 1));
    expect(m.bits.single, 0x90);
  });

  test('logo tersimpan di pengaturan dan data lama tanpa logo tetap terbaca', () {
    final logo = base64Encode([1, 2, 3]);
    final json = StoreSettings(logo: logo).toJson();
    expect(StoreSettings.fromJson(json).logo, logo);
    expect(StoreSettings.fromJson(json..remove('logo')).logo, '');
  });

  testWidgets('gambar struk jadi PNG, juga untuk struk sangat panjang & logo rusak', (tester) async {
    await tester.runAsync(() async {
      final long = ReceiptDoc(
        storeName: 'Toko',
        logo: Uint8List.fromList([1, 2, 3]),
        number: 'TRX-1',
        date: 'hari ini',
        items: [for (var i = 0; i < 150; i++) ReceiptItem(name: 'Barang $i', detail: '1 pcs x 1.000', amount: '1.000')],
        sums: const [('Subtotal', '150.000')],
        total: 'Rp150.000',
      );
      for (final d in [_doc(), long]) {
        final png = await renderReceiptPng(d, Colors.green);
        expect(png.sublist(1, 4), 'PNG'.codeUnits);
        final h = ByteData.sublistView(png).getUint32(20);
        expect(h, lessThanOrEqualTo(8001));
        expect(h, greaterThan(400));
      }
    });
  });
}
