import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_palette.dart';
import 'brand.dart';
import 'tokens.dart';

/// Design system KasirPro Laundry — mengikuti sistem logo KasirPro.
///
/// Identitas keluarga: kertas hangat #F7F6F2 (latar), tinta #0F2B26 (teks),
/// Poppins, koin amber #F5B301. Warna varian Laundry: biru #2563EB.
/// Semantik: amber (belum lunas / jatuh tempo), coral (terlambat / batal),
/// ungu (sedang diproses), hijau (lunas / siap).
abstract final class AppTheme {
  static const Color seed = Brand.color;

  /// Poppins — huruf brand KasirPro, dibundel di assets/fonts (SIL OFL).
  static const String fontFamily = 'Poppins';

  static final ThemeData light = _build(Brightness.light);
  static final ThemeData dark = _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final background = isDark ? const Color(0xFF111614) : Brand.paper;
    final surface = isDark ? const Color(0xFF1A201D) : Colors.white;
    final onSurface = isDark ? const Color(0xFFE7ECE9) : Brand.ink;

    final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: brightness).copyWith(
      primary: isDark ? const Color(0xFF60A5FA) : Brand.color,
      onPrimary: isDark ? const Color(0xFF0B1E4A) : Colors.white,
      primaryContainer: isDark ? const Color(0xFF1E3A8A) : const Color(0xFFDBEAFE),
      onPrimaryContainer: isDark ? const Color(0xFFDBEAFE) : Brand.colorDeep,
      secondary: palette.warning,
      onSecondary: isDark ? const Color(0xFF2B1A00) : Colors.white,
      secondaryContainer: palette.warningSoft,
      onSecondaryContainer: palette.warning,
      tertiary: palette.info,
      error: palette.danger,
      onError: Colors.white,
      errorContainer: palette.dangerSoft,
      onErrorContainer: palette.danger,
      surface: surface,
      onSurface: onSurface,
      onSurfaceVariant: palette.muted,
      surfaceContainerLowest: isDark ? const Color(0xFF151A18) : Colors.white,
      surfaceContainerLow: isDark ? const Color(0xFF1E2522) : const Color(0xFFFBFAF7),
      surfaceContainer: isDark ? const Color(0xFF222A26) : const Color(0xFFF3F1EC),
      surfaceContainerHigh: isDark ? const Color(0xFF28302C) : const Color(0xFFEDEAE3),
      surfaceContainerHighest: isDark ? const Color(0xFF2F3833) : const Color(0xFFE7E3DA),
      outline: isDark ? const Color(0xFF4A5550) : const Color(0xFFC9C4B8),
      outlineVariant: palette.line,
    );

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      fontFamily: fontFamily,
    );
    final t = base.textTheme;
    final text = t
        .copyWith(
          displaySmall: t.displaySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -1.2),
          headlineMedium: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
          headlineSmall: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
          titleLarge: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.4),
          titleMedium: t.titleMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.1),
          titleSmall: t.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          bodyLarge: t.bodyLarge?.copyWith(fontSize: 16, height: 1.4),
          bodyMedium: t.bodyMedium?.copyWith(fontSize: 14, height: 1.45),
          bodySmall: t.bodySmall?.copyWith(fontSize: 12.5, height: 1.4),
          labelLarge: t.labelLarge?.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
        )
        .apply(bodyColor: onSurface, displayColor: onSurface);

    final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.md));
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.md),
          borderSide: BorderSide(color: c, width: w),
        );

    return base.copyWith(
      scaffoldBackgroundColor: background,
      textTheme: text,
      extensions: <ThemeExtension<dynamic>>[palette],
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: onSurface,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, fontSize: 22, letterSpacing: -0.5),
        systemOverlayStyle: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        elevation: 12,
        shadowColor: Colors.black.withValues(alpha: isDark ? 0.4 : 0.12),
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontFamily: fontFamily,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? onSurface : palette.muted,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(color: selected ? scheme.onPrimaryContainer : palette.muted);
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, TouchSize.primary),
          shape: rounded,
          textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, TouchSize.primary),
          shape: rounded,
          side: BorderSide(color: scheme.outline),
          textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 44),
          textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF1E2522) : const Color(0xFFEFECE5),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: border(Colors.transparent),
        enabledBorder: border(Colors.transparent),
        focusedBorder: border(scheme.primary, 2),
        errorBorder: border(palette.danger),
        focusedErrorBorder: border(palette.danger, 2),
        hintStyle: TextStyle(fontFamily: fontFamily, color: palette.muted),
        prefixIconColor: palette.muted,
      ),
      chipTheme: ChipThemeData(
        color: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? scheme.primary : surface,
        ),
        side: WidgetStateBorderSide.resolveWith(
          (s) => s.contains(WidgetState.selected) ? BorderSide.none : BorderSide(color: palette.line),
        ),
        shape: const StadiumBorder(),
        showCheckmark: false,
        labelStyle: TextStyle(fontFamily: fontFamily, fontSize: 14, fontWeight: FontWeight.w600, color: onSurface),
        secondaryLabelStyle:
            TextStyle(fontFamily: fontFamily, fontSize: 14, fontWeight: FontWeight.w700, color: scheme.onPrimary),
        iconTheme: IconThemeData(color: palette.muted, size: 18),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: rounded,
        backgroundColor: isDark ? const Color(0xFFE7ECE9) : Brand.ink,
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: isDark ? Brand.ink : Colors.white,
          fontSize: 15,
        ),
        actionTextColor: isDark ? Brand.colorDeep : const Color(0xFF93C5FD),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? scheme.primary : surface,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? scheme.onPrimary : onSurface,
          ),
          side: WidgetStatePropertyAll(BorderSide(color: palette.line)),
          textStyle: const WidgetStatePropertyAll(TextStyle(fontFamily: fontFamily, fontWeight: FontWeight.w700)),
          minimumSize: const WidgetStatePropertyAll(Size(0, 46)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.xl)),
      ),
      dividerTheme: DividerThemeData(color: palette.line, thickness: 1, space: 1),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.l),
        minVerticalPadding: 10,
        iconColor: palette.muted,
      ),
    );
  }
}
