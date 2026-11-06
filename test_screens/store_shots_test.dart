// ignore_for_file: invalid_use_of_visible_for_testing_member, use_build_context_synchronously
// Layar mentah untuk screenshot Play Store (disusun oleh store/make_screenshots.py).
// Jalankan:  flutter test test_screens/store_shots_test.dart --update-goldens
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:kasirpro/app/app.dart';
import 'package:kasirpro/app/providers.dart';
import 'package:kasirpro/app/router.dart';
import 'package:kasirpro/core/brand/brand.dart';
import 'package:kasirpro/core/business/business.dart';
import 'package:kasirpro/core/theme/app_theme.dart';
import 'package:kasirpro/data/db/app_database.dart';
import 'package:kasirpro/data/db/demo_seeder.dart';
import 'package:kasirpro/data/models/order.dart';
import 'package:kasirpro/data/models/product.dart';
import 'package:kasirpro/features/onboarding/business_picker_screen.dart';
import 'package:kasirpro/features/onboarding/setup_wizard.dart';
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

const _size = Size(1080, 2340);

void _phone(WidgetTester tester) {
  tester.view.physicalSize = _size;
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
}

Widget _standalone(ThemeData theme, Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    );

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
    await _loadFont('MaterialIcons', ['$flutterRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf']);
    await _loadFont('Noto Color Emoji', ['C:/Windows/Fonts/seguiemj.ttf']);
    await _loadFont('Noto Sans Symbols', ['C:/Windows/Fonts/seguisym.ttf']);
  });

  Future<void> shot(WidgetTester t, String name) =>
      expectLater(find.byType(MaterialApp).first, matchesGoldenFile('store/$name.png'));

  testWidgets('pilih usaha & wizard', (tester) async {
    _phone(tester);
    Biz.current = Businesses.kafe;
    await tester.pumpWidget(_standalone(AppTheme.forBrand(BrandConfig.master), const BusinessPickerScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kafe & Resto'));
    await tester.pumpAndSettle();
    await shot(tester, '01_pilih_usaha');

    Biz.current = Businesses.salon;
    await tester.pumpWidget(_standalone(AppTheme.light, SetupWizard(key: UniqueKey(), onDone: (_) async {})));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Salon Ayu');
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    await shot(tester, '07_onboarding');
  });

  Future<(ProviderContainer, AppDatabase)> app(WidgetTester tester, BusinessProfile b, String store) async {
    _phone(tester);
    Biz.current = b;
    late AppDatabase db;
    late SharedPreferences prefs;
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      db = await AppDatabase.open(path: inMemoryDatabasePath);
      await DemoSeeder(db.db, prefs).seedIfFirstRun();
      await prefs.setBool(DemoSeeder.demoActiveKey, false); // tanpa label "data contoh"
    });
    final container = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(db),
      prefsProvider.overrideWithValue(prefs),
    ]);
    await tester.runAsync(() async {
      final s = container.read(settingsProvider);
      await container.read(settingsProvider.notifier).save(s.copyWith(storeName: store));
    });
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const KasirProApp()));
    return (container, db);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 120)));
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<List<Product>> products(WidgetTester tester, ProviderContainer c) async =>
      (await tester.runAsync(() => c.read(productRepositoryProvider).list(const ProductQuery(), defaultMinStock: 5)))!;

  testWidgets('kafe', (tester) async {
    final (c, db) = await app(tester, Businesses.kafe, 'Kafe Senja');
    appRouter.go(Routes.home);
    await settle(tester);
    await shot(tester, '02_beranda');

    appRouter.go(Routes.pos);
    await settle(tester);
    final list = await products(tester, c);
    Product byName(String n) => list.firstWhere((p) => p.name == n);
    final cart = c.read(cartProvider.notifier);
    cart.add(byName('Es Kopi Susu Gula Aren'));
    cart.add(byName('Es Kopi Susu Gula Aren'));
    cart.add(byName('Rice Bowl Ayam Sambal Matah'));
    cart.add(byName('Kentang Goreng'));
    cart.setNote(byName('Es Kopi Susu Gula Aren').id!, 'Less sugar');
    cart.setNote(byName('Rice Bowl Ayam Sambal Matah').id!, 'Pedas');
    cart.setInfo(const OrderInfo(tableLabel: '5', customerName: 'Rina'));
    await settle(tester);
    await shot(tester, '03_kasir');

    showCartSheet(rootNavigatorKey.currentContext!);
    await settle(tester);
    await shot(tester, '04_pesanan');
    Navigator.of(rootNavigatorKey.currentContext!).pop();
    cart.clear();
    await settle(tester);

    appRouter.go(Routes.reports);
    await settle(tester);
    await shot(tester, '05_laporan');
    await tester.runAsync(() => db.db.close());
    c.dispose();
  });

  testWidgets('bengkel', (tester) async {
    final (c, db) = await app(tester, Businesses.bengkel, 'Bengkel Maju Motor');
    appRouter.go(Routes.pos);
    await settle(tester);
    final list = await products(tester, c);
    Product byName(String n) => list.firstWhere((p) => p.name == n);
    final staff = (await tester.runAsync(() => c.read(staffRepositoryProvider).list()))!;
    final cart = c.read(cartProvider.notifier);
    cart.setInfo(
      OrderInfo(
        plateNumber: 'B 4521 KLM',
        vehicleName: 'Yamaha NMAX',
        odometer: 23450,
        complaint: 'Rem belakang bunyi',
        customerName: 'Hendra',
        staffId: staff.first.id,
        staffName: staff.first.name,
      ),
      staff: staff.first,
    );
    cart.add(byName('Servis Ringan'));
    cart.add(byName('Jasa Ganti Kampas Rem'));
    cart.add(byName('Kampas Rem Belakang'));
    cart.add(byName('Oli Mesin 0,8 L'));
    await settle(tester);
    showCartSheet(rootNavigatorKey.currentContext!);
    await settle(tester);
    await shot(tester, '06_bengkel');
    Navigator.of(rootNavigatorKey.currentContext!).pop();
    cart.clear();
    await settle(tester);
    await tester.runAsync(() => db.db.close());
    c.dispose();
  });

  testWidgets('konter', (tester) async {
    final (c, db) = await app(tester, Businesses.cell, 'Cell Jaya');
    appRouter.go(Routes.home);
    await settle(tester);
    await shot(tester, '08_konter');
    await tester.runAsync(() => db.db.close());
    c.dispose();
  });
}
