// ignore_for_file: invalid_use_of_visible_for_testing_member
// Contoh struk (gambar WhatsApp & byte printer) untuk ditinjau mata.
// Jalankan: flutter test test_screens/receipt_shots_test.dart   → test_screens/out/struk_*
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:kasirpro/core/business/business.dart';
import 'package:kasirpro/core/receipt/receipt_card.dart';
import 'package:kasirpro/core/receipt/receipt_doc.dart';
import 'package:kasirpro/core/receipt/receipt_escpos.dart';
import 'package:kasirpro/data/db/app_database.dart';
import 'package:kasirpro/data/db/demo_seeder.dart';
import 'package:kasirpro/data/models/store_settings.dart';
import 'package:kasirpro/data/repositories/sale_repository.dart';
import 'package:kasirpro/domain/receipt.dart';
import 'package:kasirpro/laundry/data/models/order.dart' as l;
import 'package:kasirpro/laundry/data/models/service.dart';
import 'package:kasirpro/laundry/data/models/store_settings.dart' as l;
import 'package:kasirpro/laundry/domain/nota.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<String> _logo() async {
  final r = ui.PictureRecorder();
  final c = Canvas(r);
  c.drawCircle(const Offset(100, 100), 96, Paint()..color = const Color(0xFF7C2D12));
  c.drawCircle(const Offset(100, 100), 70, Paint()..color = Colors.white);
  c.drawRect(const Rect.fromLTWH(70, 75, 60, 55), Paint()..color = const Color(0xFF7C2D12));
  final png = await (await r.endRecording().toImage(200, 200)).toByteData(format: ui.ImageByteFormat.png);
  return base64Encode(png!.buffer.asUint8List());
}

void main() {
  testWidgets('contoh struk', (tester) async {
    await tester.runAsync(() async {
      await initializeDateFormatting('id_ID');
      Intl.defaultLocale = 'id_ID';
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      final font = FontLoader('Poppins');
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
        font.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Poppins-$w.ttf').readAsBytesSync())));
      }
      await font.load();
      Directory('test_screens/out').createSync(recursive: true);

      Future<void> save(String name, ReceiptDoc d, Color accent) async {
        File('test_screens/out/struk_$name.png').writeAsBytesSync(await renderReceiptPng(d, accent));
        File('test_screens/out/struk_$name.txt').writeAsStringSync(d.whatsApp());
        for (final w58 in [true, false]) {
          File('test_screens/out/struk_${name}_${w58 ? 58 : 80}.bin').writeAsBytesSync(ReceiptEscPos.build(d,
              columns: w58 ? 32 : 48, logo: await MonoImage.logo(d.logo, width58: w58)));
        }
      }

      final logo = await _logo();
      for (final b in [Businesses.kafe, Businesses.bengkel]) {
        Biz.current = b;
        SharedPreferences.setMockInitialValues({});
        final db = await AppDatabase.open(path: inMemoryDatabasePath);
        await DemoSeeder(db.db, await SharedPreferences.getInstance()).seedIfFirstRun();
        final id = (await db.db.rawQuery(
            'SELECT sale_id FROM sale_items GROUP BY sale_id ORDER BY SUM(discount_amount) DESC, COUNT(*) DESC LIMIT 1'))
            .first['sale_id'] as int;
        final sale = (await SaleRepository(db.db).get(id))!;
        final store = StoreSettings(
          storeName: b.defaultStoreName,
          address: 'Jl. Melati Raya No. 25, Bandung',
          phone: '0812-3456-7890',
          receiptFooter: b.receiptFooter,
          logo: b == Businesses.kafe ? logo : '',
        );
        await save(b.type.name, ReceiptBuilder.doc(sale, store), b.brand.primary);
        await db.db.close();
      }

      Biz.current = Businesses.laundry;
      final at = DateTime(2026, 12, 23, 9, 15);
      await save(
        'laundry',
        NotaBuilder.doc(
          l.LaundryOrder(
            id: 1, number: 'LDR-261223-0004', customerName: 'Bu Ani Lestari', customerPhone: '081298765432',
            createdAt: at, dueAt: at.add(const Duration(days: 2)), status: l.OrderStatus.received,
            speed: l.OrderSpeed.regular, subtotal: 46000, total: 46000, paidAmount: 20000, pieceCount: 24,
            perfume: 'Lavender',
            items: const [
              l.OrderItem(serviceName: 'Cuci setrika', unit: ServiceUnit.kg, qty: 2.4, chargedQty: 3, unitPrice: 7000, lineTotal: 21000),
              l.OrderItem(serviceName: 'Bed cover besar', unit: ServiceUnit.pcs, qty: 1, chargedQty: 1, unitPrice: 25000, lineTotal: 25000, note: 'Noda di ujung kiri'),
            ],
          ),
          const l.StoreSettings(storeName: 'Laundry Bersih Wangi', address: 'Jl. Kenanga No. 8', phone: '081234567890'),
        ),
        Businesses.laundry.brand.primary,
      );
    });
  });
}
