import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_theme.dart';
import '../data/models/store_settings.dart';
import 'providers.dart';
import 'router.dart';

class KasirProApp extends ConsumerWidget {
  const KasirProApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themePref = ref.watch(settingsProvider.select((s) => s.themePref));
    return MaterialApp.router(
      title: 'KasirPro',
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
        // pengaturan aksesibilitas hingga 130%. Poppins tampil ±8% lebih besar
        // dari Roboto pada ukuran yang sama, jadi dikompensasi di sini.
        final mq = MediaQuery.of(context);
        final system = mq.textScaler.clamp(minScaleFactor: 1.0, maxScaleFactor: 1.3).scale(14) / 14;
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(system * AppTheme.poppinsScale)),
          child: child!,
        );
      },
    );
  }
}
