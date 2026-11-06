import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../brand/brand.dart';
import 'app_palette.dart';
import 'tokens.dart';

/// Design system KasirPro. Warna utama mengikuti jenis usaha aktif.
///
/// Identitas: hijau emerald (aksi utama & brand), off-white (latar),
/// charcoal (teks), amber (peringatan/stok menipis), coral (bahaya/batal).
abstract final class AppTheme {
  static Color get seed => BrandConfig.current.primary;

  /// Poppins — huruf brand KasirPro, dibundel di assets/fonts (SIL OFL).
  static const String fontFamily = 'Poppins';

  /// Pengali skala teks global: huruf Poppins lebih lebar & tinggi dari
  /// Roboto, jadi ukuran yang sama terasa terlalu besar tanpa koreksi ini.
  static const double poppinsScale = 0.92;

  static final Map<String, ThemeData> _cache = {};

  static ThemeData get light => forBrand(BrandConfig.current);
  static ThemeData get dark => forBrand(BrandConfig.current, brightness: Brightness.dark);

  /// Tema untuk brand tertentu (mis. warna induk KasirPro di layar pilih usaha).
  static ThemeData forBrand(BrandConfig brand, {Brightness brightness = Brightness.light}) =>
      _cache.putIfAbsent('${brand.variant}-${brightness.name}', () => _build(brightness, brand));

  static ThemeData _build(Brightness brightness, BrandConfig brand) {
    final seed = brand.primary;
    final isDark = brightness == Brightness.dark;
    // Kartu "hero" mengikuti warna brand agar varian (Laundry, Kafe, ...) otomatis menyesuaikan.
    final palette = isDark
        ? AppPalette.dark.copyWith(hero: Color.lerp(brand.primaryDark, Colors.black, 0.35))
        : AppPalette.light.copyWith(hero: brand.primaryDark);
    final background = isDark ? const Color(0xFF121614) : const Color(0xFFF7F6F2);
    final surface = isDark ? const Color(0xFF1A201D) : Colors.white;
    final onSurface = isDark ? const Color(0xFFE7ECE9) : const Color(0xFF1F2933);

    final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: brightness).copyWith(
      primary: isDark ? Color.lerp(seed, Colors.white, 0.45)! : seed,
      // Turunan warna brand, supaya setiap varian KasirPro otomatis serasi.
      onPrimary: isDark ? Color.lerp(brand.primaryDark, Colors.black, 0.75)! : Colors.white,
      primaryContainer:
          isDark ? Color.lerp(brand.primaryDark, Colors.black, 0.45)! : Color.lerp(brand.primary, Colors.white, 0.84)!,
      onPrimaryContainer:
          isDark ? Color.lerp(brand.primary, Colors.white, 0.8)! : Color.lerp(brand.primaryDark, Colors.black, 0.35)!,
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

    final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: brightness, fontFamily: fontFamily,
        // Cadangan untuk emoji & simbol (mis. 👋, →). Di HP, Android memakai font sistem.
        fontFamilyFallback: const ['Noto Color Emoji', 'Noto Sans Symbols']);
    final t = base.textTheme;
    final text = t
        .copyWith(
          displaySmall: t.displaySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -1),
          headlineMedium: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
          headlineSmall: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
          titleLarge: t.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
          titleMedium: t.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          titleSmall: t.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          bodyLarge: t.bodyLarge?.copyWith(fontSize: 16, height: 1.4),
          bodyMedium: t.bodyMedium?.copyWith(fontSize: 14, height: 1.4),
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
        titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        systemOverlayStyle: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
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
        fillColor: isDark ? const Color(0xFF1E2522) : Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: border(palette.line),
        enabledBorder: border(palette.line),
        focusedBorder: border(scheme.primary, 2),
        errorBorder: border(palette.danger),
        focusedErrorBorder: border(palette.danger, 2),
        hintStyle: TextStyle(fontFamily: fontFamily, color: palette.muted),
        prefixIconColor: palette.muted,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: scheme.primaryContainer,
        side: BorderSide(color: palette.line),
        shape: const StadiumBorder(),
        showCheckmark: false,
        labelStyle: TextStyle(fontFamily: fontFamily, fontSize: 14, fontWeight: FontWeight.w600, color: onSurface),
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
        backgroundColor: isDark ? const Color(0xFFE7ECE9) : const Color(0xFF1F2933),
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          color: isDark ? const Color(0xFF1F2933) : Colors.white,
          fontSize: 15,
        ),
        actionTextColor: isDark ? const Color(0xFF047857) : const Color(0xFF6EE7B7),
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
