// Kartu "Akun & sinkron" dalam tiap keadaan, untuk ditinjau mata.
// Jalankan: flutter test --update-goldens test_screens/account_shots_test.dart   → test_screens/out/akun.png
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kasirpro/core/sync/cloud_backup_card.dart';
import 'package:kasirpro/core/sync/cloud_sync.dart';
import 'package:kasirpro/core/theme/app_theme.dart';

void main() {
  testWidgets('kartu akun', (tester) async {
    await initializeDateFormatting('id_ID');
    await tester.runAsync(() async {
      final font = FontLoader('Poppins');
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        font.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Poppins-$w.ttf').readAsBytesSync())));
      }
      await font.load();
    });
    tester.view.physicalSize = const Size(1080, 3400);
    tester.view.devicePixelRatio = 2.8;
    Widget panel(SyncStatus s, {String? email = 'toko@contoh.id'}) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: AccountPanel(
              available: true, email: email, status: s, onSignIn: () {}, onSync: () {}, onSignOut: () {}),
        );
    final t = DateTime.now();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: Scaffold(
        body: ListView(padding: const EdgeInsets.all(16), children: [
          panel(const SyncStatus(SyncState.off), email: null),
          panel(SyncStatus(SyncState.idle, lastSync: t, others: const ['Samsung SM-A505F', 'Xiaomi Redmi Note 12'])),
          panel(SyncStatus(SyncState.idle, lastSync: t, pending: 3)),
          panel(const SyncStatus(SyncState.needsJoin)),
          panel(const SyncStatus(SyncState.error,
              message: 'Belum tersambung. Data aman di HP ini dan dikirim begitu ada internet.')),
        ]),
      ),
    ));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/akun.png'));
    expect(tester.takeException(), isNull);
  });
}
