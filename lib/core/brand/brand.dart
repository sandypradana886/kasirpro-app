import 'package:flutter/material.dart';

import '../business/business.dart';

/// Identitas brand keluarga KasirPro.
///
/// Semua produk turunan memakai simbol yang sama (struk + K + koin amber).
/// Yang berbeda hanya [variant], [primary], dan [primaryDark].
class BrandConfig {
  const BrandConfig({
    required this.variant,
    required this.primary,
    required this.primaryDark,
    this.tagline = '',
  });

  /// Nama varian, mis. "Warung". Kosong = brand induk KasirPro.
  final String variant;
  final Color primary;
  final Color primaryDark;
  final String tagline;

  static const String family = 'KasirPro';
  static const String maker = 'Sandika Dev';

  /// Warna koin — sama di semua varian (penanda keluarga brand).
  static const Color coin = Color(0xFFF5B301);
  static const Color coinDark = Color(0xFFC98A00);

  String get fullName => variant.isEmpty ? family : '$family $variant';

  static const master = BrandConfig(variant: '', primary: Color(0xFF0F3D3E), primaryDark: Color(0xFF0A2B2C));
  static const warung = BrandConfig(
    variant: 'Warung',
    primary: Color(0xFF059669),
    primaryDark: Color(0xFF047857),
    tagline: 'Kasir warung, rapi & cepat',
  );
  static const laundry = BrandConfig(
    variant: 'Laundry',
    primary: Color(0xFF2563EB),
    primaryDark: Color(0xFF1D4ED8),
    tagline: 'Kasir laundry tanpa ribet',
  );
  static const kafe = BrandConfig(
    variant: 'Kafe',
    primary: Color(0xFFC2410C),
    primaryDark: Color(0xFF9A3412),
    tagline: 'Kasir kafe, pesanan rapi',
  );
  static const salon = BrandConfig(
    variant: 'Salon',
    primary: Color(0xFFDB2777),
    primaryDark: Color(0xFFBE185D),
    tagline: 'Kasir salon, antrian rapi',
  );
  static const apotek = BrandConfig(variant: 'Apotek', primary: Color(0xFF0D9488), primaryDark: Color(0xFF0F766E));

  static const bengkel = BrandConfig(
    variant: 'Bengkel',
    primary: Color(0xFF334155),
    primaryDark: Color(0xFF1E293B),
    tagline: 'Kasir bengkel, servis tercatat',
  );

  static const cell = BrandConfig(
    variant: 'Cell',
    primary: Color(0xFF7C3AED),
    primaryDark: Color(0xFF6D28D9),
    tagline: 'Kasir konter HP, servis tercatat',
  );

  /// Varian yang sedang aktif (mengikuti jenis usaha yang dipilih).
  static BrandConfig get current => Biz.current.brand;
}
