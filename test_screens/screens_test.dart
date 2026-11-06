// ignore_for_file: invalid_use_of_visible_for_testing_member, use_build_context_synchronously
// Mengambil "screenshot" layar utama KasirPro dengan data contoh, tanpa HP.
// Jalankan:  flutter test test_screens --update-goldens
// Hasil:     test_screens/out/<usaha>_<layar>.png
//
// Bukan tes regresi (tidak ikut `flutter test` biasa) — alat bantu review UI.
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
import 'package:kasirpro/data/db/app_database.dart';
import 'package:kasirpro/data/db/demo_seeder.dart';
import 'package:kasirpro/data/models/product.dart';
import 'package:kasirpro/features/pos/cart_controller.dart';
import 'package:kasirpro/features/pos/cart_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _loadFont(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await loader.load();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    Intl.defaultLocale = 'id_ID';
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await _loadFont('Poppins', [
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) 'assets/fonts/Poppins-$w.ttf',
    ]);
    final flutterRoot = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
    final icons = '$flutterRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf';
    await _loadFont('MaterialIcons', [icons]);
  });

  final screens = <String, String>{
    'beranda': Routes.home,
    'kasir': Routes.pos,
    'item': Routes.products,
    'laporan': Routes.reports,
    'lainnya': Routes.more,
  };

  for (final b in [Businesses.kafe, Businesses.cell]) {
    testWidgets('layar ${b.title}', (tester) async {
      Biz.current = b;
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);

      late AppDatabase db;
      late SharedPreferences prefs;
      await tester.runAsync(() async {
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
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
          await tester.pump(const Duration(milliseconds: 300));
        }
      }

      for (final e in screens.entries) {
        appRouter.go(e.value);
        await settle();
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/${b.type.name}_${e.key}.png'));
      }

      // Kasir dengan isi keranjang + lembar keranjang terbuka.
      appRouter.go(Routes.pos);
      await settle();
      final products = await tester.runAsync(() => container.read(productRepositoryProvider).list(
            const ProductQuery(),
            defaultMinStock: 5,
          ));
      for (final p in products!.take(3)) {
        container.read(cartProvider.notifier).add(p);
      }
      await settle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/${b.type.name}_kasir_isi.png'));
      final ctx = rootNavigatorKey.currentContext!;
      showCartSheet(ctx);
      await settle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/${b.type.name}_keranjang.png'));
      Navigator.of(ctx).pop();
      container.read(cartProvider.notifier).clear();
      await settle();

      await tester.runAsync(() => db.db.close());
      container.dispose();
    });
  }
}
