import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/sync/cloud_sync.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/brand.dart';
import '../data/models/store_settings.dart';
import 'providers.dart';
import 'router.dart';

class LaundryApp extends ConsumerStatefulWidget {
  const LaundryApp({super.key});

  @override
  ConsumerState<LaundryApp> createState() => _LaundryAppState();
}

class _LaundryAppState extends ConsumerState<LaundryApp> {
  @override
  void initState() {
    super.initState();
    CloudSync.instance.incoming.addListener(_onIncoming);
  }

  @override
  void dispose() {
    CloudSync.instance.incoming.removeListener(_onIncoming);
    super.dispose();
  }

  /// Data dari HP lain baru saja masuk: segarkan layar tanpa memuat ulang aplikasi.
  void _onIncoming() {
    ref.invalidate(settingsProvider);
    ref.read(dataVersionProvider.notifier).bump();
  }

  @override
  Widget build(BuildContext context) {
    final themePref = ref.watch(settingsProvider.select((s) => s.themePref));
    return MaterialApp.router(
      title: Brand.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: switch (themePref) {
        ThemePref.light => ThemeMode.light,
        ThemePref.dark => ThemeMode.dark,
        ThemePref.system => ThemeMode.system,
      },
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID'), Locale('en', 'US')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: appRouter,
      builder: (context, child) {
        // Batasi skala teks agar layout tetap utuh, tapi tetap hormati
        // pengaturan aksesibilitas hingga 130%.
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: mq.textScaler.clamp(minScaleFactor: 1.0, maxScaleFactor: 1.3)),
          // Layar tanpa AppBar tetap mendapat ikon status bar yang kontras.
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: (Theme.of(context).brightness == Brightness.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
                .copyWith(statusBarColor: Colors.transparent),
            child: child!,
          ),
        );
      },
    );
  }
}
