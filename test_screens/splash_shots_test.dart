// Tahap-tahap splash dalam satu gambar, untuk ditinjau mata.
// Jalankan: flutter test --update-goldens test_screens/splash_shots_test.dart   → test_screens/out/splash_*.png
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kasirpro/core/brand/brand.dart';
import 'package:kasirpro/core/brand/splash_screen.dart';

void main() {
  testWidgets('splash', (tester) async {
    await tester.runAsync(() async {
      final font = FontLoader('Poppins');
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
        font.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Poppins-$w.ttf').readAsBytesSync())));
      }
      await font.load();
    });
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: DefaultTextStyle(style: TextStyle(fontFamily: 'Poppins'), child: BrandSplash(brand: BrandConfig.kafe)),
    ));
    var at = 0;
    for (final ms in [0, 300, 500, 750, 950, 1400]) {
      await tester.pump(Duration(milliseconds: ms - at));
      at = ms;
      await expectLater(find.byType(BrandSplash), matchesGoldenFile('out/splash_$ms.png'));
    }
    await tester.tap(find.byType(BrandSplash));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 240));
    await expectLater(find.byType(BrandSplash), matchesGoldenFile('out/splash_tap.png'));
  });
}
