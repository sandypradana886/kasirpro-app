import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kasirpro/core/brand/brand.dart';
import 'package:kasirpro/core/brand/brand_mark.dart';
import 'package:kasirpro/core/brand/splash_screen.dart';
import 'package:kasirpro/core/theme/app_theme.dart';
import 'package:kasirpro/core/widgets/common.dart';

void main() {
  testWidgets('EmptyState menampilkan judul dan tombol aksi', (tester) async {
    var tapped = false;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: EmptyState(
          icon: Icons.inventory_2_outlined,
          title: 'Belum ada produk',
          message: 'Tambahkan produk dulu.',
          actionLabel: 'Tambah produk',
          onAction: () => tapped = true,
        ),
      ),
    ));
    expect(find.text('Belum ada produk'), findsOneWidget);
    await tester.tap(find.text('Tambah produk'));
    expect(tapped, isTrue);
  });

  testWidgets('Splash brand menampilkan nama varian', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: BrandSplash(brand: BrandConfig.cell)));
    await tester.pump(const Duration(milliseconds: 1200));
    expect(find.text('CELL'), findsOneWidget);
    expect(find.text('by Sandika Dev'), findsOneWidget);
  });

  testWidgets('Splash: diketuk kapan pun aman, ganti warna usaha tidak mengulang', (tester) async {
    Widget app(BrandConfig b) => MaterialApp(home: BrandSplash(brand: b));
    MarkStage stage() => tester.widget<BrandMark>(find.byType(BrandMark)).stage;
    await tester.pumpWidget(app(BrandConfig.master));
    await tester.tap(find.byType(BrandSplash)); // koin masih terbang: diabaikan
    await tester.pump(const Duration(milliseconds: 700));
    final paper = stage().paper;
    expect(paper, 1);
    await tester.pumpWidget(app(BrandConfig.laundry));
    expect(stage().paper, paper);
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('LAUNDRY'), findsOneWidget);
    expect(stage().coinLift, closeTo(0, 0.001));
    await tester.tap(find.byType(BrandSplash));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(stage().coinLift, greaterThan(5));
    await tester.pump(const Duration(milliseconds: 400));
    expect(stage().coinLift, closeTo(0, 0.001));
  });

  testWidgets('Splash: animasi HP dimatikan → logo langsung lengkap', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: MediaQuery(data: MediaQueryData(disableAnimations: true), child: BrandSplash(brand: BrandConfig.kafe)),
    ));
    final s = tester.widget<BrandMark>(find.byType(BrandMark)).stage;
    expect((s.paper, s.letter, s.coin), (1.0, 1.0, 1.0));
    await tester.pumpAndSettle(); // tidak ada animasi yang berputar terus
  });

  testWidgets('Splash: pesan gagal & Coba lagi muat di layar kecil', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var retried = false;
    await tester.pumpWidget(MaterialApp(
      home: BrandSplash(
        brand: BrandConfig.kafe,
        errorMessage: 'Data aplikasi gagal dibuka. Pastikan memori HP tidak penuh, lalu coba lagi.',
        onRetry: () => retried = true,
      ),
    ));
    await tester.pump(const Duration(milliseconds: 1400));
    await tester.tap(find.text('Coba lagi'));
    expect(retried, isTrue);
  });
}
