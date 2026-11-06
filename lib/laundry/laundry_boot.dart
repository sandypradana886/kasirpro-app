import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:shared_preferences/shared_preferences.dart';

import '../app/business_switch.dart';
import '../core/sync/cloud_sync.dart';
import 'app/app.dart';
import 'app/providers.dart';
import 'data/db/app_database.dart';
import 'data/db/demo_seeder.dart';
import 'data/repositories/settings_repository.dart';
import 'features/splash/splash_screen.dart';

class _Ready {
  const _Ready(this.prefs, this.database);
  final SharedPreferences prefs;
  final AppDatabase database;
}

/// Pintu masuk modul Laundry di KasirPro: menampilkan splash Laundry,
/// menyiapkan database & data contoh Laundry, lalu memudar ke aplikasi.
class LaundryBoot extends StatefulWidget {
  const LaundryBoot({super.key});

  @override
  State<LaundryBoot> createState() => _LaundryBootState();
}

class _LaundryBootState extends State<LaundryBoot> {
  _Ready? _ready;
  Object? _error;
  bool _slow = false;

  @override
  void initState() {
    super.initState();
    _start();
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted && _ready == null) setState(() => _slow = true);
    });
  }

  Future<void> _start() async {
    try {
      final results = await Future.wait([_init(), Future<void>.delayed(const Duration(milliseconds: 1400))]);
      if (mounted) setState(() => _ready = results.first as _Ready);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<_Ready> _init() async {
    Intl.defaultLocale = 'id_ID';
    await initializeDateFormatting('id_ID');
    final prefs = await SharedPreferences.getInstance();
    final database = await AppDatabase.open();
    // Daftar layanan + data contoh hanya diisi sekali pada pemasangan pertama.
    await DemoSeeder(database.db, prefs).seedIfFirstRun(SettingsRepository(prefs).load());
    await CloudSync.instance.attach(database.db, SyncSpecs.laundry, prefs,
        onRestored: () => BusinessSwitch.reload.value++);
    return _Ready(prefs, database);
  }

  @override
  Widget build(BuildContext context) {
    final ready = _ready;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      child: ready == null
          ? MediaQuery.fromView(
              key: const ValueKey('splash'),
              view: View.of(context),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: _error == null
                    ? BrandSplash(slow: _slow)
                    : ColoredBox(
                        color: const Color(0xFF1D4ED8),
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Text(
                              'Aplikasi gagal dibuka.\nTutup lalu buka lagi.\n\n$_error',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white, fontSize: 15),
                            ),
                          ),
                        ),
                      ),
              ),
            )
          : ProviderScope(
              key: const ValueKey('app'),
              overrides: [
                databaseProvider.overrideWithValue(ready.database),
                prefsProvider.overrideWithValue(ready.prefs),
              ],
              child: const LaundryApp(),
            ),
    );
  }
}
