import 'package:flutter/material.dart';

/// Warna semantik di luar ColorScheme Material:
/// - success  → transaksi selesai, kembalian cukup, stok masuk
/// - warning  → stok menipis, harga di bawah modal
/// - danger   → stok habis, pembatalan, hapus
/// - info     → metode non-tunai, informasi netral
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.danger,
    required this.dangerSoft,
    required this.info,
    required this.infoSoft,
    required this.line,
    required this.muted,
    required this.hero,
    required this.onHero,
  });

  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color danger;
  final Color dangerSoft;
  final Color info;
  final Color infoSoft;

  /// Garis tepi card/input.
  final Color line;

  /// Teks sekunder.
  final Color muted;

  /// Latar kartu ringkasan utama (hero) di beranda & kasir.
  final Color hero;
  final Color onHero;

  static const light = AppPalette(
    success: Color(0xFF047857),
    successSoft: Color(0xFFD1FAE5),
    warning: Color(0xFFB45309),
    warningSoft: Color(0xFFFEF3C7),
    danger: Color(0xFFD9432F),
    dangerSoft: Color(0xFFFDE4DF),
    info: Color(0xFF1D4ED8),
    infoSoft: Color(0xFFDBEAFE),
    line: Color(0xFFE6E3DC),
    muted: Color(0xFF66706B),
    hero: Color(0xFF065F46),
    onHero: Color(0xFFFFFFFF),
  );

  static const dark = AppPalette(
    success: Color(0xFF34D399),
    successSoft: Color(0xFF0E3B2C),
    warning: Color(0xFFFBBF24),
    warningSoft: Color(0xFF3A2C0B),
    danger: Color(0xFFF87171),
    dangerSoft: Color(0xFF3F1A16),
    info: Color(0xFF93C5FD),
    infoSoft: Color(0xFF172A4A),
    line: Color(0xFF2C3430),
    muted: Color(0xFF9CA7A1),
    hero: Color(0xFF0B4A37),
    onHero: Color(0xFFF0FDF7),
  );

  @override
  AppPalette copyWith({
    Color? success,
    Color? successSoft,
    Color? warning,
    Color? warningSoft,
    Color? danger,
    Color? dangerSoft,
    Color? info,
    Color? infoSoft,
    Color? line,
    Color? muted,
    Color? hero,
    Color? onHero,
  }) {
    return AppPalette(
      success: success ?? this.success,
      successSoft: successSoft ?? this.successSoft,
      warning: warning ?? this.warning,
      warningSoft: warningSoft ?? this.warningSoft,
      danger: danger ?? this.danger,
      dangerSoft: dangerSoft ?? this.dangerSoft,
      info: info ?? this.info,
      infoSoft: infoSoft ?? this.infoSoft,
      line: line ?? this.line,
      muted: muted ?? this.muted,
      hero: hero ?? this.hero,
      onHero: onHero ?? this.onHero,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      success: Color.lerp(success, other.success, t)!,
      successSoft: Color.lerp(successSoft, other.successSoft, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningSoft: Color.lerp(warningSoft, other.warningSoft, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t)!,
      info: Color.lerp(info, other.info, t)!,
      infoSoft: Color.lerp(infoSoft, other.infoSoft, t)!,
      line: Color.lerp(line, other.line, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      hero: Color.lerp(hero, other.hero, t)!,
      onHero: Color.lerp(onHero, other.onHero, t)!,
    );
  }
}

extension ThemeContextX on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  AppPalette get palette => Theme.of(this).extension<AppPalette>() ?? AppPalette.light;
}
