import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kasirpro/core/brand/brand.dart';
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
}
