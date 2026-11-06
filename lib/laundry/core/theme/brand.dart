import 'package:flutter/painting.dart';

/// Identitas brand dari sistem logo **KasirPro** (artefak "Logo KasirPro").
///
/// Satu simbol untuk seluruh keluarga produk: struk nota dengan sobekan
/// zig-zag, huruf K dari ruang kosong di dalamnya, dan koin amber di pojok.
/// Varian hanya mengganti [color], [colorDeep], dan [variant].
abstract final class Brand {
  /// Nama keluarga produk — wordmark "Kasir" (tebal) + "Pro" (regular).
  static const String family = 'KasirPro';

  /// Nama varian aplikasi ini.
  static const String variant = 'Laundry';

  static const String appName = '$family $variant';
  static const String maker = 'Sandika Dev';

  /// Warna varian Laundry.
  static const Color color = Color(0xFF2563EB);

  /// Warna varian yang lebih gelap — teks sub-brand & ujung gradien.
  static const Color colorDeep = Color(0xFF1D4ED8);

  /// Warna induk KasirPro (dipakai di permukaan gelap netral).
  static const Color parent = Color(0xFF0F3D3E);

  /// Netral keluarga: kertas & tinta.
  static const Color paper = Color(0xFFF7F6F2);
  static const Color ink = Color(0xFF0F2B26);

  /// Koin amber — sama di setiap varian, penanda satu keluarga.
  static const Color coin = Color(0xFFF5B301);
  static const Color coinRing = Color(0xFFC98A00);
}
