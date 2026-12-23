import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/ads/ad_rules.dart';
import '../core/ads/ads.dart';
import '../core/brand/brand.dart';
import '../core/brand/splash_screen.dart';
import '../core/business/business.dart';
import '../core/sync/cloud_sync.dart';
import '../core/theme/app_theme.dart';
import '../data/db/app_database.dart';
import '../data/db/demo_seeder.dart';
import '../features/onboarding/business_picker_screen.dart';
import '../features/onboarding/setup.dart';
import '../features/onboarding/setup_wizard.dart';
import '../laundry/laundry_boot.dart';
import 'app.dart';
import 'business_switch.dart';
import 'providers.dart';

enum _Phase { loading, pick, setup, laundry, ready }

/// Pintu masuk KasirPro:
/// 1. splash selama inisialisasi,
/// 2. layar pilih jenis usaha (sekali, saat pertama dibuka),
/// 3. wizard penyiapan usaha (sekali per jenis usaha),
/// 4. modul Laundry, atau aplikasi kasir dengan database jenis usaha itu.
/// Mengganti jenis usaha ([BusinessSwitch.reload]) mengulang dari langkah 1.
class BootApp extends StatefulWidget {
  const BootApp({super.key});

  @override
  State<BootApp> createState() => _BootAppState();
}

class _BootAppState extends State<BootApp> {
  static const _minSplash = Duration(milliseconds: 1400);

  _Phase _phase = _Phase.loading;
  SharedPreferences? _prefs;
  AppDatabase? _db;
  Object? _error;
  bool _firstBoot = true;

  /// Hasil wizard yang belum diterapkan ke database (karyawan).
  SetupResult? _pendingSetup;

  @override
  void initState() {
    super.initState();
    BusinessSwitch.reload.addListener(_reload);
    _init();
  }

  @override
  void dispose() {
    BusinessSwitch.reload.removeListener(_reload);
    _db?.db.close();
    super.dispose();
  }

  Future<void> _reload() async {
    CloudSync.instance.detach();
    final old = _db;
    setState(() {
      _phase = _Phase.loading;
      _db = null;
    });
    await old?.db.close();
    await _init();
  }

  Future<void> _init() async {
    setState(() => _error = null);
    try {
      final started = DateTime.now();
      Intl.defaultLocale = 'id_ID';
      await initializeDateFormatting('id_ID');
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      _prefs = prefs;
      final type = BusinessSwitch.saved(prefs);
      if (_firstBoot) {
        _firstBoot = false;
        await AdRules.recordOpen(prefs, started);
        unawaited(Ads.init(prefs));
        // Hanya saat aplikasi dibuka, dan hanya bila usahanya sudah disiapkan.
        if (type != null && !Setup.needed(prefs, type)) AppOpenAds.prepare(prefs);
      }
      if (type == null) {
        await _waitSplash(started);
        if (mounted) setState(() => _phase = _Phase.pick);
        return;
      }
      Biz.current = Businesses.of(type);
      if (Setup.needed(prefs, type)) {
        await _waitSplash(started);
        if (mounted) setState(() => _phase = _Phase.setup);
        return;
      }
      if (type == BusinessType.laundry) {
        CloudSync.instance.detach();
        if (mounted) setState(() => _phase = _Phase.laundry);
        return;
      }
      if (mounted) setState(() {}); // splash berganti warna usaha
      final db = await AppDatabase.open();
      // Data contoh hanya diisi sekali per jenis usaha.
      await DemoSeeder(db.db, prefs).seedIfFirstRun();
      final pending = _pendingSetup;
      if (pending != null) {
        await Setup.applyDb(db.db, pending);
        _pendingSetup = null;
      }
      await CloudSync.instance.attach(db.db, SyncSpecs.pos(type.name), prefs,
          onRestored: () => BusinessSwitch.reload.value++);
      await _waitSplash(started);
      await AppOpenAds.showIfReady(prefs);
      if (!mounted) return;
      setState(() {
        _db = db;
        _phase = _Phase.ready;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _finishSetup(SetupResult r) async {
    final prefs = _prefs!;
    await Setup.applyPrefs(prefs, r);
    await Setup.markDone(prefs, Biz.current.type);
    _pendingSetup = r;
    if (!mounted) return;
    setState(() => _phase = _Phase.loading);
    await _init();
  }

  /// Aplikasi sementara (pilih usaha / wizard) sebelum aplikasi utama dimuat.
  Widget _standalone(Key key, ThemeData theme, Widget home) => MaterialApp(
        key: key,
        debugShowCheckedModeBanner: false,
        title: 'KasirPro',
        theme: theme,
        locale: const Locale('id', 'ID'),
        supportedLocales: const [Locale('id', 'ID')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          final system = mq.textScaler.clamp(minScaleFactor: 1.0, maxScaleFactor: 1.3).scale(14) / 14;
          return MediaQuery(
            data: mq.copyWith(textScaler: TextScaler.linear(system * AppTheme.poppinsScale)),
            // Layar tanpa AppBar tetap mendapat ikon status bar yang kontras (tema di sini selalu terang).
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
              child: child!,
            ),
          );
        },
        home: home,
      );

  /// Warna splash: warna usaha bila sudah dipilih, selain itu warna induk KasirPro.
  bool get _brandKnown => _prefs != null && BusinessSwitch.saved(_prefs!) != null;

  Future<void> _waitSplash(DateTime started) async {
    final left = _minSplash - DateTime.now().difference(started);
    if (left > Duration.zero) await Future<void>.delayed(left);
  }

  @override
  Widget build(BuildContext context) {
    final gen = BusinessSwitch.reload.value;
    final child = switch (_phase) {
      _Phase.ready => ProviderScope(
          key: ValueKey('app-$gen'),
          overrides: [
            databaseProvider.overrideWithValue(_db!),
            prefsProvider.overrideWithValue(_prefs!),
          ],
          child: const KasirProApp(),
        ),
      _Phase.laundry => LaundryBoot(key: ValueKey('laundry-$gen')),
      _Phase.pick =>
        _standalone(const ValueKey('pick'), AppTheme.forBrand(BrandConfig.master), const BusinessPickerScreen()),
      _Phase.setup => _standalone(
          ValueKey('setup-$gen'),
          AppTheme.light,
          SetupWizard(onDone: _finishSetup),
        ),
      _Phase.loading => Directionality(
          key: const ValueKey('splash'),
          textDirection: TextDirection.ltr,
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
            // Splash tampil sebelum MaterialApp, jadi huruf brand dipasang di sini.
            child: DefaultTextStyle(
              style: const TextStyle(fontFamily: AppTheme.fontFamily),
              child: BrandSplash(
                brand: _brandKnown ? BrandConfig.current : BrandConfig.master,
                errorMessage: _error == null
                    ? null
                    : 'Data aplikasi gagal dibuka. Pastikan memori HP tidak penuh, lalu coba lagi.',
                onRetry: _init,
              ),
            ),
          ),
        ),
    };
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      switchInCurve: Curves.easeOut,
      child: child,
    );
  }
}
