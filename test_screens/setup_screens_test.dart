// ignore_for_file: invalid_use_of_visible_for_testing_member
// Screenshot langkah-langkah wizard onboarding.
// Jalankan:  flutter test test_screens/setup_screens_test.dart --update-goldens
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kasirpro/core/business/business.dart';
import 'package:kasirpro/core/theme/app_theme.dart';
import 'package:kasirpro/features/onboarding/setup_wizard.dart';

Future<void> _loadFont(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await loader.load();
}

void main() {
  setUpAll(() async {
    await _loadFont('Poppins', [
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) 'assets/fonts/Poppins-$w.ttf',
    ]);
    final flutterRoot = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
    await _loadFont('MaterialIcons', ['$flutterRoot/bin/cache/artifacts/material_fonts/materialicons-regular.otf']);
  });

  testWidgets('wizard salon', (tester) async {
    Biz.current = Businesses.salon;
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: SetupWizard(onDone: (_) async {}),
    ));
    await tester.pumpAndSettle();
    Future<void> shot(String name) =>
        expectLater(find.byType(MaterialApp), matchesGoldenFile('out/setup_$name.png'));

    await shot('1_profil');
    await tester.enterText(find.byType(TextField).first, 'Salon Ayu');
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mulai dari kosong'));
    await tester.pumpAndSettle();
    await shot('2_mulai');
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Nama stylist'), 'Dewi');
    await tester.tap(find.byTooltip('Tambah'));
    await tester.pumpAndSettle();
    await shot('3_pengaturan');
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    await shot('4_siap');
  });
}
