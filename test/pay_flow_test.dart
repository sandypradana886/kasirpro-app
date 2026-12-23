import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:kasirpro/app/app.dart';
import 'package:kasirpro/app/providers.dart';
import 'package:kasirpro/app/router.dart';
import 'package:kasirpro/core/business/business.dart';
import 'package:kasirpro/core/receipt/receipt_card.dart';
import 'package:kasirpro/data/db/app_database.dart';
import 'package:kasirpro/data/db/demo_seeder.dart';
import 'package:kasirpro/data/models/product.dart';
import 'package:kasirpro/features/pos/cart_controller.dart';
import 'package:kasirpro/features/pos/payment_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Tambah --update-goldens untuk menyimpan tangkapan layar ke test_screens/out.
void main() {
  Future<void> font(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await loader.load();
  }

  testWidgets('uang pas: satu ketukan menyimpan transaksi dan menampilkan struk', (tester) async {
    Biz.current = Businesses.warung;
    addTearDown(() => Biz.current = Businesses.warung);
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    late AppDatabase db;
    late SharedPreferences prefs;
    await tester.runAsync(() async {
      await initializeDateFormatting('id_ID');
      Intl.defaultLocale = 'id_ID';
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      await font('Poppins', [
        for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) 'assets/fonts/Poppins-$w.ttf',
      ]);
      final root = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
      final icons = '$root/bin/cache/artifacts/material_fonts/materialicons-regular.otf';
      if (File(icons).existsSync()) await font('MaterialIcons', [icons]);
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      db = await AppDatabase.open(path: inMemoryDatabasePath);
      await DemoSeeder(db.db, prefs).seedIfFirstRun();
    });
    final container = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(db),
      prefsProvider.overrideWithValue(prefs),
    ]);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const KasirProApp()));

    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    Future<void> shot(String name) async {
      if (autoUpdateGoldenFiles) {
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('../test_screens/out/$name.png'));
      }
    }

    appRouter.go(Routes.pos);
    await settle();
    final products = await tester.runAsync(
        () => container.read(productRepositoryProvider).list(const ProductQuery(), defaultMinStock: 5));
    for (final p in products!.where((p) => p.stock > 3).take(3)) {
      container.read(cartProvider.notifier).add(p);
    }
    final total = container.read(cartProvider).total;
    final before = (await tester.runAsync(() => db.db.query('sales')))!.length;

    showPaymentSheet(rootNavigatorKey.currentContext!);
    await settle();
    await shot('alur_bayar');
    await tester.tap(find.text('Uang pas, langsung selesai'));
    await settle();

    final sales = (await tester.runAsync(() => db.db.query('sales', orderBy: 'id DESC')))!;
    expect(sales.length, before + 1);
    expect(sales.first['total'], total);
    expect(sales.first['paid_amount'], total);
    expect(sales.first['change_amount'], 0);
    expect(container.read(cartProvider).isEmpty, isTrue);
    expect(find.text('Transaksi berhasil'), findsOneWidget);
    expect(find.byType(ReceiptCard), findsOneWidget);
    await shot('alur_selesai');
    await tester.drag(find.byType(ListView).last, const Offset(0, -900));
    await settle();
    expect(find.text('Kirim WhatsApp sebagai teks saja'), findsOneWidget);
    await shot('alur_struk');

    appRouter.push(Routes.settings);
    await settle();
    await tester.scrollUntilVisible(find.text('Lihat contoh struk'), 200,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Lihat contoh struk'));
    await settle();
    expect(find.text('Contoh produk A'), findsOneWidget);
    await shot('alur_contoh');

    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.runAsync(() => db.db.close());
  });
}
